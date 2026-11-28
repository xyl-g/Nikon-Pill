//! C FFI surface for `nikon-pill-core` (shared by SwiftUI macOS & WinUI 3 Windows).

pub mod json;
pub mod runner;
pub mod sha256;
pub mod toolkit;

use std::ffi::{CStr, CString};
use std::os::raw::{c_char, c_void};
use std::path::Path;

use crate::json::JsonValue;

pub type NpLogCallback = Option<extern "C" fn(level: i32, message: *const c_char, user_data: *mut c_void)>;

fn into_c_string(s: String) -> *mut c_char {
    // Replace interior NULs if any so CString::new never panics.
    let clean = if s.as_bytes().contains(&0) {
        s.replace('\0', "")
    } else {
        s
    };
    CString::new(clean)
        .unwrap_or_else(|_| CString::new("{\"ok\":false,\"error\":\"cstring error\"}").unwrap())
        .into_raw()
}

unsafe fn from_c_str<'a>(ptr: *const c_char) -> Option<&'a str> {
    if ptr.is_null() {
        return None;
    }
    CStr::from_ptr(ptr).to_str().ok()
}

fn emit_log(cb: NpLogCallback, user_data: *mut c_void, level: i32, msg: &str) {
    if let Some(f) = cb {
        let clean = msg.replace('\0', "");
        if let Ok(cstr) = CString::new(clean) {
            f(level, cstr.as_ptr(), user_data);
        }
    }
}

#[no_mangle]
pub unsafe extern "C" fn np_free_string(ptr: *mut c_char) {
    if !ptr.is_null() {
        let _ = CString::from_raw(ptr);
    }
}

#[no_mangle]
pub extern "C" fn np_version() -> *mut c_char {
    into_c_string(env!("CARGO_PKG_VERSION").to_string())
}

#[no_mangle]
pub unsafe extern "C" fn np_sha256_file(path: *const c_char) -> *mut c_char {
    let res = std::panic::catch_unwind(|| {
        let Some(p) = from_c_str(path) else {
            return json::obj(vec![
                ("ok", JsonValue::Bool(false)),
                ("error", JsonValue::String("invalid path pointer".into())),
            ]);
        };
        match sha256::sha256_file(Path::new(p)) {
            Ok((digest, bytes)) => json::obj(vec![
                ("ok", JsonValue::Bool(true)),
                ("sha256", JsonValue::String(digest)),
                ("bytes", JsonValue::Number(bytes as f64)),
            ]),
            Err(e) => json::obj(vec![
                ("ok", JsonValue::Bool(false)),
                ("error", JsonValue::String(e.to_string())),
            ]),
        }
    });
    match res {
        Ok(val) => into_c_string(val.to_json_string()),
        Err(_) => into_c_string("{\"ok\":false,\"error\":\"internal panic\"}".to_string()),
    }
}

#[no_mangle]
pub unsafe extern "C" fn np_detect_toolkit(
    kind: *const c_char,
    root_dir: *const c_char,
    resources_dir: *const c_char,
) -> *mut c_char {
    let res = std::panic::catch_unwind(|| {
        let kind_s = from_c_str(kind).unwrap_or("nfp");
        let root_s = from_c_str(root_dir);
        let res_s = from_c_str(resources_dir);
        match toolkit::detect_toolkit(kind_s, root_s, res_s) {
            Ok(info) => info.to_json(),
            Err(e) => json::obj(vec![
                ("ok", JsonValue::Bool(false)),
                ("error", JsonValue::String(e)),
            ]),
        }
    });
    match res {
        Ok(val) => into_c_string(val.to_json_string()),
        Err(_) => into_c_string("{\"ok\":false,\"error\":\"internal panic\"}".to_string()),
    }
}

#[no_mangle]
pub unsafe extern "C" fn np_validate_identity(
    version: *const c_char,
    tag: *const c_char,
) -> *mut c_char {
    let res = std::panic::catch_unwind(|| {
        let ver = from_c_str(version).unwrap_or("").trim();
        let tg = from_c_str(tag).unwrap_or("").trim();
        let version_ok = toolkit::is_valid_version(ver);
        let tag_ok = toolkit::is_valid_tag(tg);
        let output_filename = if version_ok {
            toolkit::nfp_output_name(ver)
        } else {
            String::new()
        };
        json::obj(vec![
            ("version_ok", JsonValue::Bool(version_ok)),
            ("tag_ok", JsonValue::Bool(tag_ok)),
            ("output_filename", JsonValue::String(output_filename)),
        ])
    });
    match res {
        Ok(val) => into_c_string(val.to_json_string()),
        Err(_) => into_c_string("{\"version_ok\":false,\"tag_ok\":false}".to_string()),
    }
}

#[no_mangle]
pub extern "C" fn np_cancel_current_task() {
    runner::cancel_current_task();
}

#[no_mangle]
pub unsafe extern "C" fn np_check_firmware(
    request_json: *const c_char,
    log_cb: NpLogCallback,
    user_data: *mut c_void,
) -> *mut c_char {
    let res = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
        let Some(raw) = from_c_str(request_json) else {
            return json::obj(vec![
                ("ok", JsonValue::Bool(false)),
                ("error", JsonValue::String("invalid request json".into())),
            ]);
        };
        let req = match json::parse(raw) {
            Ok(v) => v,
            Err(e) => {
                return json::obj(vec![
                    ("ok", JsonValue::Bool(false)),
                    ("error", JsonValue::String(format!("json parse error: {}", e))),
                ]);
            }
        };
        runner::check_firmware(&req, |lvl, msg| emit_log(log_cb, user_data, lvl, msg))
    }));
    match res {
        Ok(val) => into_c_string(val.to_json_string()),
        Err(_) => into_c_string("{\"ok\":false,\"error\":\"internal panic\"}".to_string()),
    }
}

#[no_mangle]
pub unsafe extern "C" fn np_build_firmware(
    request_json: *const c_char,
    log_cb: NpLogCallback,
    user_data: *mut c_void,
) -> *mut c_char {
    let res = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
        let Some(raw) = from_c_str(request_json) else {
            return json::obj(vec![
                ("ok", JsonValue::Bool(false)),
                ("error", JsonValue::String("invalid request json".into())),
            ]);
        };
        let req = match json::parse(raw) {
            Ok(v) => v,
            Err(e) => {
                return json::obj(vec![
                    ("ok", JsonValue::Bool(false)),
                    ("error", JsonValue::String(format!("json parse error: {}", e))),
                ]);
            }
        };
        runner::build_firmware(&req, |lvl, msg| emit_log(log_cb, user_data, lvl, msg))
    }));
    match res {
        Ok(val) => into_c_string(val.to_json_string()),
        Err(_) => into_c_string("{\"ok\":false,\"error\":\"internal panic\"}".to_string()),
    }
}

#[no_mangle]
pub unsafe extern "C" fn np_verify_firmware(
    request_json: *const c_char,
    log_cb: NpLogCallback,
    user_data: *mut c_void,
) -> *mut c_char {
    let res = std::panic::catch_unwind(std::panic::AssertUnwindSafe(|| {
        let Some(raw) = from_c_str(request_json) else {
            return json::obj(vec![
                ("ok", JsonValue::Bool(false)),
                ("error", JsonValue::String("invalid request json".into())),
            ]);
        };
        let req = match json::parse(raw) {
            Ok(v) => v,
            Err(e) => {
                return json::obj(vec![
                    ("ok", JsonValue::Bool(false)),
                    ("error", JsonValue::String(format!("json parse error: {}", e))),
                ]);
            }
        };
        runner::verify_firmware(&req, |lvl, msg| emit_log(log_cb, user_data, lvl, msg))
    }));
    match res {
        Ok(val) => into_c_string(val.to_json_string()),
        Err(_) => into_c_string("{\"ok\":false,\"error\":\"internal panic\"}".to_string()),
    }
}

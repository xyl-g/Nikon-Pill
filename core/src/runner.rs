//! Cancellable task runner for NFP and Fenestra upstream release engines.

use std::fs;
use std::io::{BufRead, BufReader};
use std::path::{Path, PathBuf};
use std::process::{Command, Stdio};
use std::sync::atomic::{AtomicBool, AtomicU32, Ordering};
use std::time::{SystemTime, UNIX_EPOCH};

use crate::json::{self, JsonValue};
use crate::sha256;
use crate::toolkit::{
    self, FENESTRA_RESULT_SHA, STOCK_INPUT_SHA, is_valid_tag, is_valid_version, nfp_output_name,
    read_nfp_expected_input_sha, resolve_python_bin,
};

pub const LOG_INFO: i32 = 0;
pub const LOG_OK: i32 = 1;
pub const LOG_WARN: i32 = 2;
pub const LOG_ERROR: i32 = 3;

static CANCELLED: AtomicBool = AtomicBool::new(false);
static ACTIVE_PID: AtomicU32 = AtomicU32::new(0);

pub fn cancel_current_task() {
    CANCELLED.store(true, Ordering::SeqCst);
    let pid = ACTIVE_PID.load(Ordering::SeqCst);
    if pid != 0 {
        terminate_process_tree(pid);
    }
}

fn reset_cancel() {
    CANCELLED.store(false, Ordering::SeqCst);
    ACTIVE_PID.store(0, Ordering::SeqCst);
}

#[cfg(windows)]
fn terminate_process_tree(pid: u32) {
    use std::os::windows::process::CommandExt;
    const CREATE_NO_WINDOW: u32 = 0x0800_0000;
    let _ = Command::new("taskkill")
        .args(["/T", "/F", "/PID", &pid.to_string()])
        .creation_flags(CREATE_NO_WINDOW)
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status();
}

#[cfg(unix)]
fn terminate_process_tree(pid: u32) {
    let _ = Command::new("kill")
        .args(["-TERM", &pid.to_string()])
        .stdout(Stdio::null())
        .stderr(Stdio::null())
        .status();
}

fn is_noise_json_line(s: &str) -> bool {
    if s.is_empty() {
        return true;
    }
    let first = s.as_bytes()[0];
    if matches!(first, b'{' | b'}' | b'[' | b']' | b'"') || s == "," || s.ends_with(',') {
        return true;
    }
    if s.contains("\": ") {
        return true;
    }
    const PREFIXES: &[&str] = &[
        "name",
        "start",
        "bytes",
        "sha256",
        "status",
        "output",
        "features",
        "profiles",
        "modules",
        "identity",
        "old_sha256",
        "new_sha256",
    ];
    PREFIXES.iter().any(|p| s.starts_with(p))
}

fn run_engine_process<F>(
    python_bin: &Path,
    cwd: &Path,
    args: &[String],
    log: &mut F,
) -> Result<(i32, String), String>
where
    F: FnMut(i32, &str),
{
    let mut cmd = Command::new(python_bin);
    cmd.arg("-B")
        .args(args)
        .current_dir(cwd)
        .env("PYTHONUNBUFFERED", "1")
        .env("PYTHONDONTWRITEBYTECODE", "1")
        .env("PYTHONIOENCODING", "utf-8")
        .stdout(Stdio::piped())
        .stderr(Stdio::piped());

    #[cfg(windows)]
    {
        use std::os::windows::process::CommandExt;
        const CREATE_NO_WINDOW: u32 = 0x0800_0000;
        cmd.creation_flags(CREATE_NO_WINDOW);
    }

    let mut child = cmd
        .spawn()
        .map_err(|e| format!("启动上游引擎进程失败：{}", e))?;
    ACTIVE_PID.store(child.id(), Ordering::SeqCst);

    let stdout = child.stdout.take();
    let stderr = child.stderr.take();

    // Drain stderr on a helper thread so pipes never deadlock.
    let stderr_handle = std::thread::spawn(move || {
        let mut lines = Vec::new();
        if let Some(err) = stderr {
            let reader = BufReader::new(err);
            for line in reader.lines().map_while(Result::ok) {
                lines.push(line);
            }
        }
        lines
    });

    let mut all_lines = Vec::new();
    if let Some(out) = stdout {
        let reader = BufReader::new(out);
        for line in reader.lines().map_while(Result::ok) {
            let trimmed = line.trim();
            if let Some(msg) = trimmed.strip_prefix("ERROR:") {
                log(LOG_WARN, msg.trim());
            } else if !is_noise_json_line(trimmed) {
                log(LOG_INFO, trimmed);
            }
            all_lines.push(line);
        }
    }

    let status = child
        .wait()
        .map_err(|e| format!("等待上游引擎进程失败：{}", e))?;
    ACTIVE_PID.store(0, Ordering::SeqCst);

    if let Ok(err_lines) = stderr_handle.join() {
        for line in err_lines {
            let trimmed = line.trim();
            if let Some(msg) = trimmed.strip_prefix("ERROR:") {
                log(LOG_WARN, msg.trim());
            } else if !trimmed.is_empty() && !is_noise_json_line(trimmed) {
                log(LOG_WARN, trimmed);
            }
            all_lines.push(line);
        }
    }

    Ok((status.code().unwrap_or(-1), all_lines.join("\n")))
}

/// Format current UNIX timestamp as `YYYYMMDD-HHMMSS` (UTC, zero dependencies).
pub fn timestamp_slug() -> String {
    let secs = SystemTime::now()
        .duration_since(UNIX_EPOCH)
        .map(|d| d.as_secs())
        .unwrap_or(0);
    let days = (secs / 86_400) as i64;
    let rem = secs % 86_400;
    let hour = rem / 3600;
    let min = (rem % 3600) / 60;
    let sec = rem % 60;
    // Howard Hinnant civil_from_days algorithm.
    let z = days + 719_468;
    let era = if z >= 0 { z } else { z - 146_096 } / 146_097;
    let doe = (z - era * 146_097) as u64;
    let yoe = (doe - doe / 1460 + doe / 36524 - doe / 146_096) / 365;
    let y = (yoe as i64) + era * 400;
    let doy = doe - (365 * yoe + yoe / 4 - yoe / 100);
    let mp = (5 * doy + 2) / 153;
    let d = doy - (153 * mp + 2) / 5 + 1;
    let m = if mp < 10 { mp + 3 } else { mp - 9 };
    let y = if m <= 2 { y + 1 } else { y };
    format!("{:04}{:02}{:02}-{:02}{:02}{:02}", y, m, d, hour, min, sec)
}

fn new_nfp_output_dir(base: &Path, version: &str, tag: &str) -> PathBuf {
    let stamp = timestamp_slug();
    let mut path = base.join(format!("v{}-{}_{}", version, tag, stamp));
    let mut n = 2u32;
    while path.exists() {
        path = base.join(format!("v{}-{}_{}-{}", version, tag, stamp, n));
        n += 1;
    }
    path
}

pub fn check_firmware<F>(req: &JsonValue, mut log: F) -> JsonValue
where
    F: FnMut(i32, &str),
{
    reset_cancel();
    let kind = req.get_str("kind").unwrap_or("nfp");
    let toolkit_root = PathBuf::from(req.get_str("toolkit_root").unwrap_or(""));
    let firmware_path = PathBuf::from(req.get_str("firmware_path").unwrap_or(""));
    let explicit_py = req.get_str("python_bin");

    if !firmware_path.is_file() {
        return json::obj(vec![
            ("ok", JsonValue::Bool(false)),
            ("compatible", JsonValue::Bool(false)),
            ("status", JsonValue::String("ERROR".into())),
            ("error", JsonValue::String("固件文件不存在".into())),
        ]);
    }

    let size_mb = fs::metadata(&firmware_path)
        .map(|m| m.len() as f64 / 1_048_576.0)
        .unwrap_or(0.0);
    let fname = firmware_path
        .file_name()
        .map(|n| n.to_string_lossy().into_owned())
        .unwrap_or_default();

    log(
        LOG_INFO,
        &format!("读取 {}（{:.1} MB），开始计算 SHA-256 校验", fname, size_mb),
    );

    let (actual_sha, _) = match sha256::sha256_file(&firmware_path) {
        Ok(v) => v,
        Err(e) => {
            log(LOG_ERROR, &format!("无法读取固件文件：{}", e));
            return json::obj(vec![
                ("ok", JsonValue::Bool(false)),
                ("compatible", JsonValue::Bool(false)),
                ("status", JsonValue::String("ERROR".into())),
                ("error", JsonValue::String(format!("读取失败：{}", e))),
            ]);
        }
    };

    let expected_sha = if kind == "fenestra" {
        STOCK_INPUT_SHA.to_string()
    } else {
        read_nfp_expected_input_sha(&toolkit_root)
    };

    // Fast native SHA-256 pre-check catches corrupted or wrong firmware immediately.
    if actual_sha != expected_sha {
        log(LOG_WARN, "SHA-256 与官方 C 3.11 记录不一致，已阻止构建");
        return json::obj(vec![
            ("ok", JsonValue::Bool(true)),
            ("compatible", JsonValue::Bool(false)),
            ("status", JsonValue::String("MISMATCH".into())),
            ("identity", JsonValue::String(String::new())),
            ("actual_sha256", JsonValue::String(actual_sha)),
            ("expected_sha256", JsonValue::String(expected_sha)),
            (
                "error",
                JsonValue::String("SHA-256 与官方记录不一致".into()),
            ),
        ]);
    }

    if kind == "fenestra" {
        log(
            LOG_OK,
            &format!("校验通过 · 官方 C 3.11 输入（{}…）", &actual_sha[..16]),
        );
        return json::obj(vec![
            ("ok", JsonValue::Bool(true)),
            ("compatible", JsonValue::Bool(true)),
            ("status", JsonValue::String("COMPATIBLE".into())),
            ("identity", JsonValue::String("03.11".into())),
            ("actual_sha256", JsonValue::String(actual_sha)),
            ("expected_sha256", JsonValue::String(expected_sha)),
            ("error", JsonValue::String(String::new())),
        ]);
    }

    // For NFP, also invoke upstream `patch.py --check` to verify container decryption & identity.
    let python_bin = match resolve_python_bin(explicit_py, &toolkit_root) {
        Ok(p) => p,
        Err(e) => {
            log(LOG_ERROR, &e);
            return json::obj(vec![
                ("ok", JsonValue::Bool(false)),
                ("compatible", JsonValue::Bool(false)),
                ("status", JsonValue::String("ERROR".into())),
                ("actual_sha256", JsonValue::String(actual_sha)),
                ("expected_sha256", JsonValue::String(expected_sha)),
                ("error", JsonValue::String(e)),
            ]);
        }
    };

    log(LOG_INFO, "执行 NFP 上游容器解密与兼容性核验…");
    let args = vec![
        toolkit_root.join("patch.py").to_string_lossy().into_owned(),
        firmware_path.to_string_lossy().into_owned(),
        "--check".to_string(),
    ];

    match run_engine_process(&python_bin, &toolkit_root, &args, &mut log) {
        Ok((code, raw)) => {
            let report = json::parse_tail_json(&raw);
            let status = report
                .as_ref()
                .and_then(|r| r.get_str("status"))
                .unwrap_or("");
            let identity = report
                .as_ref()
                .and_then(|r| r.get_str("identity"))
                .unwrap_or("03.11")
                .to_string();
            if code == 0 && status == "COMPATIBLE" && !CANCELLED.load(Ordering::SeqCst) {
                log(LOG_OK, &format!("校验通过 · 原厂身份 {}", identity));
                json::obj(vec![
                    ("ok", JsonValue::Bool(true)),
                    ("compatible", JsonValue::Bool(true)),
                    ("status", JsonValue::String("COMPATIBLE".into())),
                    ("identity", JsonValue::String(identity)),
                    ("actual_sha256", JsonValue::String(actual_sha)),
                    ("expected_sha256", JsonValue::String(expected_sha)),
                    ("error", JsonValue::String(String::new())),
                ])
            } else {
                log(LOG_WARN, "上游引擎核验未通过，已阻止构建");
                json::obj(vec![
                    ("ok", JsonValue::Bool(true)),
                    ("compatible", JsonValue::Bool(false)),
                    ("status", JsonValue::String("INCOMPATIBLE".into())),
                    ("identity", JsonValue::String(identity)),
                    ("actual_sha256", JsonValue::String(actual_sha)),
                    ("expected_sha256", JsonValue::String(expected_sha)),
                    (
                        "error",
                        JsonValue::String("NFP 容器校验失败，请查看构建日志".into()),
                    ),
                ])
            }
        }
        Err(e) => {
            log(LOG_ERROR, &e);
            json::obj(vec![
                ("ok", JsonValue::Bool(false)),
                ("compatible", JsonValue::Bool(false)),
                ("status", JsonValue::String("ERROR".into())),
                ("actual_sha256", JsonValue::String(actual_sha)),
                ("expected_sha256", JsonValue::String(expected_sha)),
                ("error", JsonValue::String(e)),
            ])
        }
    }
}

pub fn build_firmware<F>(req: &JsonValue, mut log: F) -> JsonValue
where
    F: FnMut(i32, &str),
{
    reset_cancel();
    let kind = req.get_str("kind").unwrap_or("nfp");
    let toolkit_root = PathBuf::from(req.get_str("toolkit_root").unwrap_or(""));
    let firmware_path = PathBuf::from(req.get_str("firmware_path").unwrap_or(""));
    let output_base = PathBuf::from(req.get_str("output_base_dir").unwrap_or(""));
    let explicit_py = req.get_str("python_bin");

    let python_bin = match resolve_python_bin(explicit_py, &toolkit_root) {
        Ok(p) => p,
        Err(e) => {
            log(LOG_ERROR, &e);
            return build_error(&e, false);
        }
    };

    if kind == "fenestra" {
        let patch_path = req
            .get_str("patch_file")
            .filter(|s| !s.is_empty())
            .map(PathBuf::from)
            .or_else(|| {
                toolkit::detect_toolkit("fenestra", Some(&toolkit_root.to_string_lossy()), None)
                    .ok()
                    .and_then(|t| t.patch_file)
            });

        let patch_file = match patch_path {
            Some(p) if p.is_file() => p,
            _ => {
                let msg = "未找到 cold-retry3.fxpatch 补丁文件";
                log(LOG_ERROR, msg);
                return build_error(msg, false);
            }
        };

        if let Err(e) = fs::create_dir_all(&output_base) {
            let msg = format!("无法创建输出目录：{}", e);
            log(LOG_ERROR, &msg);
            return build_error(&msg, false);
        }

        let mut out_bin = output_base.join("Z_8_0311-cold-retry3.bin");
        if out_bin.exists() {
            out_bin = output_base.join(format!("Z_8_0311-cold-retry3_{}.bin", timestamp_slug()));
        }

        log(LOG_INFO, "开始应用 Fenestra cold-retry3 补丁（.fxpatch）");
        log(LOG_INFO, &format!("输出文件 {}", out_bin.display()));

        let args = vec![
            toolkit_root
                .join("patcher.py")
                .to_string_lossy()
                .into_owned(),
            "--firmware".to_string(),
            firmware_path.to_string_lossy().into_owned(),
            "--patch".to_string(),
            patch_file.to_string_lossy().into_owned(),
            "--output".to_string(),
            out_bin.to_string_lossy().into_owned(),
        ];

        match run_engine_process(&python_bin, &toolkit_root, &args, &mut log) {
            Ok((code, raw)) => {
                if CANCELLED.load(Ordering::SeqCst) {
                    log(LOG_WARN, "构建已取消");
                    return build_error("构建已取消", true);
                }
                if code != 0 || !out_bin.is_file() {
                    log(LOG_ERROR, "Fenestra 补丁应用失败");
                    return build_error("patcher.py 返回失败，详情见构建日志", false);
                }
                let report = json::parse_tail_json(&raw);
                let out_sha = sha256::sha256_file(&out_bin)
                    .map(|(h, _)| h)
                    .or_else(|_| {
                        report
                            .as_ref()
                            .and_then(|r| r.get_str("result_sha256"))
                            .map(str::to_string)
                            .ok_or(())
                    })
                    .unwrap_or_default();

                let verify_status = if out_sha == FENESTRA_RESULT_SHA {
                    log(
                        LOG_OK,
                        &format!("构建完成 · 结果哈希与官方基线一致 · {}…", &out_sha[..16]),
                    );
                    log(LOG_OK, "独立校验 PASS");
                    "BASELINE_MATCH"
                } else {
                    log(
                        LOG_WARN,
                        &format!("结果哈希非官方基线：{}…", &out_sha[..16.min(out_sha.len())]),
                    );
                    "NON_BASELINE"
                };

                json::obj(vec![
                    ("ok", JsonValue::Bool(true)),
                    ("cancelled", JsonValue::Bool(false)),
                    (
                        "output_dir",
                        JsonValue::String(output_base.to_string_lossy().into_owned()),
                    ),
                    (
                        "output_bin",
                        JsonValue::String(out_bin.to_string_lossy().into_owned()),
                    ),
                    ("output_sha256", JsonValue::String(out_sha)),
                    ("output_identity", JsonValue::String("cold-retry3".into())),
                    ("verify_status", JsonValue::String(verify_status.into())),
                    ("error", JsonValue::String(String::new())),
                ])
            }
            Err(e) => {
                log(LOG_ERROR, &e);
                build_error(&e, false)
            }
        }
    } else {
        // NFP & Fenestra V71.7-r7 build + automatic independent verify.py
        let version = req.get_str("version").unwrap_or("").trim();
        let tag = req.get_str("tag").unwrap_or("p0").trim();
        let mut features = req.get_string_vec("features");
        if kind == "fenestra-v71" && features.is_empty() {
            features.push("live-filmsim".to_string());
        }

        if !is_valid_version(version) {
            return build_error("版本号格式无效，需为 NN.NN", false);
        }
        if !is_valid_tag(tag) {
            return build_error("内部 tag 格式无效，需为小写字母+数字", false);
        }
        if features.is_empty() {
            return build_error("请至少选择 1 个补丁功能组", false);
        }

        let out_dir = new_nfp_output_dir(&output_base, version, tag);
        let bin_name = nfp_output_name(version);
        let out_bin = out_dir.join(&bin_name);

        log(
            LOG_INFO,
            &format!("开始构建 {} · {}", bin_name, features.join(" + ")),
        );
        log(LOG_INFO, &format!("输出目录 {}", out_dir.display()));

        let mut args = vec![
            toolkit_root.join("patch.py").to_string_lossy().into_owned(),
            firmware_path.to_string_lossy().into_owned(),
            "--features".to_string(),
        ];
        args.extend(features.iter().cloned());
        args.extend([
            "--version".to_string(),
            version.to_string(),
            "--tag".to_string(),
            tag.to_string(),
            "--output".to_string(),
            out_dir.to_string_lossy().into_owned(),
        ]);

        match run_engine_process(&python_bin, &toolkit_root, &args, &mut log) {
            Ok((code, raw)) => {
                if CANCELLED.load(Ordering::SeqCst) {
                    log(LOG_WARN, "构建已取消");
                    return build_error("构建已取消", true);
                }
                if code != 0 || !out_bin.is_file() {
                    log(LOG_ERROR, "构建失败");
                    return build_error("patch.py 返回失败，详情见构建日志", false);
                }
                let report = json::parse_tail_json(&raw);
                let out_sha = report
                    .as_ref()
                    .and_then(|r| {
                        r.get_str("sha256")
                            .or_else(|| r.get_str("output_sha256"))
                            .map(str::to_string)
                    })
                    .or_else(|| sha256::sha256_file(&out_bin).ok().map(|(h, _)| h))
                    .unwrap_or_default();
                let mut identity = report
                    .as_ref()
                    .and_then(|r| r.get_str("output_identity"))
                    .unwrap_or("")
                    .to_string();

                log(
                    LOG_OK,
                    &format!(
                        "构建完成 · {} · {}…",
                        if identity.is_empty() { "—" } else { &identity },
                        &out_sha[..16.min(out_sha.len())]
                    ),
                );
                log(LOG_INFO, "开始运行上游 verify.py 独立字节级校验…");

                let verify_req = json::obj(vec![
                    ("kind", JsonValue::String(kind.to_string())),
                    (
                        "toolkit_root",
                        JsonValue::String(toolkit_root.to_string_lossy().into_owned()),
                    ),
                    (
                        "python_bin",
                        JsonValue::String(python_bin.to_string_lossy().into_owned()),
                    ),
                    (
                        "firmware_path",
                        JsonValue::String(firmware_path.to_string_lossy().into_owned()),
                    ),
                    (
                        "output_bin",
                        JsonValue::String(out_bin.to_string_lossy().into_owned()),
                    ),
                    (
                        "features",
                        JsonValue::Array(features.into_iter().map(JsonValue::String).collect()),
                    ),
                    ("version", JsonValue::String(version.to_string())),
                    ("tag", JsonValue::String(tag.to_string())),
                ]);

                let vres = verify_firmware(&verify_req, &mut log);
                let passed = vres
                    .get("passed")
                    .and_then(|v| match v {
                        JsonValue::Bool(b) => Some(*b),
                        _ => None,
                    })
                    .unwrap_or(false);
                if let Some(vid) = vres.get_str("output_identity").filter(|s| !s.is_empty()) {
                    identity = vid.to_string();
                }

                json::obj(vec![
                    ("ok", JsonValue::Bool(true)),
                    ("cancelled", JsonValue::Bool(false)),
                    (
                        "output_dir",
                        JsonValue::String(out_dir.to_string_lossy().into_owned()),
                    ),
                    (
                        "output_bin",
                        JsonValue::String(out_bin.to_string_lossy().into_owned()),
                    ),
                    ("output_sha256", JsonValue::String(out_sha)),
                    ("output_identity", JsonValue::String(identity)),
                    (
                        "verify_status",
                        JsonValue::String(if passed { "PASS" } else { "FAILED" }.into()),
                    ),
                    ("error", JsonValue::String(String::new())),
                ])
            }
            Err(e) => {
                log(LOG_ERROR, &e);
                build_error(&e, false)
            }
        }
    }
}

pub fn verify_firmware<F>(req: &JsonValue, mut log: F) -> JsonValue
where
    F: FnMut(i32, &str),
{
    let kind = req.get_str("kind").unwrap_or("nfp");
    let toolkit_root = PathBuf::from(req.get_str("toolkit_root").unwrap_or(""));
    let firmware_path = PathBuf::from(req.get_str("firmware_path").unwrap_or(""));
    let output_bin = PathBuf::from(req.get_str("output_bin").unwrap_or(""));
    let explicit_py = req.get_str("python_bin");

    if !output_bin.is_file() {
        return json::obj(vec![
            ("ok", JsonValue::Bool(false)),
            ("passed", JsonValue::Bool(false)),
            ("status", JsonValue::String("ERROR".into())),
            ("error", JsonValue::String("输出固件文件不存在".into())),
        ]);
    }

    if kind == "fenestra" {
        return match sha256::sha256_file(&output_bin) {
            Ok((sha, _)) => {
                let passed = sha == FENESTRA_RESULT_SHA;
                if passed {
                    log(LOG_OK, "独立校验 PASS（与官方 r10 基线 SHA-256 一致）");
                } else {
                    log(LOG_WARN, "产物 SHA-256 与官方 r10 基线不一致");
                }
                json::obj(vec![
                    ("ok", JsonValue::Bool(true)),
                    ("passed", JsonValue::Bool(passed)),
                    (
                        "status",
                        JsonValue::String(if passed { "BASELINE_MATCH" } else { "NON_BASELINE" }.into()),
                    ),
                    ("output_identity", JsonValue::String("cold-retry3".into())),
                    ("output_sha256", JsonValue::String(sha)),
                    ("error", JsonValue::String(String::new())),
                ])
            }
            Err(e) => json::obj(vec![
                ("ok", JsonValue::Bool(false)),
                ("passed", JsonValue::Bool(false)),
                ("status", JsonValue::String("ERROR".into())),
                ("error", JsonValue::String(format!("读取输出固件失败：{}", e))),
            ]),
        };
    }

    let python_bin = match resolve_python_bin(explicit_py, &toolkit_root) {
        Ok(p) => p,
        Err(e) => {
            log(LOG_ERROR, &e);
            return json::obj(vec![
                ("ok", JsonValue::Bool(false)),
                ("passed", JsonValue::Bool(false)),
                ("status", JsonValue::String("ERROR".into())),
                ("error", JsonValue::String(e)),
            ]);
        }
    };

    let features = req.get_string_vec("features");
    let version = req.get_str("version").unwrap_or("");
    let tag = req.get_str("tag").unwrap_or("p0");

    let mut args = vec![
        toolkit_root.join("verify.py").to_string_lossy().into_owned(),
        firmware_path.to_string_lossy().into_owned(),
        output_bin.to_string_lossy().into_owned(),
        "--features".to_string(),
    ];
    args.extend(features);
    args.extend([
        "--version".to_string(),
        version.to_string(),
        "--tag".to_string(),
        tag.to_string(),
    ]);

    match run_engine_process(&python_bin, &toolkit_root, &args, &mut log) {
        Ok((code, raw)) => {
            let report = json::parse_tail_json(&raw);
            let status = report
                .as_ref()
                .and_then(|r| r.get_str("status"))
                .unwrap_or("FAILED");
            let identity = report
                .as_ref()
                .and_then(|r| r.get_str("output_identity"))
                .unwrap_or("")
                .to_string();
            let passed = code == 0 && status == "PASS";
            if passed {
                log(LOG_OK, "独立校验 PASS（字节级比对通过）");
            } else {
                log(LOG_ERROR, "独立校验未通过");
            }
            let out_sha = sha256::sha256_file(&output_bin)
                .map(|(h, _)| h)
                .unwrap_or_default();
            json::obj(vec![
                ("ok", JsonValue::Bool(true)),
                ("passed", JsonValue::Bool(passed)),
                ("status", JsonValue::String(status.to_string())),
                ("output_identity", JsonValue::String(identity)),
                ("output_sha256", JsonValue::String(out_sha)),
                ("error", JsonValue::String(String::new())),
            ])
        }
        Err(e) => {
            log(LOG_ERROR, &e);
            json::obj(vec![
                ("ok", JsonValue::Bool(false)),
                ("passed", JsonValue::Bool(false)),
                ("status", JsonValue::String("ERROR".into())),
                ("error", JsonValue::String(e)),
            ])
        }
    }
}

fn build_error(msg: &str, cancelled: bool) -> JsonValue {
    json::obj(vec![
        ("ok", JsonValue::Bool(false)),
        ("cancelled", JsonValue::Bool(cancelled)),
        ("output_dir", JsonValue::String(String::new())),
        ("output_bin", JsonValue::String(String::new())),
        ("output_sha256", JsonValue::String(String::new())),
        ("output_identity", JsonValue::String(String::new())),
        ("verify_status", JsonValue::String("FAILED".into())),
        ("error", JsonValue::String(msg.to_string())),
    ])
}

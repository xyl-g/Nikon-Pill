//! Toolkit discovery, upstream metadata inspection, identity validation, and runtime resolution.

use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

use crate::json::{self, JsonValue};
use crate::sha256;

/// Official Nikon Z8 C 3.11 stock firmware SHA-256.
pub const STOCK_INPUT_SHA: &str =
    "d67413c2ede6b9ce8887175f20700bd9fbad2a973a4820968c45503d15d80d96";

/// Fenestra Z8 r10 pinned patch & baseline output hashes.
pub const FENESTRA_PATCH_SHA: &str =
    "395b05e5db84c464e6cb44b178623cf5d237cd9aef5d8ed9ad0b8cfc244758a1";
pub const FENESTRA_RESULT_SHA: &str =
    "0a9cdd079ab09136982a7bbcb2f3c0ffbe64a12f79cff27d5d5a5da833d7ee43";

#[derive(Debug, Clone)]
pub struct ToolkitInfo {
    pub kind: String,
    pub root: PathBuf,
    pub features: Vec<String>,
    pub mode: String,
    pub ready: bool,
    pub patch_file: Option<PathBuf>,
    pub notes: Vec<String>,
    pub expected_input_sha: String,
    pub expected_result_sha: String,
}

impl ToolkitInfo {
    pub fn to_json(&self) -> JsonValue {
        json::obj(vec![
            ("ok", JsonValue::Bool(true)),
            ("kind", JsonValue::String(self.kind.clone())),
            ("root", JsonValue::String(self.root.to_string_lossy().into_owned())),
            (
                "features",
                JsonValue::Array(
                    self.features
                        .iter()
                        .map(|s| JsonValue::String(s.clone()))
                        .collect(),
                ),
            ),
            ("mode", JsonValue::String(self.mode.clone())),
            ("ready", JsonValue::Bool(self.ready)),
            (
                "patch_file",
                match &self.patch_file {
                    Some(p) => JsonValue::String(p.to_string_lossy().into_owned()),
                    None => JsonValue::Null,
                },
            ),
            (
                "notes",
                JsonValue::Array(
                    self.notes
                        .iter()
                        .map(|s| JsonValue::String(s.clone()))
                        .collect(),
                ),
            ),
            (
                "expected_input_sha",
                JsonValue::String(self.expected_input_sha.clone()),
            ),
            (
                "expected_result_sha",
                JsonValue::String(self.expected_result_sha.clone()),
            ),
        ])
    }
}

/// Validate `NN.NN` public version format.
pub fn is_valid_version(version: &str) -> bool {
    let b = version.as_bytes();
    b.len() == 5
        && b[0].is_ascii_digit()
        && b[1].is_ascii_digit()
        && b[2] == b'.'
        && b[3].is_ascii_digit()
        && b[4].is_ascii_digit()
}

/// Validate `[a-z][0-9]` internal tag format.
pub fn is_valid_tag(tag: &str) -> bool {
    let b = tag.as_bytes();
    b.len() == 2 && b[0].is_ascii_lowercase() && b[1].is_ascii_digit()
}

/// Same naming rule as NFP `patch.py`: `04.06` -> `Z_8_0406.bin`.
pub fn nfp_output_name(version: &str) -> String {
    format!("Z_8_{}.bin", version.replace('.', ""))
}

/// Parse `FEATURES = (...)` tuple from NFP `features.py`.
pub fn parse_features_py(content: &str) -> Option<Vec<String>> {
    let idx = content.find("FEATURES")?;
    let rest = &content[idx..];
    let eq = rest.find('=')?;
    let after_eq = &rest[eq + 1..];
    let open = after_eq.find('(')?;
    let inside = &after_eq[open + 1..];
    let close = inside.find(')')?;
    let body = &inside[..close];

    let mut out = Vec::new();
    for part in body.split(',') {
        let trimmed = part.trim().trim_matches(|c| c == '\'' || c == '"');
        if !trimmed.is_empty() {
            out.push(trimmed.to_string());
        }
    }
    if out.is_empty() {
        None
    } else {
        Some(out)
    }
}

pub fn read_nfp_expected_input_sha(root: &Path) -> String {
    let path = root.join("resources").join("input.json");
    if let Ok(text) = fs::read_to_string(path) {
        if let Ok(val) = json::parse(&text) {
            if let Some(s) = val.get_str("sha256") {
                return s.to_string();
            }
        }
    }
    STOCK_INPUT_SHA.to_string()
}

pub fn detect_toolkit(
    kind: &str,
    explicit_root: Option<&str>,
    resources_dir: Option<&str>,
) -> Result<ToolkitInfo, String> {
    let bundled_sub = match kind {
        "fenestra" => "fenestra",
        "fenestra-v71" => "fenestra-v71",
        _ => "nfp",
    };
    let bundled_path = resources_dir
        .filter(|s| !s.is_empty())
        .map(|d| PathBuf::from(d).join(bundled_sub))
        .filter(|p| p.is_dir())
        .map(|p| unwrap_nested_toolkit_dir(p, kind));

    let (root, is_bundled) = if let Some(explicit) = explicit_root.filter(|s| !s.is_empty()) {
        (unwrap_nested_toolkit_dir(PathBuf::from(explicit), kind), false)
    } else if let Some(b) = bundled_path {
        (b, true)
    } else {
        // Developer fallback: look for local vendor/ directory relative to CWD or executable.
        if let Some(dev) = find_dev_vendor(kind) {
            (dev, false)
        } else {
            return Err(match kind {
                "fenestra" => "未找到 Fenestra (cold-retry3) 工具包目录".to_string(),
                "fenestra-v71" => "未找到 Fenestra V71.7-r7 工具包目录".to_string(),
                _ => "未找到 NikonFirmwarePatch 工具包目录".to_string(),
            });
        }
    };

    match kind {
        "fenestra" => detect_fenestra(&root, is_bundled),
        "fenestra-v71" => detect_nfp_like(&root, is_bundled, "fenestra-v71"),
        _ => detect_nfp_like(&root, is_bundled, "nfp"),
    }
}

fn unwrap_nested_toolkit_dir(dir: PathBuf, kind: &str) -> PathBuf {
    let marker = if kind == "fenestra" {
        "patcher.py"
    } else {
        "patch.py"
    };
    if dir.join(marker).is_file() {
        return dir;
    }
    // Resiliently handle non-standard release ZIPs that nest an extra top-level folder
    // or place nfp-builder under research/z8-live/nfp-builder.
    let nested_nfp = dir.join("research").join("z8-live").join("nfp-builder");
    if nested_nfp.join(marker).is_file() {
        return nested_nfp;
    }
    if let Ok(entries) = fs::read_dir(&dir) {
        for entry in entries.flatten() {
            let p = entry.path();
            if p.is_dir() && p.join(marker).is_file() {
                return p;
            }
        }
    }
    dir
}

fn find_dev_vendor(kind: &str) -> Option<PathBuf> {
    let mut candidates = Vec::new();
    if let Ok(cwd) = std::env::current_dir() {
        match kind {
            "fenestra" => {
                candidates.push(cwd.join("vendor").join("fenestra-z8"));
            }
            "fenestra-v71" => {
                candidates.push(cwd.join("vendor").join("fenestra-v71"));
                candidates.push(cwd.join("vendor").join("NikonFirmwarePatch-v71.7-r7"));
                candidates.push(
                    cwd.join("vendor")
                        .join("fenestra-ycx81")
                        .join("research")
                        .join("z8-live")
                        .join("nfp-builder"),
                );
            }
            _ => {
                candidates.push(cwd.join("vendor").join("nfp"));
                candidates.push(cwd.join("vendor").join("NikonFirmwarePatch-v0.5.1"));
                candidates.push(cwd.join("vendor").join("NikonFirmwarePatch-v0.5.0"));
            }
        }
    }
    let marker = if kind == "fenestra" {
        "patcher.py"
    } else {
        "patch.py"
    };
    candidates.into_iter().find(|p| p.join(marker).is_file())
}

fn detect_nfp_like(root: &Path, is_bundled: bool, kind_label: &str) -> Result<ToolkitInfo, String> {
    let required = [
        root.join("patch.py"),
        root.join("verify.py"),
        root.join("features.py"),
        root.join("resources").join("combinations.json"),
    ];
    for p in &required {
        if !p.is_file() {
            let name = p
                .file_name()
                .map(|n| n.to_string_lossy().into_owned())
                .unwrap_or_default();
            return Err(format!("工具包不完整：缺少 {}", name));
        }
    }

    let features_src =
        fs::read_to_string(root.join("features.py")).map_err(|e| format!("读取 features.py 失败：{}", e))?;
    let features = parse_features_py(&features_src)
        .ok_or_else(|| "无法从 features.py 解析 FEATURES 定义".to_string())?;

    let resources = root.join("resources");
    let mut prebuilt_count = 0usize;
    if let Ok(text) = fs::read_to_string(resources.join("compiled.json")) {
        if let Ok(val) = json::parse(&text) {
            if let Some(units) = val.get("units").and_then(|u| u.as_object()) {
                for unit in units.keys() {
                    if resources.join(format!("{}.bin", unit)).is_file() {
                        prebuilt_count += 1;
                    }
                }
            } else if let Some(units) = val.get("units").and_then(|u| u.as_array()) {
                for unit in units {
                    if let Some(name) = unit.as_str() {
                        if resources.join(format!("{}.bin", name)).is_file() {
                            prebuilt_count += 1;
                        }
                    }
                }
            }
        }
    }

    let expected_input_sha = read_nfp_expected_input_sha(root);
    let mut notes = Vec::new();
    let (mode, ready) = if is_bundled {
        notes.push(if kind_label == "fenestra-v71" {
            "⚠ 实验分支：YCX81 非标准发布包，可靠性与实机验证较弱，请谨慎使用".to_string()
        } else if prebuilt_count > 0 {
            format!("内置官方 Release 工具包（{} 个预编译补丁单元）", prebuilt_count)
        } else {
            "内置完整工具包（预编译单元随应用分发）".to_string()
        });
        ("bundled".to_string(), true)
    } else if prebuilt_count > 0 {
        notes.push(format!("预编译补丁单元 {} 个：构建无需编译器", prebuilt_count));
        ("prebuilt".to_string(), true)
    } else if which_executable("clang").is_some() {
        notes.push("源码模式：检测到本机 clang 编译器".to_string());
        ("source".to_string(), true)
    } else {
        notes.push("源码模式：未找到 clang，请改用官方 Release 工具包".to_string());
        ("source".to_string(), false)
    };

    if kind_label == "fenestra-v71" && !is_bundled {
        notes.push("⚠ 实验分支：YCX81 非标准发布包，可靠性与实机验证较弱，请谨慎使用".to_string());
    }

    Ok(ToolkitInfo {
        kind: kind_label.to_string(),
        root: root.to_path_buf(),
        features,
        mode,
        ready,
        patch_file: None,
        notes,
        expected_input_sha,
        expected_result_sha: String::new(),
    })
}

fn find_fenestra_patch(root: &Path) -> Option<PathBuf> {
    let direct = root.join("cold-retry3.fxpatch");
    if direct.is_file() {
        return Some(direct);
    }
    for sub in ["releases", "assets", "."] {
        let dir = root.join(sub);
        if let Ok(entries) = fs::read_dir(dir) {
            for entry in entries.flatten() {
                let p = entry.path();
                if p.is_file()
                    && p.extension()
                        .and_then(|e| e.to_str())
                        .map(|e| e.eq_ignore_ascii_case("fxpatch"))
                        .unwrap_or(false)
                {
                    return Some(p);
                }
            }
        }
    }
    None
}

fn detect_fenestra(root: &Path, is_bundled: bool) -> Result<ToolkitInfo, String> {
    let patcher_py = root.join("patcher.py");
    if !patcher_py.is_file() {
        return Err(format!(
            "Fenestra 工具包不完整：缺少 patcher.py（{}）",
            root.display()
        ));
    }
    let mode = if is_bundled { "bundled" } else { "source" }.to_string();
    let patch = find_fenestra_patch(root);
    let mut notes = Vec::new();
    let ready = patch.is_some();

    if let Some(ref p) = patch {
        match sha256::sha256_file(p) {
            Ok((digest, _)) if digest == FENESTRA_PATCH_SHA => {
                notes.push("cold-retry3.fxpatch 校验一致（官方 r10 基线）".to_string());
                notes.push(format!("预期产物 SHA-256 {}…", &FENESTRA_RESULT_SHA[..12]));
            }
            Ok((digest, _)) => {
                notes.push(format!(
                    "警告：fxpatch SHA-256 非官方基线（{}…），产物将不做预校验",
                    &digest[..12.min(digest.len())]
                ));
            }
            Err(e) => {
                notes.push(format!("无法读取 fxpatch 哈希：{}", e));
            }
        }
    } else {
        notes.push("未找到 .fxpatch 补丁文件；请将 cold-retry3.fxpatch 放入工具包目录".to_string());
    }

    Ok(ToolkitInfo {
        kind: "fenestra".to_string(),
        root: root.to_path_buf(),
        features: Vec::new(),
        mode,
        ready,
        patch_file: patch,
        notes,
        expected_input_sha: STOCK_INPUT_SHA.to_string(),
        expected_result_sha: FENESTRA_RESULT_SHA.to_string(),
    })
}

/// Resolve the Python runtime executable used to invoke upstream release scripts.
/// Priority:
/// 1. Explicit `python_bin` passed by caller
/// 2. Bundled standalone Python next to `toolkit_root` (e.g. `Resources/python/bin/python3` or `python/python.exe`)
/// 3. System `python3` / `python`
pub fn resolve_python_bin(explicit: Option<&str>, toolkit_root: &Path) -> Result<PathBuf, String> {
    if let Some(p) = explicit.filter(|s| !s.is_empty()) {
        let pb = PathBuf::from(p);
        if pb.is_file() {
            return Ok(pb);
        }
    }

    // Look in parent Resources directory (bundled runtime).
    if let Some(parent) = toolkit_root.parent() {
        let bundled_candidates = [
            parent.join("python").join("bin").join("python3"),
            parent.join("python").join("python.exe"),
            parent.join("runtime").join("bin").join("python3"),
            parent.join("runtime").join("python.exe"),
        ];
        for cand in bundled_candidates {
            if cand.is_file() {
                return Ok(cand);
            }
        }
    }

    // Fallback to system Python (developer mode).
    for name in ["python3", "python"] {
        if let Some(found) = which_executable(name) {
            return Ok(found);
        }
    }

    Err("未找到内置或系统 Python 运行时".to_string())
}

fn which_executable(name: &str) -> Option<PathBuf> {
    let path_var = std::env::var_os("PATH")?;
    for dir in std::env::split_paths(&path_var) {
        let cand = dir.join(name);
        if cand.is_file() {
            return Some(cand);
        }
        #[cfg(windows)]
        {
            let exe = dir.join(format!("{}.exe", name));
            if exe.is_file() {
                return Some(exe);
            }
        }
    }
    // Check common macOS Homebrew locations when launched from Finder.
    #[cfg(target_os = "macos")]
    {
        for dir in ["/opt/homebrew/bin", "/usr/local/bin", "/usr/bin"] {
            let cand = Path::new(dir).join(name);
            if cand.is_file() {
                return Some(cand);
            }
        }
    }
    let _ = Command::new(name);
    None
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn identity_validation() {
        assert!(is_valid_version("04.08"));
        assert!(!is_valid_version("4.08"));
        assert!(!is_valid_version("04.8"));
        assert!(is_valid_tag("p0"));
        assert!(!is_valid_tag("P0"));
        assert!(!is_valid_tag("p10"));
        assert_eq!(nfp_output_name("04.08"), "Z_8_0408.bin");
    }

    #[test]
    fn parse_features_tuple() {
        let src = "FEATURES = ('video-recording', 'log-colour', 'still-photo-tools', 'raw-precapture')";
        assert_eq!(
            parse_features_py(src),
            Some(vec![
                "video-recording".to_string(),
                "log-colour".to_string(),
                "still-photo-tools".to_string(),
                "raw-precapture".to_string(),
            ])
        );
    }
}

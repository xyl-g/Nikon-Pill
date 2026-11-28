import Foundation
import CNikonPillCore

struct ToolkitInfoDTO: Decodable, Sendable {
    let ok: Bool
    let kind: String?
    let root: String?
    let features: [String]?
    let mode: String?
    let ready: Bool?
    let patch_file: String?
    let notes: [String]?
    let expected_input_sha: String?
    let expected_result_sha: String?
    let error: String?
}

struct IdentityValidationDTO: Decodable, Sendable {
    let version_ok: Bool
    let tag_ok: Bool
    let output_filename: String?
}

struct CheckResponseDTO: Decodable, Sendable {
    let ok: Bool
    let compatible: Bool?
    let status: String?
    let identity: String?
    let actual_sha256: String?
    let expected_sha256: String?
    let error: String?
}

struct BuildResponseDTO: Decodable, Sendable {
    let ok: Bool
    let cancelled: Bool?
    let output_dir: String?
    let output_bin: String?
    let output_sha256: String?
    let output_identity: String?
    let verify_status: String?
    let error: String?
}

struct VerifyResponseDTO: Decodable, Sendable {
    let ok: Bool
    let passed: Bool?
    let status: String?
    let output_identity: String?
    let output_sha256: String?
    let error: String?
}

final class LogBox {
    let handler: (Int32, String) -> Void
    init(_ handler: @escaping (Int32, String) -> Void) {
        self.handler = handler
    }
}

private let cLogTrampoline: NpLogCallback = { level, message, userData in
    guard let userData = userData, let message = message else { return }
    let box = Unmanaged<LogBox>.fromOpaque(userData).takeUnretainedValue()
    let str = String(cString: message)
    box.handler(level, str)
}

enum RustBridge {
    private static func takeString(_ ptr: UnsafeMutablePointer<CChar>?) -> String {
        guard let ptr = ptr else { return "{}" }
        defer { np_free_string(ptr) }
        return String(cString: ptr)
    }

    private static func decode<T: Decodable>(_ jsonString: String, as type: T.Type) -> T? {
        guard let data = jsonString.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func coreVersion() -> String {
        takeString(np_version())
    }

    static func detectToolkit(kind: String, rootDir: String?, resourcesDir: String?) -> ToolkitInfoDTO {
        let raw = kind.withCString { kPtr in
            (rootDir ?? "").withCString { rPtr in
                (resourcesDir ?? "").withCString { resPtr in
                    takeString(np_detect_toolkit(kPtr, rPtr, resPtr))
                }
            }
        }
        return decode(raw, as: ToolkitInfoDTO.self)
            ?? ToolkitInfoDTO(
                ok: false, kind: kind, root: nil, features: nil, mode: nil,
                ready: false, patch_file: nil, notes: nil,
                expected_input_sha: nil, expected_result_sha: nil,
                error: "无法解析 Rust 核心返回的 JSON"
            )
    }

    static func validateIdentity(version: String, tag: String) -> IdentityValidationDTO {
        let raw = version.withCString { vPtr in
            tag.withCString { tPtr in
                takeString(np_validate_identity(vPtr, tPtr))
            }
        }
        return decode(raw, as: IdentityValidationDTO.self)
            ?? IdentityValidationDTO(version_ok: false, tag_ok: false, output_filename: nil)
    }

    static func cancelCurrentTask() {
        np_cancel_current_task()
    }

    static func checkFirmware(
        kind: String,
        toolkitRoot: String,
        firmwarePath: String,
        onLog: @escaping (Int32, String) -> Void
    ) -> CheckResponseDTO {
        let payload: [String: Any] = [
            "kind": kind,
            "toolkit_root": toolkitRoot,
            "firmware_path": firmwarePath
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let reqStr = String(data: data, encoding: .utf8) else {
            return CheckResponseDTO(ok: false, compatible: false, status: "ERROR", identity: nil, actual_sha256: nil, expected_sha256: nil, error: "请求编码失败")
        }
        let box = LogBox(onLog)
        let opaque = Unmanaged.passUnretained(box).toOpaque()
        let raw = reqStr.withCString { ptr in
            takeString(np_check_firmware(ptr, cLogTrampoline, opaque))
        }
        return decode(raw, as: CheckResponseDTO.self)
            ?? CheckResponseDTO(ok: false, compatible: false, status: "ERROR", identity: nil, actual_sha256: nil, expected_sha256: nil, error: "无法解析校验结果")
    }

    static func buildFirmware(
        kind: String,
        toolkitRoot: String,
        firmwarePath: String,
        features: [String],
        version: String,
        tag: String,
        outputBaseDir: String,
        patchFile: String?,
        onLog: @escaping (Int32, String) -> Void
    ) -> BuildResponseDTO {
        var payload: [String: Any] = [
            "kind": kind,
            "toolkit_root": toolkitRoot,
            "firmware_path": firmwarePath,
            "features": features,
            "version": version,
            "tag": tag,
            "output_base_dir": outputBaseDir
        ]
        if let patchFile, !patchFile.isEmpty {
            payload["patch_file"] = patchFile
        }
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let reqStr = String(data: data, encoding: .utf8) else {
            return BuildResponseDTO(ok: false, cancelled: false, output_dir: nil, output_bin: nil, output_sha256: nil, output_identity: nil, verify_status: "FAILED", error: "请求编码失败")
        }
        let box = LogBox(onLog)
        let opaque = Unmanaged.passUnretained(box).toOpaque()
        let raw = reqStr.withCString { ptr in
            takeString(np_build_firmware(ptr, cLogTrampoline, opaque))
        }
        return decode(raw, as: BuildResponseDTO.self)
            ?? BuildResponseDTO(ok: false, cancelled: false, output_dir: nil, output_bin: nil, output_sha256: nil, output_identity: nil, verify_status: "FAILED", error: "无法解析构建结果")
    }

    static func verifyFirmware(
        kind: String,
        toolkitRoot: String,
        firmwarePath: String,
        outputBin: String,
        features: [String],
        version: String,
        tag: String,
        onLog: @escaping (Int32, String) -> Void
    ) -> VerifyResponseDTO {
        let payload: [String: Any] = [
            "kind": kind,
            "toolkit_root": toolkitRoot,
            "firmware_path": firmwarePath,
            "output_bin": outputBin,
            "features": features,
            "version": version,
            "tag": tag
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload),
              let reqStr = String(data: data, encoding: .utf8) else {
            return VerifyResponseDTO(ok: false, passed: false, status: "ERROR", output_identity: nil, output_sha256: nil, error: "请求编码失败")
        }
        let box = LogBox(onLog)
        let opaque = Unmanaged.passUnretained(box).toOpaque()
        let raw = reqStr.withCString { ptr in
            takeString(np_verify_firmware(ptr, cLogTrampoline, opaque))
        }
        return decode(raw, as: VerifyResponseDTO.self)
            ?? VerifyResponseDTO(ok: false, passed: false, status: "ERROR", output_identity: nil, output_sha256: nil, error: "无法解析校验结果")
    }
}

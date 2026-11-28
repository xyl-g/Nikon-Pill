using System.Runtime.InteropServices;
using System.Text.Json;
using System.Text.Json.Serialization;

namespace NikonPill.Services;

public sealed record ToolkitInfoDto(
    [property: JsonPropertyName("ok")] bool Ok,
    [property: JsonPropertyName("kind")] string? Kind,
    [property: JsonPropertyName("root")] string? Root,
    [property: JsonPropertyName("features")] List<string>? Features,
    [property: JsonPropertyName("mode")] string? Mode,
    [property: JsonPropertyName("ready")] bool? Ready,
    [property: JsonPropertyName("patch_file")] string? PatchFile,
    [property: JsonPropertyName("notes")] List<string>? Notes,
    [property: JsonPropertyName("expected_input_sha")] string? ExpectedInputSha,
    [property: JsonPropertyName("expected_result_sha")] string? ExpectedResultSha,
    [property: JsonPropertyName("error")] string? Error
);

public sealed record IdentityValidationDto(
    [property: JsonPropertyName("version_ok")] bool VersionOk,
    [property: JsonPropertyName("tag_ok")] bool TagOk,
    [property: JsonPropertyName("output_filename")] string? OutputFilename
);

public sealed record CheckResponseDto(
    [property: JsonPropertyName("ok")] bool Ok,
    [property: JsonPropertyName("compatible")] bool? Compatible,
    [property: JsonPropertyName("status")] string? Status,
    [property: JsonPropertyName("identity")] string? Identity,
    [property: JsonPropertyName("actual_sha256")] string? ActualSha256,
    [property: JsonPropertyName("expected_sha256")] string? ExpectedSha256,
    [property: JsonPropertyName("error")] string? Error
);

public sealed record BuildResponseDto(
    [property: JsonPropertyName("ok")] bool Ok,
    [property: JsonPropertyName("cancelled")] bool? Cancelled,
    [property: JsonPropertyName("output_dir")] string? OutputDir,
    [property: JsonPropertyName("output_bin")] string? OutputBin,
    [property: JsonPropertyName("output_sha256")] string? OutputSha256,
    [property: JsonPropertyName("output_identity")] string? OutputIdentity,
    [property: JsonPropertyName("verify_status")] string? VerifyStatus,
    [property: JsonPropertyName("error")] string? Error
);

public sealed record VerifyResponseDto(
    [property: JsonPropertyName("ok")] bool Ok,
    [property: JsonPropertyName("passed")] bool? Passed,
    [property: JsonPropertyName("status")] string? Status,
    [property: JsonPropertyName("output_identity")] string? OutputIdentity,
    [property: JsonPropertyName("output_sha256")] string? OutputSha256,
    [property: JsonPropertyName("error")] string? Error
);

public static class RustBridge
{
    private const string DllName = "nikon_pill_core.dll";

    [UnmanagedFunctionPointer(CallingConvention.Cdecl)]
    private delegate void NativeLogCallback(int level, nint messagePtr, nint userData);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    private static extern void np_free_string(nint ptr);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    private static extern nint np_version();

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    private static extern nint np_detect_toolkit(
        [MarshalAs(UnmanagedType.LPUTF8Str)] string kind,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string rootDir,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string resourcesDir);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    private static extern nint np_validate_identity(
        [MarshalAs(UnmanagedType.LPUTF8Str)] string version,
        [MarshalAs(UnmanagedType.LPUTF8Str)] string tag);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    private static extern void np_cancel_current_task();

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    private static extern nint np_check_firmware(
        [MarshalAs(UnmanagedType.LPUTF8Str)] string requestJson,
        NativeLogCallback? logCb,
        nint userData);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    private static extern nint np_build_firmware(
        [MarshalAs(UnmanagedType.LPUTF8Str)] string requestJson,
        NativeLogCallback? logCb,
        nint userData);

    [DllImport(DllName, CallingConvention = CallingConvention.Cdecl)]
    private static extern nint np_verify_firmware(
        [MarshalAs(UnmanagedType.LPUTF8Str)] string requestJson,
        NativeLogCallback? logCb,
        nint userData);

    private static string TakeString(nint ptr)
    {
        if (ptr == nint.Zero) return "{}";
        try
        {
            return Marshal.PtrToStringUTF8(ptr) ?? "{}";
        }
        finally
        {
            np_free_string(ptr);
        }
    }

    public static string CoreVersion() => TakeString(np_version());

    public static void CancelCurrentTask() => np_cancel_current_task();

    public static ToolkitInfoDto DetectToolkit(string kind, string? rootDir, string? resourcesDir)
    {
        var raw = TakeString(np_detect_toolkit(kind, rootDir ?? "", resourcesDir ?? ""));
        return JsonSerializer.Deserialize<ToolkitInfoDto>(raw)
            ?? new ToolkitInfoDto(false, kind, null, null, null, false, null, null, null, null, "解析 Rust 核心 JSON 失败");
    }

    public static IdentityValidationDto ValidateIdentity(string version, string tag)
    {
        var raw = TakeString(np_validate_identity(version, tag));
        return JsonSerializer.Deserialize<IdentityValidationDto>(raw)
            ?? new IdentityValidationDto(false, false, null);
    }

    public static CheckResponseDto CheckFirmware(
        string kind,
        string toolkitRoot,
        string firmwarePath,
        Action<int, string> onLog)
    {
        var req = JsonSerializer.Serialize(new
        {
            kind,
            toolkit_root = toolkitRoot,
            firmware_path = firmwarePath
        });
        NativeLogCallback cb = (lvl, msgPtr, _) =>
        {
            var msg = Marshal.PtrToStringUTF8(msgPtr);
            if (!string.IsNullOrEmpty(msg)) onLog(lvl, msg);
        };
        var raw = TakeString(np_check_firmware(req, cb, nint.Zero));
        GC.KeepAlive(cb);
        return JsonSerializer.Deserialize<CheckResponseDto>(raw)
            ?? new CheckResponseDto(false, false, "ERROR", null, null, null, "解析校验结果失败");
    }

    public static BuildResponseDto BuildFirmware(
        string kind,
        string toolkitRoot,
        string firmwarePath,
        IReadOnlyList<string> features,
        string version,
        string tag,
        string outputBaseDir,
        string? patchFile,
        Action<int, string> onLog)
    {
        var req = JsonSerializer.Serialize(new
        {
            kind,
            toolkit_root = toolkitRoot,
            firmware_path = firmwarePath,
            features,
            version,
            tag,
            output_base_dir = outputBaseDir,
            patch_file = patchFile ?? ""
        });
        NativeLogCallback cb = (lvl, msgPtr, _) =>
        {
            var msg = Marshal.PtrToStringUTF8(msgPtr);
            if (!string.IsNullOrEmpty(msg)) onLog(lvl, msg);
        };
        var raw = TakeString(np_build_firmware(req, cb, nint.Zero));
        GC.KeepAlive(cb);
        return JsonSerializer.Deserialize<BuildResponseDto>(raw)
            ?? new BuildResponseDto(false, false, null, null, null, null, "FAILED", "解析构建结果失败");
    }

    public static VerifyResponseDto VerifyFirmware(
        string kind,
        string toolkitRoot,
        string firmwarePath,
        string outputBin,
        IReadOnlyList<string> features,
        string version,
        string tag,
        Action<int, string> onLog)
    {
        var req = JsonSerializer.Serialize(new
        {
            kind,
            toolkit_root = toolkitRoot,
            firmware_path = firmwarePath,
            output_bin = outputBin,
            features,
            version,
            tag
        });
        NativeLogCallback cb = (lvl, msgPtr, _) =>
        {
            var msg = Marshal.PtrToStringUTF8(msgPtr);
            if (!string.IsNullOrEmpty(msg)) onLog(lvl, msg);
        };
        var raw = TakeString(np_verify_firmware(req, cb, nint.Zero));
        GC.KeepAlive(cb);
        return JsonSerializer.Deserialize<VerifyResponseDto>(raw)
            ?? new VerifyResponseDto(false, false, "ERROR", null, null, "解析校验结果失败");
    }
}

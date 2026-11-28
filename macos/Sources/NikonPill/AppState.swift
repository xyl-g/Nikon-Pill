import AppKit
import Foundation
import SwiftUI

enum ToolkitKind: String, CaseIterable, Identifiable {
    case nfp = "nfp"
    case fenestraV71 = "fenestra-v71"
    case fenestra = "fenestra"

    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .nfp: return "NikonFirmwarePatch"
        case .fenestraV71: return "Fenestra-YCX81"
        case .fenestra: return "Fenestra-PIPA12344"
        }
    }

    var shortMeta: String {
        switch self {
        case .nfp: return "4 功能组 · 15 种组合 · 原生菜单"
        case .fenestraV71: return "V71.7-r7 · 3D LUT · XM6 · 实况"
        case .fenestra: return "cold-retry3 r10 · Z8Mouldes"
        }
    }

    var title: String {
        switch self {
        case .nfp: return "NikonFirmwarePatch"
        case .fenestraV71: return "Fenestra-YCX81 (V71.7-r7)"
        case .fenestra: return "Fenestra-PIPA12344 (cold-retry3)"
        }
    }

    var usesCustomIdentity: Bool {
        self == .nfp || self == .fenestraV71
    }
}

struct FeatureMeta: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let icon: String
    let tags: [String]

    static func forKey(_ key: String) -> FeatureMeta {
        switch key {
        case "video-recording":
            return FeatureMeta(
                id: key, title: "视频录制",
                subtitle: "开放门 N-RAW 3:2、反挤压显示、ProRes 四档与 H.265 五档码率",
                icon: "video.fill", tags: ["8.3K / 4.1K 120p", "ProRes HQ★", "H.265"]
            )
        case "log-colour":
            return FeatureMeta(
                id: key, title: "Log 色彩",
                subtitle: "N-Log、S-Log3、Log3G10 三套曲线与色域，含标签、图标及取景辅助",
                icon: "camera.filters", tags: ["N-Log", "S-Log3", "Log3G10"]
            )
        case "still-photo-tools":
            return FeatureMeta(
                id: key, title: "静态拍照",
                subtitle: "10-bit SDR HEIF、4:3 / 2.39:1 / 65:24 (XPan) 裁切与机内像素位移合成",
                icon: "photo.stack.fill", tags: ["SDR HEIF", "XPan 65:24", "像素位移"]
            )
        case "raw-precapture":
            return FeatureMeta(
                id: key, title: "RAW 预拍",
                subtitle: "C15 / C30 RAW 预拍（FX / DX，HE / HE★），画质沿用普通菜单",
                icon: "bolt.horizontal.fill", tags: ["C15 / C30", "HE / HE★"]
            )
        case "framing":
            return FeatureMeta(
                id: key, title: "画面构图",
                subtitle: "开放门 3:2、N-RAW 四档画质与反挤压 1.25–2.00x",
                icon: "crop", tags: ["3:2", "N-RAW"]
            )
        case "video-quality":
            return FeatureMeta(
                id: key, title: "视频品质",
                subtitle: "ProRes 四档 + HQ 星标、H.265 五档码率",
                icon: "film.fill", tags: ["ProRes", "H.265"]
            )
        case "photo-tools":
            return FeatureMeta(
                id: key, title: "拍照工具",
                subtitle: "RAW 预拍 C15/C30 与机内像素偏移合成",
                icon: "camera.fill", tags: ["RAW 预拍", "像素位移"]
            )
        case "live-filmsim":
            return FeatureMeta(
                id: key, title: "实况 / 胶片 / 3D LUT (V71.7-r7)",
                subtitle: "实时 3D LUT 预览、CEVA-XM6 硬件 DSP 颗粒与 HDF、30fps 实况照片、C64 滤镜槽与竖屏录像（内含重定位 NFP v0.5.1）",
                icon: "sparkles", tags: ["3D LUT", "XM6 DSP", "实况", "含 NFP v0.5.1"]
            )
        default:
            return FeatureMeta(
                id: key, title: key,
                subtitle: "上游工具包功能组",
                icon: "puzzlepiece.extension.fill", tags: []
            )
        }
    }
}

enum LogLevel: Int32 {
    case info = 0
    case ok = 1
    case warn = 2
    case error = 3

    var label: String {
        switch self {
        case .info: return "INFO"
        case .ok: return "PASS"
        case .warn: return "WARN"
        case .error: return "ERR "
        }
    }

    var color: Color {
        switch self {
        case .info: return .secondary
        case .ok: return Color(red: 0.09, green: 0.64, blue: 0.29)
        case .warn: return Color(red: 0.78, green: 0.45, blue: 0.04)
        case .error: return Color(red: 0.86, green: 0.15, blue: 0.15)
        }
    }
}

struct LogEntry: Identifiable {
    let id = UUID()
    let timestamp: String
    let level: LogLevel
    let message: String
}

struct CheckErrorDetail {
    let expected: String
    let actual: String
    let message: String
}

struct BuildOutcome {
    let outputDir: String
    let outputBin: String
    let sha256: String
    let identity: String
    let features: [String]
    let verifyStatus: String
    let passed: Bool
}

@MainActor
final class AppState: ObservableObject {
    @Published var kind: ToolkitKind = .nfp
    @Published var toolkit: ToolkitInfoDTO?
    @Published var customToolkitDir: String = ""
    @Published var customFxPatchPath: String = ""

    @Published var firmwarePath: String = ""
    @Published var firmwareSizeBytes: Int64 = 0
    @Published var isChecking: Bool = false
    @Published var checkPassed: Bool = false
    @Published var checkIdentity: String = ""
    @Published var checkError: CheckErrorDetail?

    @Published var availableFeatures: [String] = [
        "video-recording", "log-colour", "still-photo-tools", "raw-precapture"
    ]
    @Published var selectedFeatures: Set<String> = [
        "video-recording", "log-colour", "still-photo-tools", "raw-precapture"
    ]

    @Published var version: String = "04.08"
    @Published var tag: String = "p0"
    @Published var outputDir: String = ""

    @Published var isBusy: Bool = false
    @Published var isVerifying: Bool = false
    @Published var logs: [LogEntry] = []
    @Published var outcome: BuildOutcome?
    @Published var copiedShaToast: Bool = false
    @Published var alertMessage: String?
    @Published var isDropTargeted: Bool = false
    @Published var isLogExpanded: Bool = false
    @Published var isCheckingUpdate: Bool = false
    @Published var availableUpdateVersion: String? = nil
    @Published var availableUpdateURL: URL? = nil
    @Published var updateStatusHint: String = ""

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var resourcesDir: String {
        Bundle.main.resourceURL?.path ?? ""
    }

    var isBundled: Bool {
        toolkit?.mode == "bundled"
    }

    var identityCheck: IdentityValidationDTO {
        RustBridge.validateIdentity(version: version, tag: tag)
    }

    var outputPreview: String {
        let base = outputDir.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty else { return "尚未选择输出目录" }
        if kind == .fenestra {
            return "\(base)/Z_8_0311-cold-retry3.bin（刷机时拷至存储卡根目录并改名为 Z_8_0311.bin）"
        }
        let v = version.trimmingCharacters(in: .whitespacesAndNewlines)
        let t = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        let check = identityCheck
        guard check.version_ok, let fname = check.output_filename, !fname.isEmpty else {
            return "填写有效版本号（NN.NN）后预览输出路径"
        }
        let extra = kind == .fenestraV71 ? " + FENESTRA/ (6 文件)" : ""
        return "\(base)/v\(v)-\(t.isEmpty ? "p0" : t)_<时间戳>/\(fname)\(extra) + manifest.json"
    }

    var blockingReasons: [String] {
        var reasons: [String] = []
        if toolkit?.ok != true || toolkit?.ready != true {
            reasons.append("工具包未就绪")
        }
        if firmwarePath.isEmpty {
            reasons.append("请选择原厂 Z_8_0311.bin")
        } else if isChecking {
            reasons.append("正在校验固件…")
        } else if !checkPassed {
            reasons.append("固件校验未通过")
        }
        if kind == .nfp && selectedFeatures.isEmpty {
            reasons.append("至少选择 1 个功能组")
        }
        if kind.usesCustomIdentity {
            let id = identityCheck
            if !id.version_ok {
                reasons.append("版本号需为 NN.NN")
            }
            if !id.tag_ok {
                reasons.append("tag 需为小写字母+数字")
            }
        }
        let out = outputDir.trimmingCharacters(in: .whitespacesAndNewlines)
        if out.isEmpty {
            reasons.append("请选择输出目录")
        } else {
            var isDir: ObjCBool = false
            if FileManager.default.fileExists(atPath: out, isDirectory: &isDir), !isDir.boolValue {
                reasons.append("输出路径不是文件夹")
            }
        }
        return reasons
    }

    var canBuild: Bool {
        !isBusy && !isChecking && blockingReasons.isEmpty
    }

    var appVersion: String {
        if let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String, !v.isEmpty {
            return v
        }
        return RustBridge.coreVersion()
    }

    init() {
        let downloads = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        if let downloads {
            self.outputDir = downloads.path
        }
        refreshToolkit()
        checkForAppUpdate(silent: true)
    }

    func checkForAppUpdate(silent: Bool = false) {
        guard !isCheckingUpdate else { return }
        isCheckingUpdate = true
        if !silent { updateStatusHint = "检查中…" }
        let current = appVersion
        let weakSelf = self
        Task { [weak weakSelf] in
            do {
                let info = try await UpdateService.checkLatest(currentVersion: current)
                await MainActor.run {
                    guard let self = weakSelf else { return }
                    self.isCheckingUpdate = false
                    if let info {
                        self.availableUpdateVersion = info.versionTag
                        self.availableUpdateURL = info.downloadURL
                        self.updateStatusHint = "发现新版本 \(info.versionTag)"
                    } else {
                        self.availableUpdateVersion = nil
                        self.availableUpdateURL = nil
                        if !silent { self.updateStatusHint = "已是最新版" }
                    }
                }
            } catch {
                await MainActor.run {
                    guard let self = weakSelf else { return }
                    self.isCheckingUpdate = false
                    if !silent { self.updateStatusHint = "检查失败" }
                }
            }
        }
    }

    func openAvailableUpdate() {
        if let url = availableUpdateURL {
            NSWorkspace.shared.open(url)
        }
    }

    func switchKind(_ newKind: ToolkitKind) {
        guard !isBusy, newKind != kind else { return }
        withAnimation(.easeInOut(duration: 0.22)) {
            kind = newKind
            customToolkitDir = ""
            checkPassed = false
            checkError = nil
            outcome = nil
        }
        refreshToolkit()
        if !firmwarePath.isEmpty, toolkit?.ready == true {
            runCheck()
        }
    }

    func refreshToolkit() {
        let explicit = customToolkitDir.isEmpty ? nil : customToolkitDir
        let info = RustBridge.detectToolkit(kind: kind.rawValue, rootDir: explicit, resourcesDir: resourcesDir)
        toolkit = info
        if kind == .nfp, let feats = info.features, !feats.isEmpty {
            availableFeatures = feats
            selectedFeatures = Set(feats)
        }
        if kind == .fenestra, let p = info.patch_file {
            customFxPatchPath = p
        }
    }

    func toggleFeature(_ key: String) {
        guard !isBusy else { return }
        if selectedFeatures.contains(key) {
            selectedFeatures.remove(key)
        } else {
            selectedFeatures.insert(key)
        }
    }

    func selectAllFeatures(_ on: Bool) {
        guard !isBusy else { return }
        selectedFeatures = on ? Set(availableFeatures) : []
    }

    func setFirmware(url: URL) {
        let path = url.path
        guard FileManager.default.fileExists(atPath: path) else { return }
        firmwarePath = path
        if let attrs = try? FileManager.default.attributesOfItem(atPath: path),
           let size = attrs[.size] as? Int64 {
            firmwareSizeBytes = size
        } else {
            firmwareSizeBytes = 0
        }
        checkPassed = false
        checkError = nil
        outcome = nil
        runCheck()
    }

    func pickFirmware() {
        let panel = NSOpenPanel()
        panel.title = "选择 Nikon Z8 原厂固件"
        panel.allowedContentTypes = [.init(filenameExtension: "bin") ?? .data]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        if panel.runModal() == .OK, let url = panel.url {
            setFirmware(url: url)
        }
    }

    func pickOutputDir() {
        let panel = NSOpenPanel()
        panel.title = "选择固件输出目录"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.canCreateDirectories = true
        if !outputDir.isEmpty {
            panel.directoryURL = URL(fileURLWithPath: outputDir)
        }
        if panel.runModal() == .OK, let url = panel.url {
            outputDir = url.path
        }
    }

    func pickToolkitDir() {
        let panel = NSOpenPanel()
        panel.title = kind == .fenestra ? "选择 Fenestra 工具包目录" : "选择 NikonFirmwarePatch 工具包目录"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            customToolkitDir = url.path
            refreshToolkit()
            if !firmwarePath.isEmpty, toolkit?.ready == true {
                runCheck()
            }
        }
    }

    func appendLog(level: LogLevel, message: String) {
        let stamp = Self.timeFormatter.string(from: Date())
        logs.append(LogEntry(timestamp: stamp, level: level, message: message))
    }

    func clearLogs() {
        logs.removeAll()
    }

    func copyAllLogs() {
        let text = logs.map { "[\($0.level.label)] \($0.timestamp) \($0.message)" }.joined(separator: "\n")
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
    }

    func runCheck() {
        guard !firmwarePath.isEmpty, let root = toolkit?.root, !root.isEmpty else { return }
        isChecking = true
        checkPassed = false
        checkError = nil
        let currentKind = kind.rawValue
        let fw = firmwarePath

        let weakSelf = self
        Task.detached(priority: .userInitiated) { [weak weakSelf] in
            let res = RustBridge.checkFirmware(
                kind: currentKind,
                toolkitRoot: root,
                firmwarePath: fw
            ) { lvl, msg in
                Task { @MainActor in
                    weakSelf?.appendLog(level: LogLevel(rawValue: lvl) ?? .info, message: msg)
                }
            }
            await MainActor.run {
                guard let self = weakSelf else { return }
                self.isChecking = false
                if res.ok && res.compatible == true {
                    self.checkPassed = true
                    self.checkIdentity = res.identity ?? "03.11"
                    self.checkError = nil
                } else {
                    self.checkPassed = false
                    self.checkError = CheckErrorDetail(
                        expected: res.expected_sha256 ?? (self.toolkit?.expected_input_sha ?? ""),
                        actual: res.actual_sha256 ?? "",
                        message: res.error?.isEmpty == false ? res.error! : "固件校验未通过，请重新下载官方 Z8 C 3.11 更新包"
                    )
                }
            }
        }
    }

    func startBuild() {
        guard canBuild, let root = toolkit?.root else { return }
        isBusy = true
        outcome = nil
        let currentKind = kind.rawValue
        let fw = firmwarePath
        let orderedFeatures: [String] = {
            switch kind {
            case .fenestraV71: return ["live-filmsim"]
            case .fenestra: return []
            case .nfp: return availableFeatures.filter { selectedFeatures.contains($0) }
            }
        }()
        let ver = version.trimmingCharacters(in: .whitespacesAndNewlines)
        let tg = tag.trimmingCharacters(in: .whitespacesAndNewlines)
        let outBase = outputDir.trimmingCharacters(in: .whitespacesAndNewlines)
        let fxPatch = kind == .fenestra ? customFxPatchPath : nil

        let weakSelf = self
        Task.detached(priority: .userInitiated) { [weak weakSelf] in
            let res = RustBridge.buildFirmware(
                kind: currentKind,
                toolkitRoot: root,
                firmwarePath: fw,
                features: orderedFeatures,
                version: ver,
                tag: tg,
                outputBaseDir: outBase,
                patchFile: fxPatch
            ) { lvl, msg in
                Task { @MainActor in
                    weakSelf?.appendLog(level: LogLevel(rawValue: lvl) ?? .info, message: msg)
                }
            }

            await MainActor.run {
                guard let self = weakSelf else { return }
                self.isBusy = false
                if res.cancelled == true {
                    return
                }
                if res.ok {
                    let vStatus = res.verify_status ?? "FAILED"
                    let passed = (vStatus == "PASS" || vStatus == "BASELINE_MATCH")
                    self.outcome = BuildOutcome(
                        outputDir: res.output_dir ?? outBase,
                        outputBin: res.output_bin ?? "",
                        sha256: res.output_sha256 ?? "",
                        identity: res.output_identity ?? "",
                        features: currentKind == "fenestra" ? ["cold-retry3 基线"] : orderedFeatures,
                        verifyStatus: vStatus,
                        passed: passed
                    )
                } else {
                    self.alertMessage = res.error?.isEmpty == false ? res.error! : "构建失败，请查看下方构建日志。"
                }
            }
        }
    }

    func runVerifyAgain() {
        guard !isBusy, let out = outcome, let root = toolkit?.root else { return }
        isBusy = true
        isVerifying = true
        let currentKind = kind.rawValue
        let fw = firmwarePath
        let ver = version.trimmingCharacters(in: .whitespacesAndNewlines)
        let tg = tag.trimmingCharacters(in: .whitespacesAndNewlines)

        let weakSelf = self
        Task.detached(priority: .userInitiated) { [weak weakSelf] in
            let res = RustBridge.verifyFirmware(
                kind: currentKind,
                toolkitRoot: root,
                firmwarePath: fw,
                outputBin: out.outputBin,
                features: out.features,
                version: ver,
                tag: tg
            ) { lvl, msg in
                Task { @MainActor in
                    weakSelf?.appendLog(level: LogLevel(rawValue: lvl) ?? .info, message: msg)
                }
            }

            await MainActor.run {
                guard let self = weakSelf else { return }
                self.isBusy = false
                self.isVerifying = false
                self.outcome = BuildOutcome(
                    outputDir: out.outputDir,
                    outputBin: out.outputBin,
                    sha256: res.output_sha256?.isEmpty == false ? res.output_sha256! : out.sha256,
                    identity: res.output_identity?.isEmpty == false ? res.output_identity! : out.identity,
                    features: out.features,
                    verifyStatus: res.status ?? "FAILED",
                    passed: res.passed == true
                )
            }
        }
    }

    func cancelTask() {
        RustBridge.cancelCurrentTask()
    }

    func revealOutputInFinder() {
        guard let out = outcome else { return }
        let target = FileManager.default.fileExists(atPath: out.outputBin)
            ? URL(fileURLWithPath: out.outputBin)
            : URL(fileURLWithPath: out.outputDir)
        NSWorkspace.shared.activateFileViewerSelecting([target])
    }

    func copyOutputSha() {
        guard let sha = outcome?.sha256, !sha.isEmpty else { return }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(sha, forType: .string)
        copiedShaToast = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
            self?.copiedShaToast = false
        }
    }
}

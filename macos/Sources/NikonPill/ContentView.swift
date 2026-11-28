import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var state: AppState

    private let nikonGold = Color(red: 0.96, green: 0.75, blue: 0.09)
    private let okGreen = Color(red: 0.10, green: 0.68, blue: 0.34)
    private let errRed = Color(red: 0.88, green: 0.20, blue: 0.20)
    private let warnAmber = Color(red: 0.85, green: 0.50, blue: 0.06)
    private let consoleBg = Color(red: 0.08, green: 0.09, blue: 0.11)

    var body: some View {
        HStack(spacing: 0) {
            leftSidebar
                .frame(width: 260)
                .background(Color(nsColor: .underPageBackgroundColor))

            Divider()

            rightWorkspace
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: .windowBackgroundColor))
        }
        .onDrop(of: [.fileURL], isTargeted: $state.isDropTargeted) { providers in
            handleDrop(providers: providers)
        }
        .alert("构建提示", isPresented: Binding(
            get: { state.alertMessage != nil },
            set: { if !$0 { state.alertMessage = nil } }
        )) {
            Button("好", role: .cancel) { state.alertMessage = nil }
        } message: {
            Text(state.alertMessage ?? "")
        }
    }

    // MARK: - Left Sidebar

    private var leftSidebar: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Brand
            HStack(spacing: 11) {
                PillLogoView(size: 36)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Nikon Pill")
                        .font(.system(size: 17, weight: .bold, design: .rounded))
                    Text("Z8 · C 3.11")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.top, 2)

            // Scheme Deck
            VStack(alignment: .leading, spacing: 7) {
                sidebarLabel("构建方案")
                ForEach(ToolkitKind.allCases) { item in
                    schemeTile(item)
                }
            }

            // Firmware Slot
            VStack(alignment: .leading, spacing: 7) {
                HStack {
                    sidebarLabel("原厂固件")
                    Spacer()
                    if !state.firmwarePath.isEmpty {
                        Button {
                            state.runCheck()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .buttonStyle(.borderless)
                        .help("重新校验")
                        .disabled(state.isBusy || state.isChecking)
                    }
                }
                firmwareSlot
            }

            Spacer(minLength: 8)

            // Toolkit picker (only when not bundled) + Compact Version & Update Footer
            VStack(alignment: .leading, spacing: 8) {
                if let tk = state.toolkit, tk.ready != true {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 11))
                            .foregroundStyle(warnAmber)
                            .padding(.top, 1)
                        Text(tk.error ?? (tk.notes?.first ?? "工具包未就绪"))
                            .font(.system(size: 11))
                            .foregroundStyle(warnAmber)
                            .lineLimit(2)
                    }
                }

                if !state.isBundled {
                    Button {
                        state.pickToolkitDir()
                    } label: {
                        Label("选择工具包…", systemImage: "folder")
                            .font(.system(size: 11.5, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(state.isBusy)
                }

                Divider()

                // App Version + Update Check
                if let newer = state.availableUpdateVersion {
                    Button {
                        state.openAvailableUpdate()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "arrow.down.circle.fill")
                                .foregroundStyle(nikonGold)
                            Text("更新可用 \(newer)")
                                .font(.system(size: 11.5, weight: .semibold))
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.system(size: 10))
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(nikonGold.opacity(0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else {
                    HStack(spacing: 6) {
                        Text("v\(state.appVersion)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.secondary)
                        if !state.updateStatusHint.isEmpty {
                            Text("· \(state.updateStatusHint)")
                                .font(.system(size: 11))
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            state.checkForAppUpdate(silent: false)
                        } label: {
                            if state.isCheckingUpdate {
                                ProgressView().controlSize(.mini)
                            } else {
                                Text("检查更新")
                                    .font(.system(size: 11, weight: .medium))
                            }
                        }
                        .buttonStyle(.borderless)
                        .disabled(state.isCheckingUpdate)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 16)
    }

    private func sidebarLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
    }

    private func schemeTile(_ item: ToolkitKind) -> some View {
        let selected = (state.kind == item)
        return Button {
            state.switchKind(item)
        } label: {
            HStack(spacing: 9) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(selected ? nikonGold : Color.clear)
                    .frame(width: 3, height: 28)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(item.shortTitle)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.primary)
                        if item == .fenestraV71 {
                            Text("实验")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(warnAmber)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(warnAmber.opacity(0.15))
                                .clipShape(Capsule())
                        }
                        Spacer()
                    }
                    Text(item.shortMeta)
                        .font(.system(size: 10.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.vertical, 8)
            .padding(.leading, 6)
            .padding(.trailing, 9)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(selected ? Color(nsColor: .controlBackgroundColor) : Color.primary.opacity(0.02))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(selected ? Color.primary.opacity(0.16) : Color.primary.opacity(0.06), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(state.isBusy)
    }

    private var firmwareSlot: some View {
        Button {
            state.pickFirmware()
        } label: {
            HStack(spacing: 9) {
                ZStack {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(firmwareTint.opacity(0.13))
                        .frame(width: 32, height: 32)
                    if state.isChecking {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: firmwareIcon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(firmwareTint)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    if state.firmwarePath.isEmpty {
                        Text("选择或拖入固件")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary)
                        Text("Z_8_0311.bin")
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                    } else {
                        Text(URL(fileURLWithPath: state.firmwarePath).lastPathComponent)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(firmwareStatusShort)
                            .font(.system(size: 10.5))
                            .foregroundStyle(firmwareTint)
                    }
                }
                Spacer()
            }
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(state.isDropTargeted ? nikonGold.opacity(0.14) : Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(
                        state.isDropTargeted ? nikonGold : (state.checkError != nil ? errRed.opacity(0.6) : Color.primary.opacity(0.10)),
                        style: StrokeStyle(lineWidth: state.isDropTargeted ? 1.8 : 1, dash: state.firmwarePath.isEmpty ? [5, 3] : [])
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(state.isBusy)
    }

    private var firmwareIcon: String {
        if state.firmwarePath.isEmpty { return "arrow.down.doc" }
        if state.checkError != nil { return "xmark.shield.fill" }
        if state.checkPassed { return "checkmark.shield.fill" }
        return "doc.fill"
    }

    private var firmwareTint: Color {
        if state.firmwarePath.isEmpty { return .secondary }
        if state.checkError != nil { return errRed }
        if state.checkPassed { return okGreen }
        return .primary
    }

    private var firmwareStatusShort: String {
        if state.isChecking { return "校验中…" }
        if state.checkError != nil { return "校验失败" }
        if state.checkPassed { return "C \(state.checkIdentity) 校验通过" }
        return "待校验"
    }

    // MARK: - Right Workspace

    private var rightWorkspace: some View {
        VStack(spacing: 0) {
            // Minimal Header
            HStack {
                Text(state.kind.title)
                    .font(.system(size: 16, weight: .bold))
                Spacer()
                topStatusPill
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 14)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let err = state.checkError {
                        checkErrorBanner(err)
                    }

                    if state.kind == .nfp {
                        nfpFeatureMatrix
                        identityAndOutputCard
                    } else if state.kind == .fenestraV71 {
                        fenestraYcx81Card
                        identityAndOutputCard
                    } else {
                        fenestraPipaCard
                        simpleOutputCard
                    }

                    if let outcome = state.outcome {
                        resultBanner(outcome)
                    }

                    consoleDrawer
                }
                .padding(.horizontal, 24)
                .padding(.vertical, 18)
            }

            Divider()
            actionDock
        }
    }

    @ViewBuilder
    private var topStatusPill: some View {
        if state.isBusy {
            pillBadge(state.isVerifying ? "校验中" : "构建中", color: warnAmber)
        } else if state.isChecking {
            pillBadge("校验固件", color: warnAmber)
        } else if state.outcome?.passed == true {
            pillBadge("PASS", color: okGreen)
        } else if state.checkPassed {
            pillBadge("固件就绪", color: okGreen)
        } else {
            pillBadge("待选择固件", color: .secondary)
        }
    }

    private func pillBadge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(color.opacity(0.11))
            .clipShape(Capsule())
    }

    // MARK: - Error Banner

    private func checkErrorBanner(_ err: CheckErrorDetail) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Label("固件校验失败 · \(err.message)", systemImage: "exclamationmark.octagon.fill")
                    .font(.system(size: 12.5, weight: .bold))
                    .foregroundStyle(errRed)
                Spacer()
                Button("重新校验") { state.runCheck() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(state.isChecking)
            }
            if !err.expected.isEmpty && !err.actual.isEmpty {
                Text("期望 \(abbreviateHash(err.expected)) · 实际 \(abbreviateHash(err.actual))")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(errRed.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(errRed.opacity(0.28), lineWidth: 1))
    }

    // MARK: - NFP Feature Matrix

    private var nfpFeatureMatrix: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("补丁功能组")
                    .font(.system(size: 13.5, weight: .bold))
                Text("\(state.selectedFeatures.count)/\(state.availableFeatures.count)")
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                Spacer()
                Button("全选") { state.selectAllFeatures(true) }
                    .buttonStyle(.borderless)
                    .font(.system(size: 12))
                    .disabled(state.isBusy)
                Text("·").foregroundStyle(.tertiary)
                Button("清空") { state.selectAllFeatures(false) }
                    .buttonStyle(.borderless)
                    .font(.system(size: 12))
                    .disabled(state.isBusy)
            }

            let cols = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
            LazyVGrid(columns: cols, spacing: 10) {
                ForEach(state.availableFeatures, id: \.self) { key in
                    featureCard(key)
                }
            }
        }
    }

    private func featureCard(_ key: String) -> some View {
        let meta = FeatureMeta.forKey(key)
        let selected = state.selectedFeatures.contains(key)
        return Button {
            withAnimation(.easeInOut(duration: 0.14)) {
                state.toggleFeature(key)
            }
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: meta.icon)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(selected ? .primary : .secondary)
                        .frame(width: 26, height: 26)
                        .background(selected ? nikonGold.opacity(0.22) : Color.primary.opacity(0.06))
                        .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    Text(meta.title)
                        .font(.system(size: 13.5, weight: .bold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 16))
                        .foregroundStyle(selected ? nikonGold : Color.secondary.opacity(0.35))
                }
                Text(meta.subtitle)
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .lineLimit(2)
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(selected ? Color(nsColor: .controlBackgroundColor) : Color.primary.opacity(0.02))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(selected ? nikonGold.opacity(0.85) : Color.primary.opacity(0.08), lineWidth: selected ? 1.4 : 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(state.isBusy)
    }

    // MARK: - Fenestra Compact Cards

    private var fenestraYcx81Card: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(warnAmber)
                    .padding(.top, 1)
                Text("非标准发布分支，上游可靠性较弱且尚未完成实机验证（physical_camera_verified = false）。请勿用于重要拍摄；实况保存中切模式/断电有死机风险；刷回原厂前须改回 FX。")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(warnAmber.opacity(0.10)))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(warnAmber.opacity(0.35), lineWidth: 1))

            Text("内置 3D LUT / XM6 硬件 DSP / 实况照片 / C64 与重定位 NFP v0.5.1；构建后自动导出 FENESTRA/（6 文件），颗粒需自备 ZF_GRAIN.BIN。")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
    }

    private var fenestraPipaCard: some View {
        HStack(spacing: 10) {
            Text("一键应用 r10 官方基线；刷机时将产物改名为 Z_8_0311.bin 拷至卡根目录，并搭配 FENESTRA/ 插件目录。")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
            Spacer()
            Text("0a9cdd07…")
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .foregroundStyle(okGreen)
                .padding(.horizontal, 7)
                .padding(.vertical, 3)
                .background(okGreen.opacity(0.12))
                .clipShape(Capsule())
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
    }

    // MARK: - Identity & Output

    private var identityAndOutputCard: some View {
        let id = state.identityCheck
        return HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("公开版本")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    TextField("04.08", text: $state.version)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .frame(width: 82)
                        .disabled(state.isBusy)
                    if id.version_ok {
                        Text("C \(state.version.trimmingCharacters(in: .whitespaces))")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(okGreen)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(okGreen.opacity(0.11))
                            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                    } else if !state.version.isEmpty {
                        Text("NN.NN")
                            .font(.system(size: 11))
                            .foregroundStyle(errRed)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("Tag")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                TextField("p0", text: $state.tag)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                    .frame(width: 60)
                    .disabled(state.isBusy)
            }

            VStack(alignment: .leading, spacing: 5) {
                Text("输出目录")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                HStack(spacing: 6) {
                    TextField("选择保存目录", text: $state.outputDir)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12.5))
                        .disabled(state.isBusy)
                    Button("更改…") { state.pickOutputDir() }
                        .buttonStyle(.bordered)
                        .disabled(state.isBusy)
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
    }

    private var simpleOutputCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("输出目录")
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
            HStack(spacing: 8) {
                TextField("选择保存目录", text: $state.outputDir)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12.5))
                    .disabled(state.isBusy)
                Button("更改…") { state.pickOutputDir() }
                    .buttonStyle(.bordered)
                    .disabled(state.isBusy)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color(nsColor: .controlBackgroundColor)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.primary.opacity(0.08), lineWidth: 1))
    }

    // MARK: - Result Banner

    private func resultBanner(_ out: BuildOutcome) -> some View {
        let tint = out.passed ? okGreen : warnAmber
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: out.passed ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(tint)
                Text(out.passed ? "构建完成 · 校验 PASS" : "构建完成 · \(out.verifyStatus)")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(tint)
                Spacer()
                if state.copiedShaToast {
                    Text("已复制")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(okGreen)
                }
            }

            Text(out.outputBin)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)
                .lineLimit(1)
                .truncationMode(.middle)

            HStack(spacing: 8) {
                Button("在 Finder 中显示") { state.revealOutputInFinder() }
                    .buttonStyle(.borderedProminent)
                    .tint(tint)
                    .controlSize(.small)
                Button("复制 SHA-256") { state.copyOutputSha() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                Button("重新校验") { state.runVerifyAgain() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(state.isBusy)
            }
        }
        .padding(13)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(tint.opacity(0.08)))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(tint.opacity(0.30), lineWidth: 1))
    }

    // MARK: - Collapsible Console

    private var consoleDrawer: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        state.isLogExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: state.isLogExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                        Text("日志")
                            .font(.system(size: 12.5, weight: .semibold))
                        if !state.logs.isEmpty {
                            Text("(\(state.logs.count))")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                if state.isLogExpanded && !state.logs.isEmpty {
                    Button("复制") { state.copyAllLogs() }
                        .buttonStyle(.borderless)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                    Button("清空") { state.clearLogs() }
                        .buttonStyle(.borderless)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }

            if state.isLogExpanded {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 3) {
                            ForEach(state.logs) { entry in
                                HStack(alignment: .firstTextBaseline, spacing: 7) {
                                    Text(entry.level.label)
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(consoleLevelColor(entry.level))
                                        .frame(width: 32, alignment: .leading)
                                    Text(entry.timestamp)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.35))
                                    Text(entry.message)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.88))
                                        .textSelection(.enabled)
                                }
                                .id(entry.id)
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 130)
                    .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(consoleBg))
                    .onChange(of: state.logs.count) { _ in
                        if let last = state.logs.last {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }
        }
    }

    private func consoleLevelColor(_ level: LogLevel) -> Color {
        switch level {
        case .info: return Color.white.opacity(0.55)
        case .ok: return Color(red: 0.25, green: 0.85, blue: 0.48)
        case .warn: return nikonGold
        case .error: return Color(red: 1.0, green: 0.38, blue: 0.38)
        }
    }

    // MARK: - Action Dock

    private var actionDock: some View {
        HStack(spacing: 10) {
            if state.isBusy {
                ProgressView().controlSize(.small)
                Text(state.isVerifying ? "正在独立校验…" : "正在构建固件…")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            } else if let firstReason = state.blockingReasons.first {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(warnAmber)
                Text(firstReason)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12.5))
                    .foregroundStyle(okGreen)
                Text("就绪")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if state.isBusy {
                Button("取消") { state.cancelTask() }
                    .buttonStyle(.bordered)
            } else {
                Button {
                    state.isLogExpanded = true
                    state.startBuild()
                } label: {
                    Text(state.kind == .fenestra ? "应用补丁" : "构建固件")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(state.canBuild ? Color.black : Color.secondary)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(state.canBuild ? nikonGold : Color.primary.opacity(0.08))
                        )
                }
                .buttonStyle(.plain)
                .disabled(!state.canBuild)
            }
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(.ultraThinMaterial)
    }

    // MARK: - Helpers

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        for provider in providers {
            if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
                provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                    guard let data = item as? Data,
                          let url = URL(dataRepresentation: data, relativeTo: nil) else { return }
                    if url.pathExtension.lowercased() == "bin" {
                        Task { @MainActor in
                            state.setFirmware(url: url)
                        }
                    }
                }
                return true
            }
        }
        return false
    }

    private func abbreviateHash(_ h: String) -> String {
        guard h.count > 18 else { return h }
        return "\(h.prefix(8))…\(h.suffix(5))"
    }
}

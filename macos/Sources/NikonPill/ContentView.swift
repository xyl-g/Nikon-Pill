import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var state: AppState

    private let nikonGold = Color(red: 0.96, green: 0.75, blue: 0.09)
    private let okGreen = Color(red: 0.10, green: 0.68, blue: 0.34)
    private let errRed = Color(red: 0.88, green: 0.20, blue: 0.20)
    private let warnAmber = Color(red: 0.85, green: 0.50, blue: 0.06)
    private let lcdBg = Color(red: 0.09, green: 0.10, blue: 0.12)
    private let consoleBg = Color(red: 0.08, green: 0.09, blue: 0.11)

    var body: some View {
        HStack(spacing: 0) {
            leftSidebar
                .frame(width: 286)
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

    // MARK: - Left Sidebar (Studio Control Rail)

    private var leftSidebar: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Brand Header
            HStack(spacing: 12) {
                PillLogoView(size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Nikon Pill")
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                    HStack(spacing: 6) {
                        Text("Z8 · C 3.11")
                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                            .foregroundStyle(.primary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(nikonGold.opacity(0.24))
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        Text("Rust Core")
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
            }
            .padding(.top, 4)

            // Scheme Deck
            VStack(alignment: .leading, spacing: 8) {
                sidebarLabel("构建方案")
                ForEach(ToolkitKind.allCases) { item in
                    schemeTile(item)
                }
            }

            // Firmware Cartridge Slot
            VStack(alignment: .leading, spacing: 8) {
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
                        .help("重新校验固件")
                        .disabled(state.isBusy || state.isChecking)
                    }
                }
                firmwareSlot
            }

            // Nikon Z8 Top-LCD Live Readout
            cameraLcdWidget

            Spacer(minLength: 8)

            // Toolkit Status Footer
            VStack(alignment: .leading, spacing: 6) {
                if let tk = state.toolkit {
                    HStack(alignment: .top, spacing: 6) {
                        Circle()
                            .fill(tk.ready == true ? okGreen : warnAmber)
                            .frame(width: 7, height: 7)
                            .padding(.top, 4)
                        let note = tk.ok ? ((tk.notes ?? []).first ?? "引擎就绪") : (tk.error ?? "工具包未就绪")
                        Text(note)
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }

                if !state.isBundled {
                    Button {
                        state.pickToolkitDir()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "folder")
                            Text("切换本地工具包…")
                        }
                        .font(.system(size: 11.5, weight: .medium))
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(state.isBusy)
                }
            }
            .padding(.top, 6)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 18)
    }

    private func sidebarLabel(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.secondary)
            .textCase(.uppercase)
            .tracking(0.6)
    }

    private func schemeTile(_ item: ToolkitKind) -> some View {
        let selected = (state.kind == item)
        return Button {
            state.switchKind(item)
        } label: {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(selected ? nikonGold : Color.clear)
                    .frame(width: 3.5, height: 32)

                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 5) {
                        Text(item.shortTitle)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(.primary)
                        if item == .fenestraV71 {
                            Text("实验")
                                .font(.system(size: 9.5, weight: .bold))
                                .foregroundStyle(warnAmber)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(warnAmber.opacity(0.15))
                                .clipShape(Capsule())
                        }
                        Spacer()
                        if selected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(nikonGold)
                        }
                    }
                    Text(item.shortMeta)
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.vertical, 9)
            .padding(.leading, 6)
            .padding(.trailing, 10)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(selected ? Color(nsColor: .controlBackgroundColor) : Color.primary.opacity(0.025))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(selected ? Color.primary.opacity(0.18) : Color.primary.opacity(0.06), lineWidth: 1)
            )
            .shadow(color: selected ? .black.opacity(0.06) : .clear, radius: 4, y: 2)
        }
        .buttonStyle(.plain)
        .disabled(state.isBusy)
    }

    private var firmwareSlot: some View {
        Button {
            state.pickFirmware()
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(firmwareTint.opacity(0.14))
                            .frame(width: 34, height: 34)
                        if state.isChecking {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: firmwareIcon)
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(firmwareTint)
                        }
                    }

                    VStack(alignment: .leading, spacing: 2) {
                        if state.firmwarePath.isEmpty {
                            Text("点击或拖入固件")
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.primary)
                            Text("原厂 Z_8_0311.bin")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        } else {
                            Text(URL(fileURLWithPath: state.firmwarePath).lastPathComponent)
                                .font(.system(size: 12.5, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            let mb = Double(state.firmwareSizeBytes) / 1_048_576.0
                            Text("\(String(format: "%.1f MB", mb)) · \(firmwareStatusShort)")
                                .font(.system(size: 11))
                                .foregroundStyle(firmwareTint)
                        }
                    }
                    Spacer()
                }
            }
            .padding(11)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(state.isDropTargeted ? nikonGold.opacity(0.14) : Color(nsColor: .controlBackgroundColor))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(
                        state.isDropTargeted ? nikonGold : (state.checkError != nil ? errRed.opacity(0.6) : Color.primary.opacity(0.10)),
                        style: StrokeStyle(lineWidth: state.isDropTargeted ? 1.8 : 1, dash: state.firmwarePath.isEmpty ? [5, 3] : [])
                    )
            )
        }
        .buttonStyle(.plain)
        .disabled(state.isBusy)
    }

    private var cameraLcdWidget: some View {
        let id = state.identityCheck
        let verDisplay = state.kind == .fenestra
            ? "C 03.11"
            : (id.version_ok ? "C \(state.version.trimmingCharacters(in: .whitespaces))" : "C --.--")
        let fileDisplay = state.kind == .fenestra
            ? "Z_8_0311-cold-retry3.bin"
            : (id.output_filename?.isEmpty == false ? id.output_filename! : "Z_8_NNNN.bin")

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Z8 TOP LCD")
                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.45))
                    .tracking(1.0)
                Spacer()
                Circle()
                    .fill(state.canBuild ? okGreen : (state.isBusy ? nikonGold : .white.opacity(0.25)))
                    .frame(width: 6, height: 6)
            }

            HStack(alignment: .firstTextBaseline) {
                Text(verDisplay)
                    .font(.system(size: 24, weight: .bold, design: .monospaced))
                    .foregroundStyle(state.kind == .fenestra || id.version_ok ? nikonGold : .white.opacity(0.35))
                Spacer()
                if state.kind == .nfp {
                    Text("\(state.selectedFeatures.count)/\(state.availableFeatures.count) GRP")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.75))
                } else if state.kind == .fenestraV71 {
                    Text("V71.7-r7")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.75))
                } else {
                    Text("WLM BASE")
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.75))
                }
            }

            Divider().overlay(.white.opacity(0.10))

            HStack {
                Text(fileDisplay)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.62))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                if state.kind.usesCustomIdentity {
                    Text(state.tag.isEmpty ? "--" : state.tag)
                        .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
        }
        .padding(13)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(lcdBg)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(.white.opacity(0.10), lineWidth: 1)
        )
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
        if state.checkPassed { return "C \(state.checkIdentity) 通过" }
        return "待校验"
    }

    // MARK: - Right Workspace Stage

    private var rightWorkspace: some View {
        VStack(spacing: 0) {
            // Top Context Bar
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(stageTitle)
                        .font(.system(size: 17, weight: .bold))
                    Text(stageSubtitle)
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                topStatusPill
            }
            .padding(.horizontal, 26)
            .padding(.vertical, 16)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if let err = state.checkError {
                        checkErrorBanner(err)
                    }

                    if state.kind == .nfp {
                        nfpFeatureMatrix
                        nfpIdentityAndOutputCard
                    } else if state.kind == .fenestraV71 {
                        fenestraV71ShowcaseCard
                        nfpIdentityAndOutputCard
                    } else {
                        fenestraShowcaseCard
                        fenestraOutputCard
                    }

                    if let outcome = state.outcome {
                        resultBanner(outcome)
                    }

                    consoleDrawer
                }
                .padding(.horizontal, 26)
                .padding(.vertical, 20)
            }

            Divider()
            actionDock
        }
    }

    @ViewBuilder
    private var topStatusPill: some View {
        if state.isBusy {
            pillBadge(state.isVerifying ? "独立校验中" : "构建中", color: warnAmber, icon: "gearshape.2.fill")
        } else if state.isChecking {
            pillBadge("校验固件中", color: warnAmber, icon: "magnifyingglass")
        } else if state.outcome?.passed == true {
            pillBadge("校验 PASS", color: okGreen, icon: "checkmark.seal.fill")
        } else if state.checkPassed {
            pillBadge("固件已就绪", color: okGreen, icon: "checkmark.circle.fill")
        } else {
            pillBadge("等待原厂固件", color: .secondary, icon: "tray.and.arrow.down")
        }
    }

    private func pillBadge(_ text: String, color: Color, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
            Text(text)
                .font(.system(size: 11.5, weight: .semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(color.opacity(0.11))
        .clipShape(Capsule())
    }

    // MARK: - Error Banner

    private func checkErrorBanner(_ err: CheckErrorDetail) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.octagon.fill")
                    .foregroundStyle(errRed)
                Text("固件校验失败 · \(err.message)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(errRed)
                Spacer()
                Button("重新校验") { state.runCheck() }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .disabled(state.isChecking)
            }
            if !err.expected.isEmpty {
                hashRow(label: "期望", value: err.expected, note: "Nikon 官方 Z8 C 3.11")
            }
            if !err.actual.isEmpty {
                hashRow(label: "实际", value: err.actual, note: "")
            }
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(errRed.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(errRed.opacity(0.28), lineWidth: 1)
        )
    }

    private func hashRow(label: String, value: String, note: String) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 28, alignment: .leading)
            Text(abbreviateHash(value))
                .font(.system(size: 11.5, design: .monospaced))
                .textSelection(.enabled)
            if !note.isEmpty {
                Text("(\(note))")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: - NFP Feature Matrix

    private var nfpFeatureMatrix: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("补丁功能组")
                    .font(.system(size: 14, weight: .bold))
                Text("已选 \(state.selectedFeatures.count) / \(state.availableFeatures.count)")
                    .font(.system(size: 11.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.06))
                    .clipShape(Capsule())
                Spacer()
                Button("全选") { state.selectAllFeatures(true) }
                    .buttonStyle(.borderless)
                    .font(.system(size: 12, weight: .medium))
                    .disabled(state.isBusy)
                Text("·").foregroundStyle(.tertiary)
                Button("清空") { state.selectAllFeatures(false) }
                    .buttonStyle(.borderless)
                    .font(.system(size: 12, weight: .medium))
                    .disabled(state.isBusy)
            }

            let cols = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]
            LazyVGrid(columns: cols, spacing: 12) {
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
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .fill(selected ? nikonGold.opacity(0.22) : Color.primary.opacity(0.06))
                            .frame(width: 32, height: 32)
                        Image(systemName: meta.icon)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(selected ? .primary : .secondary)
                    }
                    Text(meta.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 18))
                        .foregroundStyle(selected ? nikonGold : Color.secondary.opacity(0.35))
                }

                Text(meta.subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.leading)
                    .lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)

                if !meta.tags.isEmpty {
                    HStack(spacing: 5) {
                        ForEach(meta.tags, id: \.self) { tag in
                            Text(tag)
                                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                                .foregroundStyle(selected ? .primary : .secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2.5)
                                .background(selected ? nikonGold.opacity(0.14) : Color.primary.opacity(0.05))
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                        }
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(selected ? Color(nsColor: .controlBackgroundColor) : Color.primary.opacity(0.02))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .strokeBorder(selected ? nikonGold.opacity(0.85) : Color.primary.opacity(0.08), lineWidth: selected ? 1.5 : 1)
            )
            .shadow(color: selected ? .black.opacity(0.05) : .clear, radius: 6, y: 2)
        }
        .buttonStyle(.plain)
        .disabled(state.isBusy)
    }

    // MARK: - NFP Identity & Output

    private var nfpIdentityAndOutputCard: some View {
        let id = state.identityCheck
        return VStack(alignment: .leading, spacing: 14) {
            Text("版本身份与输出")
                .font(.system(size: 14, weight: .bold))

            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("公开版本（写入相机菜单）")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        TextField("04.08", text: $state.version)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .frame(width: 96)
                            .disabled(state.isBusy)
                        if id.version_ok {
                            Text("格式正确")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(okGreen)
                        } else if !state.version.isEmpty {
                            Text("需为 NN.NN")
                                .font(.system(size: 11, weight: .medium))
                                .foregroundStyle(errRed)
                        }
                    }
                }

                VStack(alignment: .leading, spacing: 5) {
                    Text("内部 tag")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    HStack(spacing: 8) {
                        TextField("p0", text: $state.tag)
                            .textFieldStyle(.roundedBorder)
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .frame(width: 72)
                            .disabled(state.isBusy)
                        Text(id.tag_ok || state.tag.isEmpty ? "如 p0" : "小写字母+数字")
                            .font(.system(size: 11))
                            .foregroundStyle(id.tag_ok || state.tag.isEmpty ? .secondary : errRed)
                    }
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

            HStack(spacing: 6) {
                Image(systemName: "arrow.turn.down.right")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.tertiary)
                Text(state.outputPreview)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: - Fenestra-YCX81 (V71.7-r7) & Fenestra-PIPA12344 Showcase

    private var stageTitle: String {
        switch state.kind {
        case .nfp: return "NikonFirmwarePatch 组合工作台"
        case .fenestraV71: return "Fenestra-YCX81 · V71.7-r7 全家桶工作台"
        case .fenestra: return "Fenestra-PIPA12344 · cold-retry3 基线工作台"
        }
    }

    private var stageSubtitle: String {
        switch state.kind {
        case .nfp: return "自由勾选功能组并指定相机菜单版本号，离线构建与独立字节级校验一体完成"
        case .fenestraV71: return "集成实时 3D LUT、CEVA-XM6 硬件 DSP、实况照片、C64 与重定位 NFP v0.5.1，自动导出 FENESTRA/ 6 文件"
        case .fenestra: return "一键应用 PIPA12344 r10 官方 cold-retry3.fxpatch，产物自动比对官方基线 SHA-256"
        }
    }

    private var fenestraV71ShowcaseCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Fenestra-YCX81 · V71.7-r7 (live-filmsim 集成方案)")
                        .font(.system(size: 14.5, weight: .bold))
                    Text("支持自定义相机菜单版本号，构建后自动运行独立 verify.py 并导出 FENESTRA/（STARTUP-Z8.0 + 5 个 .wlm）")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("含 NFP v0.5.1")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(nikonGold.opacity(0.20))
                    .foregroundStyle(.primary)
                    .clipShape(Capsule())
            }

            // Prominent Risk & Reliability Warning Banner
            HStack(alignment: .top, spacing: 9) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(warnAmber)
                    .padding(.top, 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text("风险与可靠性提醒 · 非标准发布分支")
                        .font(.system(size: 12.5, weight: .bold))
                        .foregroundStyle(warnAmber)
                    Text("YCX81 仓库发布包非标准发布流程、上游可靠性较弱，且 V71.7-r7 尚未完成实机完整验证（physical_camera_verified = false）。实况后卷保存期间切模式/回放/断电存在黑屏或死机风险；刷回原厂前须先将图像区域改回 FX。请勿用于重要商业或不可替代的拍摄任务。")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(11)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(warnAmber.opacity(0.10))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(warnAmber.opacity(0.35), lineWidth: 1)
            )

            HStack(spacing: 10) {
                fenestraStep(num: "1", title: "实时 3D LUT + XM6 DSP", detail: "照片菜单第 47 行选 .cube，528 KiB L2 加速 + 硬件颗粒/HDF")
                fenestraStep(num: "2", title: "实况照片 + C64 + 竖屏", detail: "30fps 实况照片、双卡 C64 滤镜槽与 5 套三语 .wlm 插件")
                fenestraStep(num: "3", title: "自动导出 FENESTRA/", detail: "刷入 .bin 后将输出的 FENESTRA/ 拷至卡根目录（可选附 ZF_GRAIN.BIN）")
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(warnAmber.opacity(0.45), lineWidth: 1.2)
        )
    }

    private var fenestraShowcaseCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Fenestra-PIPA12344 · cold-retry3 (r10 官方基线)")
                        .font(.system(size: 14.5, weight: .bold))
                    Text("无需选择功能组与版本号，直接应用官方钉值 .fxpatch 并核对产物哈希")
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("0a9cdd07…")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(okGreen.opacity(0.12))
                    .foregroundStyle(okGreen)
                    .clipShape(Capsule())
            }

            HStack(spacing: 10) {
                fenestraStep(num: "1", title: "生成基线固件", detail: "秒级输出 Z_8_0311-cold-retry3.bin")
                fenestraStep(num: "2", title: "改名刷入相机", detail: "改名 Z_8_0311.bin 拷至存储卡根目录")
                fenestraStep(num: "3", title: "加载 .wlm 插件", detail: "放入 FENESTRA/ 目录，冷启进入 Z8Mouldes")
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    private func fenestraStep(num: String, title: String, detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 5) {
                Text(num)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(.primary)
                    .frame(width: 18, height: 18)
                    .background(nikonGold.opacity(0.24))
                    .clipShape(Circle())
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
            }
            Text(detail)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(11)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(0.03))
        )
    }

    private var fenestraOutputCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("保存位置")
                .font(.system(size: 13.5, weight: .bold))
            HStack(spacing: 8) {
                TextField("选择保存目录", text: $state.outputDir)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12.5))
                    .disabled(state.isBusy)
                Button("更改…") { state.pickOutputDir() }
                    .buttonStyle(.bordered)
                    .disabled(state.isBusy)
            }
            Text(state.outputPreview)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }

    // MARK: - Result Banner

    private func resultBanner(_ out: BuildOutcome) -> some View {
        let tint = out.passed ? okGreen : warnAmber
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: out.passed ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(tint)
                Text(out.passed ? "构建完成 · 独立校验 PASS" : "构建完成 · 校验状态：\(out.verifyStatus)")
                    .font(.system(size: 14.5, weight: .bold))
                    .foregroundStyle(tint)
                Spacer()
                if state.copiedShaToast {
                    Text("已复制 SHA-256")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(okGreen)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                resultRow("输出", out.outputBin)
                resultRow("SHA-256", out.sha256)
                resultRow("身份", "\(out.identity.isEmpty ? "—" : out.identity) · \(out.features.joined(separator: ", "))")
            }

            HStack(spacing: 8) {
                Button {
                    state.revealOutputInFinder()
                } label: {
                    Label("在 Finder 中显示", systemImage: "folder")
                }
                .buttonStyle(.borderedProminent)
                .tint(tint)

                Button {
                    state.copyOutputSha()
                } label: {
                    Label("复制 SHA-256", systemImage: "doc.on.doc")
                }
                .buttonStyle(.bordered)

                Button {
                    state.runVerifyAgain()
                } label: {
                    Label("重新校验", systemImage: "checkmark.shield")
                }
                .buttonStyle(.bordered)
                .disabled(state.isBusy)
            }
        }
        .padding(15)
        .background(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .fill(tint.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 13, style: .continuous)
                .strokeBorder(tint.opacity(0.32), lineWidth: 1.2)
        )
    }

    private func resultRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 52, alignment: .leading)
            Text(value)
                .font(.system(size: 11.5, design: .monospaced))
                .textSelection(.enabled)
                .lineLimit(2)
        }
    }

    // MARK: - Dark Terminal Console Drawer

    private var consoleDrawer: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button {
                    withAnimation(.easeInOut(duration: 0.16)) {
                        state.isLogExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: state.isLogExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(.secondary)
                        Text("构建终端")
                            .font(.system(size: 13, weight: .bold))
                        if !state.logs.isEmpty {
                            Text("\(state.logs.count)")
                                .font(.system(size: 10.5, weight: .semibold, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1)
                                .background(Color.primary.opacity(0.07))
                                .clipShape(Capsule())
                        }
                    }
                }
                .buttonStyle(.plain)

                Spacer()

                if !state.logs.isEmpty {
                    Button("复制") { state.copyAllLogs() }
                        .buttonStyle(.borderless)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Button("清空") { state.clearLogs() }
                        .buttonStyle(.borderless)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                }
            }

            if state.isLogExpanded {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            if state.logs.isEmpty {
                                Text("$ 等待选择原厂固件或启动构建…")
                                    .font(.system(size: 11.5, design: .monospaced))
                                    .foregroundStyle(.white.opacity(0.38))
                                    .padding(10)
                            } else {
                                ForEach(state.logs) { entry in
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        Text(entry.level.label)
                                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                                            .foregroundStyle(consoleLevelColor(entry.level))
                                            .frame(width: 34, alignment: .leading)
                                        Text(entry.timestamp)
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(.white.opacity(0.35))
                                        Text(entry.message)
                                            .font(.system(size: 11.5, design: .monospaced))
                                            .foregroundStyle(.white.opacity(0.88))
                                            .textSelection(.enabled)
                                    }
                                    .id(entry.id)
                                }
                            }
                        }
                        .padding(11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 138)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(consoleBg)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(.white.opacity(0.08), lineWidth: 1)
                    )
                    .onChange(of: state.logs.count) { _ in
                        if let last = state.logs.last {
                            withAnimation(.easeOut(duration: 0.15)) {
                                proxy.scrollTo(last.id, anchor: .bottom)
                            }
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

    // MARK: - Bottom Action Dock

    private var actionDock: some View {
        HStack(spacing: 12) {
            if state.isBusy {
                ProgressView().controlSize(.small)
                Text(state.isVerifying ? "正在执行独立字节级校验…" : (state.kind == .fenestra ? "正在应用 Fenestra cold-retry3 补丁…" : "正在构建并校验固件（通常 1–3 分钟）…"))
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
            } else if !state.blockingReasons.isEmpty {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(warnAmber)
                Text(state.blockingReasons.joined(separator: " · "))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(okGreen)
                Text("一切就绪，可立即离线构建")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if state.isBusy {
                Button("取消构建") { state.cancelTask() }
                    .buttonStyle(.bordered)
            } else {
                Button {
                    state.startBuild()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: state.kind == .fenestra ? "bolt.fill" : "hammer.fill")
                            .font(.system(size: 12, weight: .bold))
                        Text(state.kind == .fenestra ? "应用 Fenestra-PIPA12344" : (state.kind == .fenestraV71 ? "构建 Fenestra-YCX81" : "构建固件"))
                            .font(.system(size: 13.5, weight: .bold))
                    }
                    .foregroundStyle(state.canBuild ? Color.black : Color.secondary)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 9)
                    .background(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(state.canBuild ? nikonGold : Color.primary.opacity(0.08))
                    )
                }
                .buttonStyle(.plain)
                .disabled(!state.canBuild)
            }
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 13)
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
        return "\(h.prefix(10))…\(h.suffix(6))"
    }
}

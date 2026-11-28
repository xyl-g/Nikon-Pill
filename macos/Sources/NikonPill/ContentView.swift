import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @EnvironmentObject var state: AppState

    private let accentGold = Color(red: 0.95, green: 0.72, blue: 0.08)
    private let okGreen = Color(red: 0.09, green: 0.64, blue: 0.29)
    private let errRed = Color(red: 0.86, green: 0.15, blue: 0.15)
    private let warnAmber = Color(red: 0.78, green: 0.45, blue: 0.04)

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    headerSection
                    schemeSection
                    firmwareSection
                    if state.kind == .nfp {
                        featuresSection
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    outputSection
                    if let outcome = state.outcome {
                        resultSection(outcome)
                            .transition(.opacity.combined(with: .scale(scale: 0.98)))
                    }
                    logSection
                }
                .padding(.horizontal, 28)
                .padding(.top, 20)
                .padding(.bottom, 28)
                .frame(maxWidth: 960)
                .frame(maxWidth: .infinity)
            }

            Divider()
            bottomActionBar
        }
        .background(Color(nsColor: .windowBackgroundColor))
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

    // MARK: - Header

    private var headerSection: some View {
        HStack(alignment: .center, spacing: 14) {
            PillLogoView(size: 46)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 8) {
                    Text("Nikon Pill")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                    Text("Z8 · C 3.11")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(accentGold.opacity(0.18))
                        .foregroundStyle(Color.primary)
                        .clipShape(Capsule())
                }
                Text("原生离线固件补丁构建器 · Rust 核心引擎")
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            headerStatusPill

            if !state.isBundled {
                Button {
                    state.pickToolkitDir()
                } label: {
                    Label("工具包…", systemImage: "folder")
                        .font(.system(size: 12.5, weight: .medium))
                }
                .buttonStyle(.bordered)
                .disabled(state.isBusy)
            }
        }
        .padding(.bottom, 2)
    }

    @ViewBuilder
    private var headerStatusPill: some View {
        if state.isBusy {
            statusBadge(text: state.isVerifying ? "独立校验中…" : "构建中…", color: warnAmber, icon: "gearshape.2.fill")
        } else if state.isChecking {
            statusBadge(text: "校验固件中…", color: warnAmber, icon: "magnifyingglass")
        } else if state.outcome?.passed == true {
            statusBadge(text: "校验 PASS", color: okGreen, icon: "checkmark.seal.fill")
        } else if state.checkPassed {
            statusBadge(text: "固件已验证", color: okGreen, icon: "checkmark.circle.fill")
        } else if state.toolkit?.ready == true {
            statusBadge(text: "引擎就绪", color: .secondary, icon: "cpu")
        } else {
            statusBadge(text: "未就绪", color: errRed, icon: "exclamationmark.triangle.fill")
        }
    }

    private func statusBadge(text: String, color: Color, icon: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .semibold))
            Text(text)
                .font(.system(size: 12, weight: .semibold))
        }
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(color.opacity(0.11))
        .clipShape(Capsule())
    }

    // MARK: - Step 01: Scheme

    private var schemeSection: some View {
        SectionCard(step: "01", title: "构建方案", subtitle: "两套官方工具包二选一 · 均基于原厂 Z_8_0311.bin") {
            HStack(spacing: 12) {
                ForEach(ToolkitKind.allCases) { item in
                    let selected = (state.kind == item)
                    Button {
                        state.switchKind(item)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(alignment: .top) {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(item.title)
                                        .font(.system(size: 14.5, weight: .semibold))
                                        .foregroundStyle(.primary)
                                    Text(item.badge)
                                        .font(.system(size: 11, weight: .medium))
                                        .foregroundStyle(selected ? .primary : .secondary)
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(selected ? accentGold.opacity(0.24) : Color.primary.opacity(0.06))
                                        .clipShape(Capsule())
                                }
                                Spacer()
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 18))
                                    .foregroundStyle(selected ? Color.primary : Color.secondary.opacity(0.45))
                            }
                            Text(item.subtitle)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(selected ? Color(nsColor: .controlBackgroundColor) : Color.primary.opacity(0.025))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(selected ? Color.primary.opacity(0.85) : Color.primary.opacity(0.10), lineWidth: selected ? 1.6 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(state.isBusy)
                }
            }

            if let tk = state.toolkit {
                HStack(spacing: 6) {
                    Image(systemName: tk.ready == true ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(tk.ready == true ? okGreen : warnAmber)
                    let noteText = tk.ok
                        ? ((tk.notes ?? []).joined(separator: " · "))
                        : (tk.error ?? "工具包未就绪")
                    Text(noteText.isEmpty ? "就绪" : noteText)
                        .font(.system(size: 12))
                        .foregroundStyle(tk.ready == true ? .secondary : warnAmber)
                    Spacer()
                }
                .padding(.top, 2)
            }
        }
    }

    // MARK: - Step 02: Firmware

    private var firmwareSection: some View {
        SectionCard(step: "02", title: "原厂固件", subtitle: "选择或拖入 Nikon 官方 Z_8_0311.bin，自动执行 SHA-256 与容器校验") {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(firmwareIconColor.opacity(0.12))
                        .frame(width: 44, height: 44)
                    if state.isChecking {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Image(systemName: firmwareIconName)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(firmwareIconColor)
                    }
                }

                VStack(alignment: .leading, spacing: 3) {
                    if state.firmwarePath.isEmpty {
                        Text("拖入 Z_8_0311.bin 或点击右侧选择")
                            .font(.system(size: 13.5, weight: .semibold))
                        Text("仅接受官方未修改的 94.5 MB C 3.11 完整固件包")
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    } else {
                        HStack(spacing: 8) {
                            Text(URL(fileURLWithPath: state.firmwarePath).lastPathComponent)
                                .font(.system(size: 13.5, weight: .semibold))
                            if state.checkPassed {
                                Text("C \(state.checkIdentity) · 校验通过")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(okGreen)
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(okGreen.opacity(0.12))
                                    .clipShape(Capsule())
                            }
                        }
                        let mb = Double(state.firmwareSizeBytes) / 1_048_576.0
                        Text("\(state.firmwarePath) · \(String(format: "%.1f MB", mb))")
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }

                Spacer()

                HStack(spacing: 8) {
                    Button("选择…") {
                        state.pickFirmware()
                    }
                    .buttonStyle(.bordered)
                    .disabled(state.isBusy)

                    if !state.firmwarePath.isEmpty {
                        Button {
                            state.runCheck()
                        } label: {
                            Label("重新校验", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.bordered)
                        .disabled(state.isBusy || state.isChecking)
                    }
                }
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(state.isDropTargeted ? accentGold.opacity(0.08) : Color.primary.opacity(0.025))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        state.isDropTargeted ? accentGold : (state.checkError != nil ? errRed.opacity(0.55) : Color.primary.opacity(0.10)),
                        style: StrokeStyle(lineWidth: state.isDropTargeted ? 2 : 1, dash: state.firmwarePath.isEmpty ? [6, 4] : [])
                    )
            )

            if let err = state.checkError {
                VStack(alignment: .leading, spacing: 6) {
                    Label("校验失败 · \(err.message)", systemImage: "exclamationmark.octagon.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(errRed)

                    if !err.expected.isEmpty {
                        HStack(spacing: 6) {
                            Text("期望")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Text(abbreviateHash(err.expected))
                                .font(.system(size: 11.5, design: .monospaced))
                                .textSelection(.enabled)
                            Text("（Nikon 官方 Z8 C 3.11）")
                                .font(.system(size: 11.5))
                                .foregroundStyle(.secondary)
                        }
                    }
                    if !err.actual.isEmpty {
                        HStack(spacing: 6) {
                            Text("实际")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Text(abbreviateHash(err.actual))
                                .font(.system(size: 11.5, design: .monospaced))
                                .textSelection(.enabled)
                        }
                    }
                    Text("文件可能下载不完整、版本非 C 3.11 或已被修改，请重新获取官方原包后点击「重新校验」。")
                        .font(.system(size: 12))
                        .foregroundStyle(warnAmber)
                        .padding(.top, 2)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(errRed.opacity(0.07))
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(errRed.opacity(0.25), lineWidth: 1)
                )
            }
        }
    }

    private var firmwareIconName: String {
        if state.firmwarePath.isEmpty { return "arrow.down.doc" }
        if state.checkError != nil { return "xmark.shield.fill" }
        if state.checkPassed { return "checkmark.shield.fill" }
        return "doc.fill"
    }

    private var firmwareIconColor: Color {
        if state.firmwarePath.isEmpty { return .secondary }
        if state.checkError != nil { return errRed }
        if state.checkPassed { return okGreen }
        return .primary
    }

    // MARK: - Step 03: Feature Groups (NFP)

    private var featuresSection: some View {
        SectionCard(
            step: "03",
            title: "补丁功能组",
            subtitle: "至少选 1 组 · 动态读取上游功能清单",
            trailing: {
                HStack(spacing: 8) {
                    Text("已选 \(state.selectedFeatures.count) / \(state.availableFeatures.count) 组")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.secondary)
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
            }
        ) {
            let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(state.availableFeatures, id: \.self) { key in
                    let meta = FeatureMeta.forKey(key)
                    let selected = state.selectedFeatures.contains(key)
                    Button {
                        state.toggleFeature(key)
                    } label: {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Image(systemName: meta.icon)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(selected ? .primary : .secondary)
                                    .frame(width: 26, height: 26)
                                    .background(selected ? accentGold.opacity(0.24) : Color.primary.opacity(0.06))
                                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                                Text(meta.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.primary)
                                Spacer()
                                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 17))
                                    .foregroundStyle(selected ? Color.primary : Color.secondary.opacity(0.4))
                            }
                            Text(meta.subtitle)
                                .font(.system(size: 12))
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            if !meta.tags.isEmpty {
                                HStack(spacing: 5) {
                                    ForEach(meta.tags, id: \.self) { t in
                                        Text(t)
                                            .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(Color.primary.opacity(0.05))
                                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                                    }
                                }
                            }
                        }
                        .padding(13)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                        .background(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .fill(selected ? Color(nsColor: .controlBackgroundColor) : Color.primary.opacity(0.02))
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(selected ? Color.primary.opacity(0.8) : Color.primary.opacity(0.10), lineWidth: selected ? 1.5 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .disabled(state.isBusy)
                }
            }
        }
    }

    // MARK: - Step 04: Output & Identity

    private var outputSection: some View {
        SectionCard(
            step: state.kind == .nfp ? "04" : "03",
            title: state.kind == .nfp ? "版本与输出" : "输出位置",
            subtitle: state.kind == .nfp ? "公开版本号会直接写入相机菜单显示" : "Fenestra 版本由官方 cold-retry3.fxpatch 固定"
        ) {
            if state.kind == .nfp {
                let id = state.identityCheck
                HStack(alignment: .top, spacing: 14) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text("公开版本（NN.NN）")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            TextField("例如 04.08", text: $state.version)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 13.5, design: .monospaced))
                                .disabled(state.isBusy)

                            if id.version_ok {
                                HStack(spacing: 5) {
                                    Circle()
                                        .fill(okGreen)
                                        .frame(width: 6, height: 6)
                                    Text("相机显示 C \(state.version.trimmingCharacters(in: .whitespaces))")
                                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                        .foregroundStyle(okGreen)
                                }
                                .padding(.horizontal, 9)
                                .padding(.vertical, 5)
                                .background(okGreen.opacity(0.10))
                                .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                            } else if !state.version.isEmpty {
                                Text("需为 NN.NN")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(errRed)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity)

                    VStack(alignment: .leading, spacing: 5) {
                        Text("内部 tag（小写字母+数字）")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(.secondary)
                        HStack(spacing: 8) {
                            TextField("p0", text: $state.tag)
                                .textFieldStyle(.roundedBorder)
                                .font(.system(size: 13.5, design: .monospaced))
                                .frame(width: 90)
                                .disabled(state.isBusy)
                            Text(id.tag_ok || state.tag.isEmpty ? "仅记录用，不显示在相机菜单" : "格式如 p0")
                                .font(.system(size: 11.5))
                                .foregroundStyle(id.tag_ok || state.tag.isEmpty ? .secondary : errRed)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("保存目录")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    TextField("选择保存目录（构建时自动创建时间戳子目录）", text: $state.outputDir)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 13))
                        .disabled(state.isBusy)
                    Button("更改…") {
                        state.pickOutputDir()
                    }
                    .buttonStyle(.bordered)
                    .disabled(state.isBusy)
                }
                Text("输出预览：\(state.outputPreview)")
                    .font(.system(size: 11.5, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
    }

    // MARK: - Result Card

    private func resultSection(_ out: BuildOutcome) -> some View {
        let color = out.passed ? okGreen : warnAmber
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: out.passed ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 18))
                    .foregroundStyle(color)
                Text(out.passed ? "构建完成 · 独立校验 PASS" : "构建完成 · 校验状态：\(out.verifyStatus)")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(color)
                Spacer()
                if state.copiedShaToast {
                    Text("已复制 SHA-256")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(okGreen)
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                detailRow(label: "输出文件", value: out.outputBin)
                detailRow(label: "SHA-256", value: out.sha256)
                detailRow(label: "固件身份", value: "\(out.identity.isEmpty ? "—" : out.identity) · \(out.features.joined(separator: ", "))")
            }

            HStack(spacing: 8) {
                Button {
                    state.revealOutputInFinder()
                } label: {
                    Label("在 Finder 中显示", systemImage: "folder")
                }
                .buttonStyle(.borderedProminent)
                .tint(color)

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

                Spacer()
            }
            .padding(.top, 2)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(color.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(color.opacity(0.32), lineWidth: 1.2)
        )
    }

    private func detailRow(label: String, value: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: 56, alignment: .leading)
            Text(value)
                .font(.system(size: 11.5, design: .monospaced))
                .textSelection(.enabled)
                .lineLimit(2)
        }
    }

    // MARK: - Build Log Console

    private var logSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button {
                    withAnimation(.easeInOut(duration: 0.18)) {
                        state.isLogExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: state.isLogExpanded ? "chevron.down" : "chevron.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Text("构建日志")
                            .font(.system(size: 13.5, weight: .semibold))
                        if !state.logs.isEmpty {
                            Text("\(state.logs.count)")
                                .font(.system(size: 11, weight: .medium, design: .monospaced))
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
                    Button("复制日志") { state.copyAllLogs() }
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
                                Text("等待选择原厂固件或启动构建…")
                                    .font(.system(size: 12, design: .monospaced))
                                    .foregroundStyle(.tertiary)
                                    .padding(10)
                            } else {
                                ForEach(state.logs) { entry in
                                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                                        Text(entry.level.label)
                                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                            .foregroundStyle(entry.level.color)
                                            .frame(width: 34, alignment: .leading)
                                        Text(entry.timestamp)
                                            .font(.system(size: 11, design: .monospaced))
                                            .foregroundStyle(.tertiary)
                                        Text(entry.message)
                                            .font(.system(size: 11.5, design: .monospaced))
                                            .foregroundStyle(.primary)
                                            .textSelection(.enabled)
                                    }
                                    .id(entry.id)
                                }
                            }
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 150)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color(nsColor: .textBackgroundColor))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.10), lineWidth: 1)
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

    // MARK: - Sticky Action Bar

    private var bottomActionBar: some View {
        HStack(spacing: 12) {
            if state.isBusy {
                ProgressView()
                    .controlSize(.small)
                Text(state.isVerifying ? "正在执行独立字节级校验…" : (state.kind == .fenestra ? "正在应用 Fenestra cold-retry3 补丁…" : "正在构建并校验固件（通常 1–3 分钟）…"))
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
            } else if !state.blockingReasons.isEmpty {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 12.5))
                    .foregroundStyle(warnAmber)
                Text(state.blockingReasons.joined(separator: " · "))
                    .font(.system(size: 12.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(okGreen)
                Text("全部条件已就绪，可以开始离线构建")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if state.isBusy {
                Button("取消") {
                    state.cancelTask()
                }
                .buttonStyle(.bordered)
            } else {
                Button {
                    state.startBuild()
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "hammer.fill")
                            .font(.system(size: 12.5, weight: .semibold))
                        Text("构建固件")
                            .font(.system(size: 13.5, weight: .semibold))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.primary)
                .disabled(!state.canBuild)
            }
        }
        .padding(.horizontal, 28)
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

// MARK: - Reusable Section Card

private struct SectionCard<Content: View, Trailing: View>: View {
    let step: String
    let title: String
    let subtitle: String
    let trailing: () -> Trailing
    let content: () -> Content

    init(
        step: String,
        title: String,
        subtitle: String,
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() },
        @ViewBuilder content: @escaping () -> Content
    ) {
        self.step = step
        self.title = title
        self.subtitle = subtitle
        self.trailing = trailing
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(step)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
                Text(title)
                    .font(.system(size: 15, weight: .bold))
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                trailing()
            }
            content()
        }
        .padding(18)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
    }
}

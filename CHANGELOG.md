# 更新日志 / Changelog

格式参考 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.1.0/)；版本号遵循语义化。

## [0.4.3] — 2026-11-29

### 新增与优化
- **内置应用更新检查**（macOS SwiftUI & Windows WinUI 3）：启动时静默检查 GitHub Releases (`xyl-g/Nikon-Pill`) 最新版本，也支持在边栏底部或 macOS 应用菜单手动「检查更新」，发现新版后一键跳转下载对应平台安装包。
- **界面极简瘦身**：移除冗余副标题、重复肩屏预览卡、功能卡重复标签与多余路径预览，日志面板改为默认折叠（开始构建时自动展开），仅保留必要信息与关键风险提示。

## [0.4.2] — 2026-11-29

### 新增
- **三方案原生支持**（按作者命名区分两个 Fenestra 分支）：
  - **NikonFirmwarePatch**（XinmiaoZhao）：4 功能组 15 种组合 + 自定版本号 + 独立校验
  - **Fenestra-YCX81**（`YCX81/fenestra-z8` V71.7-r7）：新增 `fenestra-v71` 后端，调用其 NFP 兼容构建器 `live-filmsim`（含实时 3D LUT、CEVA-XM6 硬件 DSP、实况照片、C64、竖屏录像与重定位 NFP v0.5.1），支持自定版本号、独立 `verify.py` 校验，并自动导出 `FENESTRA/` 6 个开源运行时文件
  - **Fenestra-PIPA12344**（`PIPA12344/Fenestra-Z8-C311-source` cold-retry3 r10）：官方基线一键应用 + 哈希比对

## [0.4.1] — 2026-11-28

### 界面重设计
- **「Z8 相机工作台」双栏桌面 UI**（macOS SwiftUI & Windows WinUI 3 同步升级）：
  - 左侧控制边栏：尼康琥珀金指示条方案卡、紧凑固件卡槽、深色 **Z8 TOP LCD 肩屏实时预览卡**（联动版本号、功能组数、输出文件名与就绪 LED）
  - 右侧主工作区：大间距 2×2 功能组矩阵（NFP 模式）、3 步刷机与 `.wlm` 插件流程卡（Fenestra 模式）、一行式版本身份与输出栏、可折叠深色终端日志抽屉及底部固定操作栏

## [0.4.0] — 2026-11-28

### 架构重构
- **原生桌面 + Rust 共享核心**：彻底移除 PySide6 与 PyInstaller 桌面壳，改为双端原生界面 + 统一 Rust 核心库：
  - `core/`（`nikon-pill-core`）：零外部 crate 依赖的纯标准库 Rust 核心，通过 C ABI (`core/include/nikon_pill_core.h`) 提供工具包探测、原生流式 SHA-256、版本身份校验、可取消进程调度与自动独立校验。
  - `macos/`：**SwiftUI** 原生应用，静态链接 `libnikon_pill_core.a`（主程序 ~1.9 MB，零外部 dylib 依赖），新增纯 Swift CoreGraphics 矢量 `.icns` 图标生成器。
  - `windows/`：**WinUI 3**（.NET 8 + Windows App SDK 1.6）原生应用，采用 Mica 材质与 Fluent Design，通过 P/Invoke 调用 `nikon_pill_core.dll`。
- **UI 全面升级**：
  - 清晰的 01–04 步骤流卡片、原生深浅色自适应、顶部实时状态胶囊、拖拽高亮固件区、带图标与能力标签的功能组卡片、相机显示版本实时预览（`相机显示 C 04.08`）、底部固定操作栏与结构化构建日志控制台。
- **构建期内置上游发布包**：保留构建时自动拉取并 SHA-256 校验 NFP / Fenestra 官方 Release 资产与独立免安装 Python 运行时的方案，确保与上游审阅配方 100% 字节一致。

## [0.3.0] — 2026-11-22

### 变更
- 跟进上游：NikonFirmwarePatch **v0.4.0 → v0.5.0**（"Regrouped feature set"）
  - 功能组重组：`framing`+`video-quality` 合并为 **video-recording**，
    `photo-tools` 拆分为 **still-photo-tools** + **raw-precapture**
  - UI 功能组卡片动态化：卡片由工具包实际功能组生成

## [0.2.0] — 2026-11-10

### 新增
- 双构建方案：NikonFirmwarePatch 与 Fenestra Z8 cold-retry3 二选一
- Fenestra 产物自动比对官方 r10 基线哈希（`0a9cdd07…`）

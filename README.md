# 💊 Nikon Pill

**Nikon Z8 · C 3.11 固件补丁原生桌面构建器** —— 一份原厂固件，两套官方补丁方案二选一：

| 方案 | 来源 | 特点 |
|---|---|---|
| **NikonFirmwarePatch** | [XinmiaoZhao/NikonFirmwarePatch](https://github.com/XinmiaoZhao/NikonFirmwarePatch) v0.5.0 / v0.5.1 | 四功能组任意组合（15 种）、自定版本号（相机菜单显示）、构建含独立字节级校验 |
| **Fenestra-YCX81**（实验） | `YCX81/fenestra-z8` V71.7-r7 | 实时 3D LUT + CEVA-XM6 DSP + 实况照片 + C64 + 含 NFP v0.5.1；**⚠ 非标准发布流程、上游可靠性较弱且 V71.7-r7 尚未实机验证，请谨慎使用** |
| **Fenestra-PIPA12344** | [PIPA12344/Fenestra-Z8-C311-source](https://github.com/PIPA12344/Fenestra-Z8-C311-source) r10 | 官方基线一键应用（秒级），机内经 **Z8Mouldes** 模块菜单使用，功能经 `.wlm` 插件扩展 |

自 **v0.4.0** 起，Nikon Pill 已从 PySide6 + PyInstaller 重构为 **原生桌面 + Rust 共享核心** 架构：

- **Rust 共享核心 (`core/`)**：零外部 crate 依赖（纯 `std`），通过 C ABI (`core/include/nikon_pill_core.h`) 暴露给双端原生 UI，统一负责工具包探测、流式 SHA-256 校验、版本身份校验、可取消的进程树调度与日志流过滤。
- **macOS 原生桌面 (`macos/`)**：纯 **SwiftUI**（macOS 13+），静态链接 `libnikon_pill_core.a`（主程序仅 ~1.9 MB，零 Qt / 零 PyInstaller），原生深浅色适配、矢量 💊 图标与 `.icns` 生成、拖拽固件区、步骤流卡片、相机显示预览与底部毛玻璃操作栏。
- **Windows 原生桌面 (`windows/`)**：纯 **WinUI 3**（.NET 8 + Windows App SDK 1.6），通过 P/Invoke 调用 `nikon_pill_core.dll`，采用 Mica 材质与 Fluent Design。
- **为何保留内置上游发布包与独立运行时**：经核查，[NFP Releases](https://github.com/XinmiaoZhao/NikonFirmwarePatch/blob/main/docs/releases.md) 发布的是 Python CLI 工具包（`patch.py` / `verify.py` + 预编译单元 + `capstone`，其 Mac app 仅限 Apple Silicon GUI），Fenestra r10 发布的是 `cold-retry3.fxpatch` + Python `patcher.py`。为确保与上游审阅配方 100% 字节级一致且不魔改固件补丁逻辑，构建打包时直接内置上游发布资产与独立免安装 Python 运行时（最终用户无需安装 Python 或编译器）。

## 目录结构

```text
core/
  Cargo.toml                 # 零外部依赖 Rust 核心库 (staticlib + cdylib)
  include/nikon_pill_core.h  # SwiftUI 与 WinUI 3 共用的 C ABI 头文件
  src/
    lib.rs                   # extern "C" 导出层
    sha256.rs                # 纯标准库 FIPS 180-4 流式 SHA-256
    json.rs                  # 纯标准库 JSON 解析与序列化
    toolkit.rs               # NFP/Fenestra 工具包探测、FEATURES 解析与运行时定位
    runner.rs                # 可取消进程树调度、日志过滤、构建与自动独立校验
macos/
  Package.swift              # SwiftUI 可执行包（静态链接 libnikon_pill_core.a）
  Info.plist.template        # .app Bundle 清单模板
  scripts/make_icon.swift    # 纯 Swift CoreGraphics 矢量生成 AppIcon.icns
  Sources/
    CNikonPillCore/          # C 模块桥接 (module.modulemap + shim.h)
    NikonPill/               # SwiftUI 视图、AppState、RustBridge、PillLogoView
windows/
  NikonPill.csproj           # WinUI 3 (.NET 8 + Windows App SDK) 项目
  App.xaml / App.xaml.cs     # Fluent 主题与色板
  MainWindow.xaml(.cs)       # Mica 背景、拖拽固件、功能卡片、日志与结果卡
  Services/RustBridge.cs     # nikon_pill_core.dll P/Invoke 封装
```

## 快速构建

### macOS（SwiftUI + Rust）

环境要求：Rust 工具链（`cargo`）、Swift 5.9+（Xcode 或 Command Line Tools）。

```zsh
# 1. 编译并测试 Rust 核心库
cargo test --manifest-path core/Cargo.toml
MACOSX_DEPLOYMENT_TARGET=13.0 cargo build --release --manifest-path core/Cargo.toml

# 2. 编译 macOS SwiftUI 应用
swift build -c release --package-path macos

# 3. 生成原生矢量 .icns 图标
swift macos/scripts/make_icon.swift build/AppIcon.icns
```

打包 `.app` 时将 `macos/.build/release/NikonPill`、`build/AppIcon.icns`、`macos/Info.plist.template` 以及上游 `nfp/`、`fenestra/`、独立 Python 运行时放入 `Nikon Pill.app/Contents/Resources/` 即可。

### Windows（WinUI 3 + Rust）

环境要求：Rust 工具链（`cargo`）、.NET 8 SDK（Windows 10/11）。

```powershell
cargo build --release --manifest-path core\Cargo.toml
dotnet publish windows\NikonPill.csproj -c Release -r win-x64 --self-contained true -o dist\NikonPill-Windows-x64
```

打包时将上游 `nfp/`、`fenestra/`、独立 Python 运行时以及 `core\target\release\nikon_pill_core.dll` 复制到发布目录同级即可。

## 刷机与免责声明

- **NFP 产物**：将 `Z_8_NNNN.bin` 拷到存储卡根目录，按尼康官方固件更新流程操作；功能直接出现在原生菜单。
- **Fenestra 产物**：先将 `Z_8_0311-cold-retry3.bin` 改名为 `Z_8_0311.bin` 刷入作为基线固件；再将 Fenestra r10 的 `FENESTRA/` 文件夹放到启动卡根目录，冷启动后机内出现 **Z8Mouldes** 菜单。
- **本工具只做离线构建，不与相机通信，实验固件风险自担**。Nikon、Z8 为 Nikon Corporation 的商标，本项目与 Nikon 官方无关。

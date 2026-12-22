# DeskLilt

<img src="Resources/DeskLilt.png" width="112" alt="DeskLilt 图标">

DeskLilt 是一个轻量级原生 macOS 菜单栏工具，用两个相互独立的功能增强日常桌面操作：

- 为传统鼠标滚轮提供反转、平滑滚动和分应用排除。
- 提供窗口级切换面板，支持窗口缩略图、跨桌面切换和窗口管理操作。

当前版本为 **v0.2.0**。项目已经从单一滚轮助手调整为按功能划分的 Swift Package，设置界面和图标也已完成品牌迁移。

## 功能

### 鼠标滚轮

- 独立开启垂直或水平反转，不改变触控板与 Magic Mouse 的连续、惯性滚动。
- 为离散滚轮提供帧率无关的平滑缓动，可调整步长、持续时间与连续加速。
- `Shift` + 垂直滚轮映射为横向滚动，`Command` / `Control` 组合滚轮保持原生缩放行为。
- 使用合成事件标记避免回环，并在监听超时或休眠唤醒后重新检查权限。
- 可按应用排除，排除范围仅在滚轮模块生效。

### 窗口切换

- 默认 `Command + Tab`，可改为 `Option + Tab`；`Shift` 反向切换。
- 使用相同修饰键加反引号切换当前应用的窗口。
- 默认展示当前桌面的可见窗口和系统可识别的跨桌面全屏窗口，按当前桌面顺序和最近使用时间排序。
- 窗口缩略图需要 macOS 14 或更高版本以及录屏权限；未授权或运行 macOS 13 时显示应用图标。
- 缩略图优先加载选中和可见卡片，预热与面板捕获合计最多并发 3 个请求。
- 支持方向键、数字键 `1–9`、鼠标悬停和点击、`Esc`、`W`、`M`、`H`、`Q`。
- 快速松键直接切换，按住修饰键时显示 HUD；等待后台窗口扫描时不执行关闭、退出、隐藏或最小化指令。

### 系统集成

- 单实例运行，菜单栏常驻，登录时启动使用 `SMAppService.mainApp`。
- 设置窗口包含通用、外观与图标、鼠标滚轮、窗口切换、快捷键、排除应用、权限管理、关于八个页面。
- 菜单栏图标可在运行状态、DeskLilt 品牌、鼠标、窗口样式之间切换；Dock 图标默认关闭，可按需开启。
- 不引入第三方依赖，应用图标由脚本生成并打包为 `.icns`。

## 系统要求与权限

- macOS 13.0 或更高版本。
- Swift 6.0 或更新版本；只安装 Command Line Tools 也可构建。
- 全局事件监听需要辅助功能权限。macOS 13–26 在“系统设置 → 隐私与安全性 → 辅助功能”授权；macOS 27+ 使用“系统与 App 保护覆盖”。
- 窗口缩略图需要 macOS 14+ 的屏幕录制权限；不授权不影响窗口切换，只显示应用图标。
- 不要与 Mos、Scroll Reverser、Mac Mouse Fix、LinearMouse 等工具同时开启滚轮反转，否则方向可能抵消。

## 构建与测试

运行测试：

```bash
./scripts/test.sh
```

构建并签名 `.app`（默认 release）：

```bash
./scripts/build-app.sh release
```

生成的应用位于 `build/DeskLilt.app`。可以通过以下命令启动：

```bash
open build/DeskLilt.app
```

需要长期使用时再复制到 `/Applications`。构建脚本优先使用登录钥匙串中的固定代码签名身份 `DeskLilt Local Signing`，这样代码更新后 designated requirement 仍指向同一证书，辅助功能和录屏权限不需要随每次构建重新授权。可用 `DESKELILT_SIGN_IDENTITY` 和 `DESKELILT_SIGN_KEYCHAIN` 覆盖身份或钥匙串路径。

如果目标机器没有该签名身份，脚本会回退到 ad-hoc 签名并给出警告。ad-hoc 签名以 CDHash 作为 designated requirement，代码变化后需要重新授权。

## 内部预览打包

生成供 Apple Silicon 内部测试的 DMG 和 SHA-256：

```bash
./scripts/package-preview.sh
```

产物位于 `dist/DeskLilt-0.2.0-arm64-preview.dmg`。内部预览包使用本机自签证书，未经过 Developer ID 签名或公证；内部用户拖入 Applications 后，首次启动被系统拦截时可在“系统设置 → 隐私与安全性 → 仍要打开”手动放行，无需终端命令。完整说明见 [docs/INTERNAL_PREVIEW.md](docs/INTERNAL_PREVIEW.md)。

## 从 Mac Scroll Helper 升级

- 应用显示名和产物改为 `DeskLilt`，仓库改为 `desk-lilt`。
- 保留原 Bundle ID `io.github.zhupp034.mac-scroll-helper`，避免仅因改名丢失系统权限身份。
- 保留旧配置键并将 `v1` 扁平配置迁移到新的分模块 `v2` 配置；原 `v1` 数据不删除，可用于回退。
- 退出旧应用后替换 `.app` 并重新打开。首次启动会检查旧配置；如果系统仍显示旧名称，可手动移除旧菜单栏项目或重启登录项。登录启动状态如未继承，请在“通用”中重新授权。

## 架构

模块依赖方向如下，应用入口负责组装，滚轮和窗口切换模块互不依赖：

```text
DeskLiltApp
├── DeskLiltCore
├── DeskLiltSystem
├── Scroll ──────> DeskLiltCore / DeskLiltSystem
└── WindowSwitcher ─> DeskLiltCore / DeskLiltSystem
```

```text
Sources/
├── DeskLiltCore/      配置模型、持久化迁移、应用身份
├── DeskLiltSystem/    事件监听、权限、工作区通知、登录项
├── Scroll/            事件处理、分类器、平滑滚动算法
├── WindowSwitcher/    窗口发现、排序状态机、缩略图、HUD、窗口操作
└── DeskLiltApp/       应用入口、协调器、菜单栏和 SwiftUI 设置
Tests/
├── DeskLiltCoreTests/
├── DeskLiltSystemTests/
├── ScrollTests/
└── WindowSwitcherTests/
```

更详细的设计与约束见 [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md)。

## 已知限制

- 窗口缩略图在 macOS 13 上不可用，按设计降级为图标卡片。
- 跨桌面精确激活依赖系统事件和私有 SkyLight 接口；系统升级后可能退化到 AppKit 激活。
- 多窗口、全屏、多桌面切换和真实权限恢复需要真机交互验证，自动化测试主要覆盖纯逻辑与模拟输入。

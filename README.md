# mac-scroll-helper

轻量级原生 macOS 菜单栏工具（Swift + AppKit + CoreGraphics），只做两件事：

- 独立反转**传统鼠标滚轮**方向（不影响触控板 / Magic Mouse 自然滚动）
- 给离散滚轮加上**帧率无关的平滑滚动缓动**（按需驱动 120Hz 定时器，空闲时自动挂起、CPU 接近 0%）

## 功能（MVP `v0.1.0`）

- 区分传统离散滚轮与触控板连续/惯性滚动，保留触控板原生体验
- 通过 `eventSourceUserData` 标记合成事件，避免事件回环死循环
- 监听 `.tapDisabledByTimeout` / `.tapDisabledByUserInput`，自动恢复 `CGEventTap`
- 垂直 / 水平方向独立反转开关
- 平滑滚动开关与三项参数调节：步长（`stepPixels`）、平滑持续时间（`durationSeconds`）、连续加速倍率（`speedBoost`）
- 遇到 `Cmd` / `Control` 组合键滚轮时自动放行，避免影响缩放等快捷键
- 基于 `SMAppService.mainApp` 的登录启动开关（macOS 13+）
- 纯 AppKit 菜单栏 + 简洁设置窗口，无 Dock 图标、无第三方依赖

## 运行要求

- macOS 13.0+
- Swift 6.0+（仅 Command Line Tools 即可构建，无需完整 Xcode）
- **系统权限**：需要授权全局事件拦截权限
  - macOS 13–26：`系统设置 → 隐私与安全性 → 辅助功能`
  - macOS 27+：`系统设置 → 隐私与安全性 → 系统与 App 保护覆盖`

> 注意：不要与 Mos、Scroll Reverser、Mac Mouse Fix、LinearMouse 等同类工具同时开启滚轮反转，否则方向会互相抵消或重复平滑。

## 开发与构建

运行单元测试（已适配仅安装 Command Line Tools 的环境）：

```bash
chmod +x scripts/test.sh
./scripts/test.sh
```

*(若已安装完整 Xcode，也可直接运行 `swift test`。)*

构建 `.app`（默认 `release`）：

```bash
chmod +x scripts/build-app.sh
./scripts/build-app.sh release
```

启动打包后的应用：

```bash
open build/MacScrollHelper.app
```

可选：复制到 `/Applications` 长期使用：

```bash
cp -R build/MacScrollHelper.app /Applications/
open /Applications/MacScrollHelper.app
```

## 关于本地签名

`scripts/build-app.sh` 默认使用 ad-hoc 签名（`codesign --sign -`）。每次重新编译后如果 macOS 判定签名哈希发生变化，可能需要重新勾选一次权限。若长期开发调试，建议在钥匙串创建自签代码签名证书替换脚本中的 `--sign -`。

## 目录结构

```text
├── Package.swift
├── scripts/build-app.sh
├── Sources/
│   ├── MacScrollHelperCore/      # 纯逻辑：配置、事件分类与平滑滚动算法
│   └── MacScrollHelperApp/       # AppKit 菜单栏界面、CGEventTap 控制器与登录项
└── Tests/
    └── MacScrollHelperCoreTests/ # 核心逻辑单元测试
```

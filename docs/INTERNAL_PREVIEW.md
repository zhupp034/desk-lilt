# DeskLilt v0.2.0 内部预览版

> 这是面向内部测试的 Apple Silicon 预览包，不是面向公众的稳定分发版本。

## 包信息

- 架构：arm64（Apple Silicon）
- 最低系统：macOS 13.0
- 版本：0.2.0（build 3）
- 签名：本机自签证书 `DeskLilt Local Signing`
- 未使用 Apple Developer ID 签名，也未经过 Apple 公证

由于自签证书不受其他 Mac 的系统信任，首次下载后 macOS 会触发 Gatekeeper 提示。只建议在可信的内部设备上测试；公开分发仍需要 Developer ID 签名、公证和 stapling。

## 安装

1. 下载并解压 ZIP。
2. 将 `DeskLilt.app` 移到 `/Applications`。
3. 在终端清除下载隔离标记并启动：

```bash
xattr -dr com.apple.quarantine /Applications/DeskLilt.app
open /Applications/DeskLilt.app
```

4. 在系统设置中授予辅助功能权限。窗口切换只需要辅助功能权限；屏幕录制仅用于缩略图，可以选择不授权。
5. 首次从本机自签证书启动时需要重新授权一次，之后使用相同证书构建的更新会保持签名身份。

## 新增设置

打开 `DeskLilt → 偏好设置 → 外观与图标`：

- 菜单栏图标可选：运行状态、DeskLilt 图标、鼠标、窗口。
- 可选择在 Dock 中显示 DeskLilt 图标，默认保持纯菜单栏模式。

## 校验

GitHub Release 同时提供 `*.zip.sha256` 文件。可执行：

```bash
shasum -a 256 -c DeskLilt-0.2.0-arm64-preview.zip.sha256
```

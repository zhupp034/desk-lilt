# DeskLilt v0.2.0 内部预览版

> 这是面向可信内部用户的 Apple Silicon DMG 预览包，不是面向公众的稳定分发版本。

## 包信息

- 格式：DMG，内含 `DeskLilt.app`、`Applications` 快捷方式和本说明
- 架构：arm64（Apple Silicon）
- 最低系统：macOS 13.0
- 版本：0.2.0（build 4）
- 签名：本机自签证书 `DeskLilt Local Signing`
- 未使用 Apple Developer ID 签名，也未经过 Apple 公证

由于自签证书不受其他 Mac 的系统信任，首次启动会被 macOS Gatekeeper 拦截。内部用户可以通过系统设置手动放行当前应用，不需要终端命令，也不需要删除隔离属性。只建议在可信的内部设备上测试；公开分发仍需要 Developer ID 签名、公证和 stapling。

## 安装

1. 下载并双击打开 DMG。
2. 将 `DeskLilt.app` 拖入 `Applications`。
3. 从 `/Applications` 启动 DeskLilt，看到“无法验证开发者”或“Apple 无法验证此 App”的提示后选择完成并关闭提示。
4. 打开“系统设置 → 隐私与安全性”，滚动到“安全性”区域，点击 **仍要打开**。
5. 输入密码或使用 Touch ID 确认，再次点击 **打开**。
6. 按应用提示授予辅助功能权限。窗口切换只需要辅助功能权限；屏幕录制仅用于缩略图，可以选择不授权。
7. 首次从本机自签证书启动时需要授权一次，之后使用相同证书构建的更新会保持签名身份。

## 新增设置

打开 `DeskLilt → 偏好设置 → 外观与图标`：

- 菜单栏图标可选：运行状态、DeskLilt 图标、鼠标、窗口。
- 可选择在 Dock 中显示 DeskLilt 图标，默认保持纯菜单栏模式。

## 校验

GitHub Release 同时提供 `*.dmg.sha256` 文件。可在终端执行：

```bash
shasum -a 256 -c DeskLilt-0.2.0-arm64-preview.dmg.sha256
```

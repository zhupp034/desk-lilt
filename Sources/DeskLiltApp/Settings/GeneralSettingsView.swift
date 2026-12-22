import DeskLiltSystem
import SwiftUI
import WindowSwitcher

struct GeneralSettingsView: View {
    @ObservedObject var model: SettingsModel
    @State private var confirmReset = false

    var body: some View {
        Form {
            Section("运行状态") {
                service("鼠标滚轮", enabled: model.settings.scroll.isEnabled, active: model.status.isScrollActive)
                service("窗口切换", enabled: model.settings.windowSwitcher.isEnabled, active: model.status.isKeyboardActive)
                if !model.status.isTrusted {
                    Button("申请系统权限…", action: model.permissionAction)
                }
            }
            Section("启动") {
                Toggle("登录时自动启动", isOn: Binding(
                    get: { model.loginStatus != .disabled },
                    set: { model.setLoginEnabled($0) }
                ))
                if model.loginStatus == .requiresApproval {
                    LabeledContent("等待系统批准") {
                        Button("打开登录项设置…") { LoginItemManager.openSystemSettings() }
                    }
                }
            }
            Section {
                LabeledContent("滚轮与窗口切换") {
                    Button("恢复默认设置…") { confirmReset = true }
                }
            } footer: {
                Text("保留排除应用名单和登录启动设置。")
            }
        }
        .alert("恢复滚轮和窗口切换的默认设置？", isPresented: $confirmReset) {
            Button("取消", role: .cancel) {}
            Button("恢复默认", role: .destructive) { model.reset() }
        }
    }

    private func service(_ label: String, enabled: Bool, active: Bool) -> some View {
        LabeledContent(label) {
            if !enabled {
                Label("已关闭", systemImage: "pause.circle").foregroundStyle(.secondary)
            } else if !model.status.isTrusted {
                Label("等待授权", systemImage: "lock").foregroundStyle(.orange)
            } else if active {
                Label("运行中", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            } else {
                Label("监听未激活", systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
        }
    }
}

struct PermissionsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section {
                LabeledContent("辅助功能 / 保护覆盖") {
                    if model.status.isTrusted {
                        Label("已授权", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
                    } else {
                        Button("申请系统权限…", action: model.permissionAction)
                    }
                }
            } header: {
                Text("全局事件监听")
            } footer: {
                Text("允许 DeskLilt 处理鼠标滚轮和窗口切换快捷键。")
            }
            Section("窗口缩略图") {
                ThumbnailPermissionRow(model: model)
            }
        }
        .onAppear { model.refreshSystemState() }
    }
}

struct ThumbnailPermissionRow: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        if !WindowThumbnailService.isSupported {
            Text("当前显示应用图标。窗口缩略图需要 macOS 14 或更高版本。")
                .foregroundStyle(.secondary)
        } else if model.screenPermission {
            LabeledContent("屏幕录制") {
                Label("已授权", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            }
        } else {
            LabeledContent {
                Button("授权录屏…") {
                    WindowThumbnailService.requestPermissionAndOpenSettings()
                }
            } label: {
                Text("屏幕录制")
                Text("可选。未授权时显示应用图标。")
            }
        }
    }
}

struct AboutView: View {
    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: NSApplication.shared.applicationIconImage)
                .resizable()
                .scaledToFit()
                .frame(width: 104, height: 104)
                .accessibilityHidden(true)
            Text("DeskLilt").font(.largeTitle.bold())
            Text("版本 \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.2.0")")
                .foregroundStyle(.secondary)
            Text("鼠标滚轮增强与窗口切换")
                .padding(.top, 8)
        }
    }
}

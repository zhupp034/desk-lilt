import DeskLiltCore
import SwiftUI

struct SwitcherSettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section {
                Toggle("启用窗口切换", isOn: model.binding(\.windowSwitcher.isEnabled))
                Toggle("包含最小化窗口和已隐藏的应用", isOn: model.binding(\.windowSwitcher.showMinimized))
                    .disabled(!model.settings.windowSwitcher.isEnabled)
            } footer: {
                Text("默认显示当前桌面窗口及其他桌面可识别的全屏窗口。")
            }
            Section("操作") {
                LabeledContent("切换窗口", value: model.settings.windowSwitcher.shortcut.displayLabel)
                if model.settings.windowSwitcher.sameAppEnabled {
                    LabeledContent("同应用窗口", value: model.settings.windowSwitcher.shortcut.sameAppDisplayLabel)
                }
                Text("轻按快速切换，按住修饰键查看窗口。可在「快捷键」中更改组合键。")
                    .foregroundStyle(.secondary)
            }
            Section("窗口缩略图") {
                ThumbnailPermissionRow(model: model)
            }
        }
    }
}

struct ShortcutSettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section {
                Picker("切换窗口", selection: model.binding(\.windowSwitcher.shortcut)) {
                    ForEach(WindowSwitcherShortcut.allCases, id: \.self) { shortcut in
                        Text(shortcut.displayLabel).tag(shortcut)
                    }
                }
                Toggle("同应用窗口切换（\(model.settings.windowSwitcher.shortcut.sameAppDisplayLabel)）",
                       isOn: model.binding(\.windowSwitcher.sameAppEnabled))
            } footer: {
                Text(model.settings.windowSwitcher.isEnabled
                     ? "同时按住 Shift 可反向切换。"
                     : "请先在「窗口切换」中启用该功能。")
            }
            .disabled(!model.settings.windowSwitcher.isEnabled)
            Section("按住切换修饰键时") {
                LabeledContent("选择窗口", value: "←  ↑  ↓  →")
                LabeledContent("直接切换", value: "1 – 9")
                LabeledContent("关闭窗口 / 最小化或恢复", value: "W / M")
                LabeledContent("隐藏应用 / 退出应用", value: "H / Q")
                LabeledContent("确认 / 取消", value: "Return / Esc")
            }
        }
    }
}

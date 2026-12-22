import DeskLiltCore
import SwiftUI

struct AppearanceSettingsView: View {
    @ObservedObject var model: SettingsModel

    var body: some View {
        Form {
            Section("菜单栏图标") {
                Picker("图标样式", selection: model.binding(\.appearance.menuBarIconStyle)) {
                    ForEach(MenuBarIconStyle.allCases, id: \.self) { style in
                        Text(style.displayName).tag(style)
                    }
                }
                Text("选择运行状态、DeskLilt 品牌、鼠标或窗口图标。状态图标会在监听运行时切换为填充样式。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Section {
                Toggle("在 Dock 中显示 DeskLilt 图标", isOn: model.binding(\.appearance.showDockIcon))
            } header: {
                Text("Dock")
            } footer: {
                Text("默认关闭，应用仅驻留在菜单栏。开启后会显示 Dock 图标，关闭设置窗口后也可从 Dock 重新打开。")
            }
        }
    }
}

import SwiftUI

enum SettingsPage: String, CaseIterable {
    case general = "通用"
    case appearance = "外观与图标"
    case scroll = "鼠标滚轮"
    case switcher = "窗口切换"
    case shortcuts = "快捷键"
    case exclusions = "排除应用"
    case permissions = "权限管理"
    case about = "关于"

    var icon: String {
        switch self {
        case .general: "gearshape"
        case .appearance: "paintbrush"
        case .scroll: "computermouse"
        case .switcher: "macwindow.on.rectangle"
        case .shortcuts: "keyboard"
        case .exclusions: "minus.circle"
        case .permissions: "lock.shield"
        case .about: "info.circle"
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: SettingsModel
    @State private var selection: SettingsPage = .general

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Image(nsImage: NSApplication.shared.applicationIconImage)
                        .resizable()
                        .frame(width: 32, height: 32)
                        .accessibilityHidden(true)
                    Text("DeskLilt").font(.headline)
                }
                .padding(.leading, 6)
                .padding(.vertical, 10)
                ForEach(SettingsPage.allCases, id: \.self) { page in
                    Button {
                        selection = page
                    } label: {
                        Label(page.rawValue, systemImage: page.icon)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.horizontal, 12)
                            .frame(height: 36)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(selection == page ? Color.white : Color.primary)
                    .background(selection == page ? Color.accentColor : Color.clear,
                                in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityAddTraits(selection == page ? .isSelected : [])
                }
                Spacer()
            }
            .padding(12)
            .frame(width: 170)
            .background(.regularMaterial)
            Divider()
            VStack(alignment: .leading, spacing: 0) {
                Text(selection.rawValue)
                    .font(.title2.bold())
                    .padding(.horizontal, 22)
                    .padding(.top, 20)
                    .accessibilityAddTraits(.isHeader)
                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .formStyle(.grouped)
                    .toggleStyle(.switch)
            }
            .background(Color(nsColor: .windowBackgroundColor))
        }
    }

    @ViewBuilder
    private var detail: some View {
        switch selection {
        case .general: GeneralSettingsView(model: model)
        case .appearance: AppearanceSettingsView(model: model)
        case .scroll: ScrollSettingsView(model: model)
        case .switcher: SwitcherSettingsView(model: model)
        case .shortcuts: ShortcutSettingsView(model: model)
        case .exclusions: ExclusionsView(excluded: model.binding(\.scroll.excludedBundleIDs))
        case .permissions: PermissionsView(model: model)
        case .about: AboutView()
        }
    }
}

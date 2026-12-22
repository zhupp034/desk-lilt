import Foundation

public enum MenuBarIconStyle: String, Codable, Equatable, Sendable, CaseIterable {
    case status
    case brand
    case mouse
    case window

    public var displayName: String {
        switch self {
        case .status: "运行状态"
        case .brand: "DeskLilt 图标"
        case .mouse: "鼠标"
        case .window: "窗口"
        }
    }
}

public struct AppAppearanceSettings: Codable, Equatable, Sendable {
    public var showDockIcon: Bool
    public var menuBarIconStyle: MenuBarIconStyle

    public static let `default` = AppAppearanceSettings()

    public init(showDockIcon: Bool = false, menuBarIconStyle: MenuBarIconStyle = .status) {
        self.showDockIcon = showDockIcon
        self.menuBarIconStyle = menuBarIconStyle
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let defaults = Self.default
        self.showDockIcon = try container.decodeIfPresent(Bool.self, forKey: .showDockIcon) ?? defaults.showDockIcon
        self.menuBarIconStyle = try container.decodeIfPresent(MenuBarIconStyle.self, forKey: .menuBarIconStyle)
            ?? defaults.menuBarIconStyle
    }
}

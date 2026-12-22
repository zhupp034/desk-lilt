import Foundation

public enum WindowSwitcherShortcut: String, Codable, Equatable, Sendable, CaseIterable {
    case commandTab
    case optionTab

    public var displayLabel: String {
        switch self {
        case .commandTab:
            return "⌘ + Tab"
        case .optionTab:
            return "⌥ + Tab"
        }
    }

    public var sameAppDisplayLabel: String {
        switch self {
        case .commandTab:
            return "⌘ + `"
        case .optionTab:
            return "⌥ + `"
        }
    }
}

public struct WindowSwitcherSettings: Codable, Equatable, Sendable {
    public var isEnabled: Bool
    public var shortcut: WindowSwitcherShortcut
    public var sameAppEnabled: Bool
    public var showMinimized: Bool

    public static let `default` = WindowSwitcherSettings()

    public init(
        isEnabled: Bool = true,
        shortcut: WindowSwitcherShortcut = .commandTab,
        sameAppEnabled: Bool = true,
        showMinimized: Bool = false
    ) {
        self.isEnabled = isEnabled
        self.shortcut = shortcut
        self.sameAppEnabled = sameAppEnabled
        self.showMinimized = showMinimized
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Self.default
        self.init(
            isEnabled: try c.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? d.isEnabled,
            shortcut: try c.decodeIfPresent(WindowSwitcherShortcut.self, forKey: .shortcut) ?? d.shortcut,
            sameAppEnabled: try c.decodeIfPresent(Bool.self, forKey: .sameAppEnabled) ?? d.sameAppEnabled,
            showMinimized: try c.decodeIfPresent(Bool.self, forKey: .showMinimized) ?? d.showMinimized
        )
    }
}

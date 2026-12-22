import Foundation

@MainActor
public final class AppSettingsStore {
    public static let defaultsKey = "io.github.zhupp034.desk-lilt.settings.v2"
    static let legacyKey = "io.github.zhupp034.mac-scroll-helper.settings.v1"

    private let defaults: UserDefaults
    private var current: AppSettings

    public var settings: AppSettings {
        get { current }
        set {
            var normalized = newValue
            normalized.normalize()
            guard normalized != current else { return }
            current = normalized
            save()
            onChange?(current)
        }
    }

    public var onChange: ((AppSettings) -> Void)?

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        let decoder = JSONDecoder()
        if let data = defaults.data(forKey: Self.defaultsKey),
           let decoded = try? decoder.decode(AppSettings.self, from: data) {
            current = decoded
        } else if let data = defaults.data(forKey: Self.legacyKey),
                  let legacy = try? decoder.decode(LegacySettings.self, from: data) {
            current = legacy.settings
            // Retain v1 for rollback. Preserve a damaged v2 value until the next intentional edit.
            if defaults.object(forKey: Self.defaultsKey) == nil { save() }
        } else {
            current = .default
        }
    }

    public func resetToDefaults() {
        var next = AppSettings.default
        next.scroll.excludedBundleIDs = current.scroll.excludedBundleIDs
        settings = next
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(current) else { return }
        defaults.set(data, forKey: Self.defaultsKey)
    }
}

// The original flat document had only scroll fields. Later v1 builds added
// windowSwitcher* keys alongside them, with a separate enable flag.
private struct LegacySettings: Decodable {
    let settings: AppSettings

    enum CodingKeys: CodingKey {
        case windowSwitcherEnabled, windowSwitcherShortcut, windowSwitcherSameAppEnabled, windowSwitcherShowMinimized
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = WindowSwitcherSettings.default
        let shortcut = try c.decodeIfPresent(String.self, forKey: .windowSwitcherShortcut)
        settings = AppSettings(
            scroll: try ScrollSettings(from: decoder),
            windowSwitcher: WindowSwitcherSettings(
                isEnabled: try c.decodeIfPresent(Bool.self, forKey: .windowSwitcherEnabled) ?? d.isEnabled,
                shortcut: shortcut.flatMap(WindowSwitcherShortcut.init(rawValue:)) ?? d.shortcut,
                sameAppEnabled: try c.decodeIfPresent(Bool.self, forKey: .windowSwitcherSameAppEnabled) ?? d.sameAppEnabled,
                showMinimized: try c.decodeIfPresent(Bool.self, forKey: .windowSwitcherShowMinimized) ?? d.showMinimized
            )
        )
    }
}

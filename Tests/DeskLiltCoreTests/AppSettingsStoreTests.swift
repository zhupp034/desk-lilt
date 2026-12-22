import Foundation
import Testing
@testable import DeskLiltCore

@Suite("AppSettingsStore")
@MainActor
struct AppSettingsStoreTests {
    private func makeIsolatedDefaults() -> (UserDefaults, String) {
        let suiteName = "io.github.zhupp034.desk-lilt.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        return (defaults, suiteName)
    }

    @Test("Persists and reloads settings across store instances")
    func persistsRoundTrip() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store1 = AppSettingsStore(defaults: defaults)
        var updated = store1.settings
        updated.scroll.reverseHorizontal = true
        updated.scroll.stepPixels = 64
        updated.scroll.durationSeconds = 0.35
        updated.scroll.speedBoost = 1.8
        updated.scroll.excludedBundleIDs = ["com.apple.Terminal", "com.utmapp.UTM"]
        updated.appearance.showDockIcon = true
        updated.appearance.menuBarIconStyle = .brand
        store1.settings = updated

        let store2 = AppSettingsStore(defaults: defaults)
        #expect(store2.settings == updated)
    }

    @Test("Normalizes out-of-range edits and notifies listener once with normalized values")
    func normalizesOnWrite() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = AppSettingsStore(defaults: defaults)
        var received: [AppSettings] = []
        store.onChange = { received.append($0) }

        var raw = store.settings
        raw.scroll.stepPixels = 500
        raw.scroll.durationSeconds = 5.0
        raw.scroll.speedBoost = 0.1
        store.settings = raw

        #expect(store.settings.scroll.stepPixels == 100.0)
        #expect(store.settings.scroll.durationSeconds == 0.60)
        #expect(store.settings.scroll.speedBoost == 1.0)
        #expect(received.count == 1)
        #expect(received.first == store.settings)
    }

    @Test("Falls back to default when stored data is corrupted")
    func corruptedDataFallsBackToDefault() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        defaults.set(Data("not-valid-json".utf8), forKey: AppSettingsStore.defaultsKey)
        let store = AppSettingsStore(defaults: defaults)
        #expect(store.settings == .default)
    }

    @Test("resetToDefaults restores tuning values while keeping excludedBundleIDs")
    func resetPreservesExcludedApps() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let store = AppSettingsStore(defaults: defaults)
        var custom = store.settings
        custom.windowSwitcher.isEnabled = false
        custom.scroll.stepPixels = 88
        custom.scroll.smoothScrolling = false
        custom.scroll.excludedBundleIDs = ["com.example.game"]
        custom.appearance.showDockIcon = true
        custom.appearance.menuBarIconStyle = .window
        store.settings = custom

        store.resetToDefaults()

        #expect(store.settings.windowSwitcher == .default)
        #expect(store.settings.scroll.stepPixels == ScrollSettings.default.stepPixels)
        #expect(store.settings.scroll.smoothScrolling == ScrollSettings.default.smoothScrolling)
        #expect(store.settings.scroll.excludedBundleIDs == ["com.example.game"])
        #expect(store.settings.appearance == .default)
    }

    @Test("Existing v2 settings without appearance fields receive icon defaults")
    func appearanceDefaultsForExistingV2() throws {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        var value = AppSettings.default
        value.scroll.stepPixels = 73
        value.windowSwitcher.showMinimized = true
        let encoded = try JSONEncoder().encode(value)
        var object = try #require(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        object.removeValue(forKey: "appearance")
        defaults.set(try JSONSerialization.data(withJSONObject: object), forKey: AppSettingsStore.defaultsKey)

        let store = AppSettingsStore(defaults: defaults)
        #expect(store.settings.scroll.stepPixels == 73)
        #expect(store.settings.windowSwitcher.showMinimized)
        #expect(store.settings.appearance == .default)
    }

    @Test("Persists window switcher settings and decodes legacy JSON payloads cleanly")
    func windowSwitcherSettingsPersistenceAndMigration() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        // Legacy payload without windowSwitcher* keys should decode with default switcher settings.
        let legacyJSON = """
        {
          "isEnabled": true,
          "reverseVertical": false,
          "reverseHorizontal": true,
          "smoothScrolling": true,
          "stepPixels": 50,
          "durationSeconds": 0.3,
          "speedBoost": 1.5,
          "excludedBundleIDs": ["com.apple.Terminal"]
        }
        """
        defaults.set(Data(legacyJSON.utf8), forKey: AppSettingsStore.legacyKey)

        let migratedStore = AppSettingsStore(defaults: defaults)
        #expect(defaults.data(forKey: AppSettingsStore.defaultsKey) != nil)
        #expect(defaults.data(forKey: AppSettingsStore.legacyKey) == Data(legacyJSON.utf8))
        #expect(migratedStore.settings.scroll.reverseVertical == false)
        #expect(migratedStore.settings.windowSwitcher.isEnabled == true)
        #expect(migratedStore.settings.windowSwitcher.shortcut == .commandTab)
        #expect(migratedStore.settings.windowSwitcher.sameAppEnabled == true)
        #expect(migratedStore.settings.windowSwitcher.showMinimized == false)

        var updated = migratedStore.settings
        updated.windowSwitcher.isEnabled = false
        updated.windowSwitcher.shortcut = .optionTab
        updated.windowSwitcher.sameAppEnabled = false
        updated.windowSwitcher.showMinimized = true
        migratedStore.settings = updated

        let reloaded = AppSettingsStore(defaults: defaults)
        #expect(reloaded.settings == updated)
    }

    @Test("Migrates flat switcher preferences independently from scroll preferences exactly once")
    func flatSwitcherMigration() throws {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let v1 = Data("""
        {
          "isEnabled": true,
          "stepPixels": 500,
          "excludedBundleIDs": ["com.example.Game"],
          "windowSwitcherEnabled": false,
          "windowSwitcherShortcut": "optionTab",
          "windowSwitcherSameAppEnabled": false,
          "windowSwitcherShowMinimized": true
        }
        """.utf8)
        defaults.set(v1, forKey: AppSettingsStore.legacyKey)
        let store = AppSettingsStore(defaults: defaults)
        #expect(store.settings.scroll.isEnabled)
        #expect(store.settings.scroll.stepPixels == 100)
        #expect(store.settings.scroll.excludedBundleIDs == ["com.example.Game"])
        #expect(store.settings.windowSwitcher == WindowSwitcherSettings(
            isEnabled: false, shortcut: .optionTab, sameAppEnabled: false, showMinimized: true
        ))
        let migrated = try #require(defaults.data(forKey: AppSettingsStore.defaultsKey))
        #expect(try JSONDecoder().decode(AppSettings.self, from: migrated) == store.settings)
        store.settings.windowSwitcher.isEnabled = true
        #expect(AppSettingsStore(defaults: defaults).settings == store.settings)
        #expect(defaults.data(forKey: AppSettingsStore.legacyKey) == v1)
    }

    @Test("Damaged v2 data uses the v1 backup without overwriting either value")
    func corruptV2() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let backup = Data(#"{"isEnabled":false,"windowSwitcherShortcut":"obsolete"}"#.utf8)
        let damaged = Data("not-json".utf8)
        defaults.set(backup, forKey: AppSettingsStore.legacyKey)
        defaults.set(damaged, forKey: AppSettingsStore.defaultsKey)
        let store = AppSettingsStore(defaults: defaults)
        #expect(!store.settings.scroll.isEnabled)
        #expect(store.settings.windowSwitcher.shortcut == .commandTab)
        #expect(defaults.data(forKey: AppSettingsStore.defaultsKey) == damaged)
        #expect(defaults.data(forKey: AppSettingsStore.legacyKey) == backup)
    }

    @Test("Corrupt v1 data never produces a migration record")
    func corruptV1() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(Data("not-json".utf8), forKey: AppSettingsStore.legacyKey)
        #expect(AppSettingsStore(defaults: defaults).settings == .default)
        #expect(defaults.data(forKey: AppSettingsStore.defaultsKey) == nil)
    }

    @Test("Nonfinite numbers do not prevent other edits from being saved")
    func nonfiniteNumbers() {
        let (defaults, suiteName) = makeIsolatedDefaults()
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = AppSettingsStore(defaults: defaults)
        var value = store.settings
        value.scroll.stepPixels = .nan
        value.scroll.speedBoost = .infinity
        value.windowSwitcher.showMinimized = true
        store.settings = value
        let reloaded = AppSettingsStore(defaults: defaults)
        #expect(reloaded.settings.scroll == .default)
        #expect(reloaded.settings.windowSwitcher.showMinimized)
    }
}

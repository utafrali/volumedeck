import XCTest
@testable import VolumeDeckCore

final class SettingsStoreTests: XCTestCase {
    private func makeDefaults() -> UserDefaults {
        UserDefaults(suiteName: UUID().uuidString)!
    }

    func test_defaultWhenMissing() {
        let store = SettingsStore(defaults: makeDefaults())
        XCTAssertEqual(store.setting(for: "x"), .default)
    }

    func test_roundTrip() {
        let defaults = makeDefaults()
        SettingsStore(defaults: defaults).set(AppSetting(volume: 0.3, muted: true), for: "x")
        let reread = SettingsStore(defaults: defaults)
        XCTAssertEqual(reread.setting(for: "x"), AppSetting(volume: 0.3, muted: true))
    }

    func test_settingDefaultRemovesEntry() {
        let store = SettingsStore(defaults: makeDefaults())
        store.set(AppSetting(volume: 0.3, muted: false), for: "x")
        store.set(.default, for: "x")
        XCTAssertTrue(store.allNonDefault().isEmpty)
    }
}

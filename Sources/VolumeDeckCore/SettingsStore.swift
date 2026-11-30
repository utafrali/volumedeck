import Foundation

public final class SettingsStore {
    private static let storageKey = "appSettings"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func setting(for key: String) -> AppSetting {
        allNonDefault()[key] ?? .default
    }

    public func set(_ setting: AppSetting, for key: String) {
        var all = allNonDefault()
        if setting.isDefault { all.removeValue(forKey: key) } else { all[key] = setting }
        if let data = try? JSONEncoder().encode(all) {
            defaults.set(data, forKey: Self.storageKey)
        }
    }

    public func allNonDefault() -> [String: AppSetting] {
        guard let data = defaults.data(forKey: Self.storageKey),
              let all = try? JSONDecoder().decode([String: AppSetting].self, from: data) else { return [:] }
        return all
    }
}

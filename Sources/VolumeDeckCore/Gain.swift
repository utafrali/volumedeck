import Foundation

public struct AppSetting: Codable, Equatable, Sendable {
    public var volume: Double     // 0...1
    public var muted: Bool
    public init(volume: Double, muted: Bool) {
        self.volume = volume
        self.muted = muted
    }
    public static let `default` = AppSetting(volume: 1, muted: false)
    public var isDefault: Bool { volume >= 0.995 && !muted }
}

public func gain(forSlider v: Double) -> Float {
    let clamped = min(max(v, 0), 1)
    return Float(clamped * clamped)
}

public func effectiveGain(_ setting: AppSetting, muteAll: Bool) -> Float {
    muteAll || setting.muted ? 0 : gain(forSlider: setting.volume)
}

/// An app's level follows the system volume: it rises by as much as the system volume is above `anchor` (the system
/// volume when the app was adjusted) and returns to its own level, `base`, below it.
public func followedVolume(base: Double, anchor: Double, system: Double) -> Double {
    snappedVolume(base + max(0, system - anchor))
}

/// Clamps a slider value to 0…1; 97% and above snaps to 100% so no needless tap stays behind.
public func snappedVolume(_ v: Double) -> Double {
    let clamped = min(max(v, 0), 1)
    return clamped >= 0.97 ? 1 : clamped
}

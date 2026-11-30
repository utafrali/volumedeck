import AppKit
import Combine
import Foundation
import os
import ServiceManagement

public struct AppRow: Identifiable, Equatable {
    public let id: String            // group key
    public let name: String
    public let bundleURL: URL?
    public let isPlaying: Bool
    public let stoppedAt: Date?      // set only on "Recent" rows
    public var setting: AppSetting

    public init(id: String, name: String, bundleURL: URL?, isPlaying: Bool, stoppedAt: Date?, setting: AppSetting) {
        self.id = id
        self.name = name
        self.bundleURL = bundleURL
        self.isPlaying = isPlaying
        self.stoppedAt = stoppedAt
        self.setting = setting
    }
}

public struct RowSections: Equatable {
    public var playing: [AppRow]
    public var recent: [AppRow]
    public var adjusted: [AppRow]

    public init(playing: [AppRow], recent: [AppRow], adjusted: [AppRow]) {
        self.playing = playing
        self.recent = recent
        self.adjusted = adjusted
    }
}

public func buildSections(groups: [AppGroup], recent: [RecentEntry],
                          settings: [String: AppSetting], knownOwners: [String: OwnerInfo]) -> RowSections {
    let groupByKey = Dictionary(groups.map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })

    func row(_ key: String, isPlaying: Bool, stoppedAt: Date? = nil) -> AppRow {
        let group = groupByKey[key]
        let owner = knownOwners[key]
        return AppRow(id: key,
                      name: group?.name ?? owner?.name ?? key,
                      bundleURL: group?.bundleURL ?? owner?.bundleURL,
                      isPlaying: isPlaying,
                      stoppedAt: stoppedAt,
                      setting: settings[key] ?? .default)
    }

    let playingRows = groups.filter(\.isPlaying).map { row($0.key, isPlaying: true) }
    let playingKeys = Set(playingRows.map(\.id))

    let recentRows = recent.filter { !playingKeys.contains($0.key) }
        .map { row($0.key, isPlaying: false, stoppedAt: $0.stoppedAt) }
    let shown = playingKeys.union(recentRows.map(\.id))

    let adjustedRows = settings.filter { !$0.value.isDefault && !shown.contains($0.key) }
        .map { row($0.key, isPlaying: false) }
        .sorted {
            let order = $0.name.localizedCaseInsensitiveCompare($1.name)
            return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
        }

    return RowSections(playing: playingRows, recent: recentRows, adjusted: adjustedRows)
}

@MainActor
public final class AppModel: ObservableObject {
    @Published public private(set) var sections = RowSections(playing: [], recent: [], adjusted: [])
    /// System volume (0…1); nil: the output device has no volume control.
    @Published public private(set) var systemVolume: Double?
    @Published public private(set) var systemMuted = false
    /// The tap behind "Mute all": also mutes outputs without a volume control and survives device changes.
    @Published private var tapMuteAll = false
    @Published public private(set) var needsPermissionHint = false
    @Published public private(set) var lastError: String?
    @Published public var launchAtLogin: Bool {
        didSet {
            guard launchAtLogin != oldValue, !revertingLaunchAtLogin else { return }
            updateLaunchAtLogin()
        }
    }

    /// nil = system language. Stored in UserDefaults under "language".
    @Published public var languageChoice: String? {
        didSet {
            guard languageChoice != oldValue else { return }
            if let languageChoice {
                UserDefaults.standard.set(languageChoice, forKey: Self.languageKey)
            } else {
                UserDefaults.standard.removeObject(forKey: Self.languageKey)
            }
            rebuildSections()
        }
    }

    public var strings: Strings {
        Strings(AppLanguage.resolve(stored: languageChoice, preferred: Locale.preferredLanguages))
    }

    private static let languageKey = "language"
    static let systemSoundsKey = "proc:systemsoundserverd"

    public var iconState: MenuBarIconState {
        MenuBarIconState(volume: systemVolume, muted: muteAll, playing: !sections.playing.isEmpty)
    }

    private let monitor = ProcessMonitor()
    private let resolver = AppResolver()
    private let store = SettingsStore()
    private let engine = VolumeEngine()
    private let volumeWatcher = SystemVolumeWatcher()
    /// System volume at the moment the app was adjusted (see `followedVolume`).
    private var anchors: [String: Double] = [:]
    private var tracker = RecentTracker()
    private var groups: [AppGroup] = []
    private var knownOwners: [String: OwnerInfo] = [:]
    private var timer: Timer?
    private var revertingLaunchAtLogin = false
    private var permissionProven = false
    private var silentStreak: [String: Int] = [:]
    /// The engine reported an error in the last apply while permission was unproven (a denial may have failed the setup).
    private var engineFailedUnproven = false
    private let log = Logger(subsystem: "app.volumedeck.VolumeDeck", category: "model")

    public init() {
        launchAtLogin = SMAppService.mainApp.status == .enabled
        languageChoice = UserDefaults.standard.string(forKey: Self.languageKey)
    }

    public func start() {
        engine.onError = { [weak self] message in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.lastError = message
                if !self.permissionProven {
                    self.engineFailedUnproven = true
                    self.needsPermissionHint = true
                }
            }
        }
        monitor.onChange = { [weak self] in
            DispatchQueue.main.async { self?.refresh() }
        }
        monitor.start()
        volumeWatcher.onChange = { [weak self] in MainActor.assumeIsolated { self?.systemVolumeChanged() } }
        volumeWatcher.onEvent = { [weak self] event in MainActor.assumeIsolated { self?.systemVolumeRaised(event) } }
        volumeWatcher.onDeviceChange = { [weak self] in MainActor.assumeIsolated { self?.outputDeviceChanged() } }
        volumeWatcher.start()
        systemVolume = volumeWatcher.volume.map(Double.init)
        systemMuted = volumeWatcher.muted
        timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.performRefresh(timerTick: true) }
        }
        refresh()
    }

    public func refresh() { performRefresh(timerTick: false) }

    /// One mute state: the keyboard mute and "Mute all" show the same thing and clear each other.
    public var muteAll: Bool {
        get { tapMuteAll || systemMuted }
        set {
            tapMuteAll = newValue
            volumeWatcher.setMuted(newValue)
            refresh()
        }
    }

    public func setSystemVolume(_ volume: Double) {
        systemVolume = volume
        volumeWatcher.setVolume(Float(volume))
    }

    public func setVolume(_ volume: Double, for key: String) {
        anchors[key] = systemVolume
        store.set(AppSetting(volume: snappedVolume(volume), muted: false), for: key)
        applyCached()
    }

    public func toggleMute(for key: String) {
        var setting = store.setting(for: key)
        setting.muted.toggle()
        store.set(setting, for: key)
        applyCached()
    }

    public func shutdown() {
        timer?.invalidate()
        timer = nil
        if tapMuteAll { volumeWatcher.setMuted(false) }   // do not leave the system muted after quitting
        monitor.stop()
        volumeWatcher.stop()
        engine.stopAll()
    }

    // MARK: - Internal

    private func systemVolumeChanged() {
        systemVolume = volumeWatcher.volume.map(Double.init)
        systemMuted = volumeWatcher.muted
        log.info("system volume=\(self.systemVolume ?? -1, privacy: .public) muted=\(self.systemMuted, privacy: .public) step=\(self.iconState.step, privacy: .public)")
        applyCached()
    }

    /// The new device has a different volume; shift the anchors by the same amount so app levels do not jump.
    private func outputDeviceChanged() {
        let newVolume = volumeWatcher.volume.map(Double.init)
        if let old = systemVolume, let new = newVolume {
            anchors = anchors.mapValues { $0 + (new - old) }
        } else {
            anchors.removeAll()
        }
        systemVolumeChanged()
    }

    /// Volume was raised from the keyboard (or Control Center): "Mute all" is cleared. When the system volume reaches its
    /// maximum, muted apps open too; each further press there raises turned-down apps by one step (1/16).
    private func systemVolumeRaised(_ event: VolumeRaiseDetector.Event) {
        tapMuteAll = false
        let atMax = event == .raisedAtMax || (event == .raised && (systemVolume ?? 0) >= 0.999)
        if atMax {
            for (key, setting) in followedSettings() {
                let volume = event == .raisedAtMax && !setting.muted
                    ? snappedVolume(setting.volume + 1.0 / 16) : setting.volume
                guard event == .raisedAtMax || setting.muted else { continue }
                store.set(AppSetting(volume: volume, muted: false), for: key)
                anchors[key] = systemVolume
            }
        }
        applyCached()
    }

    /// Saved settings at their current levels, following the system volume.
    private func followedSettings() -> [String: AppSetting] {
        let settings = store.allNonDefault()
        guard let systemVolume else { return settings }
        anchors = anchors.filter { settings[$0.key] != nil }
        return Dictionary(uniqueKeysWithValues: settings.map { key, setting in
            let anchor = anchors[key] ?? systemVolume
            anchors[key] = anchor
            return (key, AppSetting(volume: followedVolume(base: setting.volume, anchor: anchor, system: systemVolume),
                                    muted: setting.muted))
        })
    }

    private func performRefresh(timerTick: Bool) {
        groups = groupProcesses(monitor.snapshot(), resolver: resolver)
        for group in groups {
            knownOwners[group.key] = OwnerInfo(key: group.key, name: group.name, bundleURL: group.bundleURL)
        }
        let now = Date()
        tracker.update(playingKeys: Set(groups.filter(\.isPlaying).map(\.key)), now: now)
        resolveNamesOfSavedApps()
        applyCached()
        updatePermissionHint(countTick: timerTick)
        if timerTick { logPeaks() }
    }

    /// Verification helper: peak value per app session.
    private func logPeaks() {
        let playing = Set(groups.filter(\.isPlaying).map(\.key))
        for key in engine.activeSessionKeys.sorted() where key != VolumeEngine.globalKey {
            let peak = engine.inputPeak(for: key) ?? 0
            log.info("peak key=\(key, privacy: .public) value=\(peak, privacy: .public) playing=\(playing.contains(key), privacy: .public)")
        }
    }

    /// Updates the engine and the sections from the last computed groups (does not re-read the process list).
    private func applyCached() {
        let settings = followedSettings()
        lastError = nil
        engineFailedUnproven = false
        engine.apply(groups: groups, settings: settings, muteAll: tapMuteAll)
        rebuildSections(settings: settings)
    }

    private func rebuildSections(settings: [String: AppSetting]? = nil) {
        let built = buildSections(groups: groups, recent: tracker.recent(now: Date()),
                                  settings: settings ?? followedSettings(), knownOwners: knownOwners)
        let systemSounds = strings.text(.systemSounds)
        func localized(_ rows: [AppRow]) -> [AppRow] {
            rows.map { row in
                guard row.id == Self.systemSoundsKey else { return row }
                return AppRow(id: row.id, name: systemSounds, bundleURL: row.bundleURL,
                              isPlaying: row.isPlaying, stoppedAt: row.stoppedAt, setting: row.setting)
            }
        }
        sections = RowSections(playing: localized(built.playing), recent: localized(built.recent),
                               adjusted: localized(built.adjusted))
    }

    /// Finds the name and location of saved apps that have no group right now.
    private func resolveNamesOfSavedApps() {
        let present = Set(groups.map(\.key))
        for key in store.allNonDefault().keys where !present.contains(key) && knownOwners[key] == nil {
            guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: key) else { continue }
            let name = FileManager.default.displayName(atPath: url.path)
            knownOwners[key] = OwnerInfo(key: key, name: name, bundleURL: url)
        }
    }

    private func updatePermissionHint(countTick: Bool) {
        if permissionProven { return }
        let playing = Set(groups.filter(\.isPlaying).map(\.key))
        var silent: Set<String> = []
        for key in engine.activeSessionKeys where key != VolumeEngine.globalKey {
            if (engine.inputPeak(for: key) ?? 0) > 0 {
                permissionProven = true
                silentStreak.removeAll()
                needsPermissionHint = false
                return
            }
            if playing.contains(key) { silent.insert(key) }
        }
        silentStreak = silentStreak.filter { silent.contains($0.key) }
        if countTick { for key in silent { silentStreak[key, default: 0] += 1 } }
        needsPermissionHint = engineFailedUnproven || silentStreak.values.contains { $0 >= 2 }
    }

    private func updateLaunchAtLogin() {
        do {
            if launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            lastError = "Could not change the launch-at-login setting: \(error.localizedDescription)"
            revertingLaunchAtLogin = true
            launchAtLogin = SMAppService.mainApp.status == .enabled
            revertingLaunchAtLogin = false
        }
    }
}

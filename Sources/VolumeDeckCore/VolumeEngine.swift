import CoreAudio
import Foundation
import os

public struct AppSessionSpec: Equatable {
    public let processIDs: [AudioObjectID]
    public let gain: Float
    public let isPlaying: Bool
    public init(processIDs: [AudioObjectID], gain: Float, isPlaying: Bool) {
        self.processIDs = processIDs
        self.gain = gain
        self.isPlaying = isPlaying
    }
}

public struct SessionPlan: Equatable {
    public var perApp: [String: AppSessionSpec]
    public var global: Bool
    public init(perApp: [String: AppSessionSpec], global: Bool) {
        self.perApp = perApp
        self.global = global
    }
}

/// One session for every group that has processes and a non-default setting, even while the app is silent.
public func planSessions(groups: [AppGroup], settings: [String: AppSetting], muteAll: Bool) -> SessionPlan {
    var perApp: [String: AppSessionSpec] = [:]
    for group in groups where !group.processObjectIDs.isEmpty {
        guard let setting = settings[group.key], !setting.isDefault else { continue }
        perApp[group.key] = AppSessionSpec(processIDs: group.processObjectIDs,
                                           gain: effectiveGain(setting, muteAll: muteAll),
                                           isPlaying: group.isPlaying)
    }
    return SessionPlan(perApp: perApp, global: muteAll)
}

/// Whether an app session's IO should run: while it plays, or if it played within the last 10 s.
/// (Stopped IO lets the Mac idle-sleep, which coreaudiod would otherwise prevent; the tap keeps muting.)
public func shouldRunIO(isPlaying: Bool, lastPlayingAt: Date?, now: Date) -> Bool {
    if isPlaying { return true }
    guard let lastPlayingAt else { return false }
    return now.timeIntervalSince(lastPlayingAt) < 10
}

/// A session is not torn down as soon as its app returns to the default, so dragging through 100% does not cut the sound.
public func shouldLinger(since: Date, now: Date) -> Bool { now.timeIntervalSince(since) < 5 }

/// A device-bound tap misses processes that also play on a device other than `device`.
public func playsOnlyOn(_ device: AudioObjectID, processDevices: [[AudioObjectID]]) -> Bool {
    processDevices.allSatisfy { $0.allSatisfy { $0 == device } }
}

/// Reconciles the plan with the tap sessions. Main thread only.
public final class VolumeEngine {
    public static let globalKey = "*"

    public var onError: ((String) -> Void)?

    private let log = Logger(subsystem: "app.volumedeck.VolumeDeck", category: "engine")
    private var sessions: [String: TapSession] = [:]
    private var lastInputs: (groups: [AppGroup], settings: [String: AppSetting], muteAll: Bool)?
    private var removeDefaultDeviceListener: (() -> Void)?
    private var removeSampleRateListener: (() -> Void)?
    private var sampleRateDevice: AudioObjectID?
    private var lastPlayingAt: [String: Date] = [:]
    private var defaultSince: [String: Date] = [:]

    public init() {}

    deinit {
        removeDefaultDeviceListener?()
        removeSampleRateListener?()
        sessions.values.forEach { $0.stop() }
    }

    public var activeSessionKeys: Set<String> { Set(sessions.keys) }

    public func inputPeak(for key: String) -> Float? { sessions[key]?.lastInputPeak }

    public func stopAll() {
        lastInputs = nil
        lastPlayingAt.removeAll()
        defaultSince.removeAll()
        stopSessions()
    }

    /// Main thread, idempotent.
    public func apply(groups: [AppGroup], settings: [String: AppSetting], muteAll: Bool) {
        lastInputs = (groups, settings, muteAll)
        installListeners()

        let now = Date()
        var plan = planSessions(groups: groups, settings: settings, muteAll: muteAll)
        addLingering(to: &plan, groups: groups, muteAll: muteAll, now: now)
        lastPlayingAt = lastPlayingAt.filter { plan.perApp[$0.key] != nil }
        var desired: [String: (target: TapTarget, gain: Float, run: Bool)] = [:]
        for (key, spec) in plan.perApp {
            if spec.isPlaying { lastPlayingAt[key] = now }
            let run = shouldRunIO(isPlaying: spec.isPlaying, lastPlayingAt: lastPlayingAt[key], now: now)
            desired[key] = (.processes(spec.processIDs), spec.gain, run)
        }
        // The global session always runs.
        if plan.global { desired[Self.globalKey] = (.everything, 0, true) }

        // Sessions that are no longer wanted.
        for key in sessions.keys where desired[key] == nil { stopSession(key) }
        guard !desired.isEmpty else { return }

        guard let device = caDefaultOutputDeviceID(), let uid = caDeviceUID(device) else {
            stopSessions()   // Sessions bound to the old device are invalid.
            report("Default output device not found; volume control disabled.")
            return
        }
        func deviceBound(_ target: TapTarget) -> Bool {
            guard case .processes(let ids) = target else { return false }
            return playsOnlyOn(device, processDevices: ids.map {
                caObjectIDs($0, kAudioProcessPropertyDevices, scope: kAudioObjectPropertyScopeOutput)
            })
        }
        // Sessions still bound to another device are rebuilt.
        for (key, session) in sessions where session.outputDeviceUID != uid { stopSession(key) }

        for (key, want) in desired.sorted(by: { $0.key < $1.key }) {
            let bound = deviceBound(want.target)
            func make() -> TapSession? {
                makeSession(key: key, target: want.target, uid: uid, deviceBound: bound, gain: want.gain, run: want.run)
            }
            guard let existing = sessions[key] else {
                if let session = make() { sessions[key] = session }
                continue
            }
            var rebuild = existing.deviceBound != bound
            if !rebuild, existing.target != want.target, case .processes(let ids) = want.target {
                do {
                    try existing.updateProcesses(ids)
                } catch {
                    log.error("process update failed (\(key, privacy: .public)): \(String(describing: error), privacy: .public); rebuilding")
                    rebuild = true
                }
            }
            // New session first, then stop the old one, so a muted app does not leak sound.
            if rebuild, let replacement = make() {
                sessions[key] = replacement
                existing.stop()
                continue
            }
            existing.setGain(want.gain)
            existing.setRunning(want.run)
        }
    }

    // MARK: - Sessions

    /// Keeps the sessions of apps that just returned to the default in the plan for a short while, at full gain.
    private func addLingering(to plan: inout SessionPlan, groups: [AppGroup], muteAll: Bool, now: Date) {
        for key in plan.perApp.keys { defaultSince.removeValue(forKey: key) }
        defaultSince = defaultSince.filter { sessions[$0.key] != nil }
        for group in groups where !group.processObjectIDs.isEmpty && plan.perApp[group.key] == nil && sessions[group.key] != nil {
            let since = defaultSince[group.key] ?? now
            defaultSince[group.key] = since
            guard shouldLinger(since: since, now: now) else { continue }
            plan.perApp[group.key] = AppSessionSpec(processIDs: group.processObjectIDs,
                                                    gain: effectiveGain(.default, muteAll: muteAll),
                                                    isPlaying: group.isPlaying)
        }
    }

    private func makeSession(key: String, target: TapTarget, uid: String, deviceBound: Bool, gain: Float,
                             run: Bool) -> TapSession? {
        do {
            let session = try TapSession(target: target, outputDeviceUID: uid, deviceBound: deviceBound,
                                         initialGain: gain, startRunning: run)
            log.info("session added: \(key, privacy: .public)")
            return session
        } catch {
            report("\(key): \(String(describing: error))")
            return nil
        }
    }

    private func stopSession(_ key: String) {
        guard let session = sessions.removeValue(forKey: key) else { return }
        session.stop()
        log.info("session removed: \(key, privacy: .public)")
    }

    private func stopSessions() {
        for key in Array(sessions.keys) { stopSession(key) }
    }

    private func report(_ message: String) {
        log.error("\(message, privacy: .public)")
        onError?(message)
    }

    // MARK: - Device listeners

    private func installListeners() {
        if removeDefaultDeviceListener == nil {
            removeDefaultDeviceListener = caListen(AudioObjectID(kAudioObjectSystemObject),
                                                   kAudioHardwarePropertyDefaultOutputDevice) { [weak self] in
                self?.deviceChanged()
            }
        }
        moveSampleRateListener()
    }

    /// Moves the sample rate listener to the current default output device.
    private func moveSampleRateListener() {
        let device = caDefaultOutputDeviceID()
        guard device != sampleRateDevice || removeSampleRateListener == nil else { return }
        removeSampleRateListener?()
        removeSampleRateListener = nil
        sampleRateDevice = device
        guard let device else { return }
        removeSampleRateListener = caListen(device, kAudioDevicePropertyNominalSampleRate) { [weak self] in
            self?.deviceChanged()
        }
    }

    /// The output device or sample rate changed: stop every session and rebuild from the last inputs.
    private func deviceChanged() {
        moveSampleRateListener()
        guard let inputs = lastInputs else { return }
        log.info("output device/sample rate changed; rebuilding sessions")
        stopSessions()
        apply(groups: inputs.groups, settings: inputs.settings, muteAll: inputs.muteAll)
    }
}

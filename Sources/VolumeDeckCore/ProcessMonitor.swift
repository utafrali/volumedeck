import CoreAudio
import Foundation

public struct AudioProcessInfo: Equatable, Sendable {
    public let objectID: AudioObjectID
    public let pid: pid_t
    public let bundleID: String          // may be empty
    public let isRunningOutput: Bool
    public init(objectID: AudioObjectID, pid: pid_t, bundleID: String, isRunningOutput: Bool) {
        self.objectID = objectID
        self.pid = pid
        self.bundleID = bundleID
        self.isRunningOutput = isRunningOutput
    }
}

public final class ProcessMonitor {
    public var onChange: (() -> Void)?

    private let system = AudioObjectID(kAudioObjectSystemObject)
    private var removeListListener: (() -> Void)?
    private var processListeners: [AudioObjectID: () -> Void] = [:]

    public init() {}

    public func start() {
        guard removeListListener == nil else { return }
        removeListListener = caListen(system, kAudioHardwarePropertyProcessObjectList) { [weak self] in
            self?.syncProcessListeners()
            self?.onChange?()
        }
        syncProcessListeners()
    }

    public func stop() {
        removeListListener?()
        removeListListener = nil
        processListeners.values.forEach { $0() }
        processListeners.removeAll()
    }

    public func snapshot() -> [AudioProcessInfo] {
        let myPID = getpid()
        return caObjectIDs(system, kAudioHardwarePropertyProcessObjectList).compactMap { object in
            guard let pid = caPID(object), pid != myPID else { return nil }
            return AudioProcessInfo(
                objectID: object,
                pid: pid,
                bundleID: caString(object, kAudioProcessPropertyBundleID) ?? "",
                isRunningOutput: (caUInt32(object, kAudioProcessPropertyIsRunningOutput) ?? 0) != 0
            )
        }
    }

    private func syncProcessListeners() {
        let current = Set(caObjectIDs(system, kAudioHardwarePropertyProcessObjectList))
        for gone in processListeners.keys where !current.contains(gone) {
            processListeners.removeValue(forKey: gone)?()
        }
        for object in current where processListeners[object] == nil {
            processListeners[object] = caListen(object, kAudioProcessPropertyIsRunning) { [weak self] in
                self?.onChange?()
            }
        }
    }

    deinit { stop() }
}

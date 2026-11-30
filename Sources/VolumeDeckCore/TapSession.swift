import CoreAudio
import Foundation
import os

public enum TapTarget: Equatable {
    case processes([AudioObjectID])
    case everything
}

public struct TapError: Error, CustomStringConvertible {
    public let step: String
    public let status: OSStatus

    public init(step: String, status: OSStatus) {
        self.step = step
        self.status = status
    }

    public var description: String {
        let code = UInt32(bitPattern: status)
        let bytes = [24, 16, 8, 0].map { UInt8((code >> UInt32($0)) & 0xFF) }
        let printable = bytes.allSatisfy { $0 >= 0x20 && $0 < 0x7F }
        let fourCC = printable ? " '\(String(decoding: bytes, as: UTF8.self))'" : ""
        return "\(step) failed (OSStatus \(status)\(fourCC))"
    }
}

func isStereoFloat32(_ format: AudioStreamBasicDescription) -> Bool {
    format.mFormatID == kAudioFormatLinearPCM && format.mFormatFlags & kAudioFormatFlagIsFloat != 0
        && format.mBitsPerChannel == 32 && format.mChannelsPerFrame == 2
}

/// Captures the audio of a set of processes (or of everything) with a tap, mutes the original output and
/// plays it back on the `outputDeviceUID` device with a gain.
public final class TapSession {
    public private(set) var target: TapTarget
    public let outputDeviceUID: String
    /// Requested tap kind. true: only audio played on the output device (same clock, ~22 ms, no resampling).
    /// false: the process's audio on every device (separate clock, ~66 ms).
    public let deviceBound: Bool

    private static let log = Logger(subsystem: "app.volumedeck.VolumeDeck", category: "engine")

    private var tapDescription: CATapDescription
    /// [0] target gain, [1] current gain, [2] highest peak seen during the session.
    /// The IO block captures only these pointers; they are freed AFTER the IOProc is destroyed.
    private let state: UnsafeMutablePointer<Float>

    private var tapID = AudioObjectID(kAudioObjectUnknown)
    private var aggregateID = AudioObjectID(kAudioObjectUnknown)
    private var ioProcID: AudioDeviceIOProcID?
    private var stopped = false
    private let startRunning: Bool
    /// Whether IO (AudioDeviceStart) is running. The tap and the aggregate device stay in place while IO is stopped.
    public private(set) var isRunning = false
    private var finalPeak: Float = 0
    private var logLabel: String

    public init(target: TapTarget, outputDeviceUID: String, deviceBound: Bool, initialGain: Float,
                startRunning: Bool) throws {
        self.target = target
        self.outputDeviceUID = outputDeviceUID
        self.deviceBound = deviceBound
        self.startRunning = startRunning

        // 1) Tap description.
        switch target {
        case .processes(let ids): logLabel = "processes(\(ids.count))"
        case .everything: logLabel = "everything"
        }
        tapDescription = Self.makeDescription(target, deviceUID: deviceBound ? outputDeviceUID : nil)

        state = UnsafeMutablePointer<Float>.allocate(capacity: 3)
        state.initialize(repeating: 0, count: 3)
        state[0] = initialGain
        state[1] = initialGain
        // All stored properties are set from here on: on failure `stop()` undoes what was created.

        do {
            try setUp()
        } catch {
            stop()
            throw error
        }
    }

    deinit {
        stop()
    }

    private static func makeDescription(_ target: TapTarget, deviceUID: String?) -> CATapDescription {
        let description: CATapDescription
        switch target {
        case .processes(let ids):
            description = deviceUID.map { CATapDescription(processes: ids, deviceUID: $0, stream: 0) }
                ?? CATapDescription(stereoMixdownOfProcesses: ids)
        case .everything:
            description = CATapDescription(stereoGlobalTapButExcludeProcesses: [])
        }
        description.uuid = UUID()
        description.muteBehavior = .muted
        description.isPrivate = true
        return description
    }

    /// Creates the tap and reads its format.
    private func createTap() throws -> AudioStreamBasicDescription {
        var newTap = AudioObjectID(kAudioObjectUnknown)
        try check("AudioHardwareCreateProcessTap", AudioHardwareCreateProcessTap(tapDescription, &newTap))
        tapID = newTap
        var format = AudioStreamBasicDescription()
        var formatSize = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        var formatAddress = caAddress(kAudioTapPropertyFormat)
        try check("kAudioTapPropertyFormat read",
                  AudioObjectGetPropertyData(tapID, &formatAddress, 0, nil, &formatSize, &format))
        return format
    }

    private func setUp() throws {
        // 2) Tap and format. A device-bound tap has the device's format; fall back to the mixdown unless it is stereo Float32.
        var sameClock = deviceBound && target != .everything
        var format: AudioStreamBasicDescription
        do {
            format = try createTap()
            if sameClock && !isStereoFloat32(format) {
                throw TapError(step: "device tap format", status: OSStatus(kAudioHardwareUnsupportedOperationError))
            }
        } catch {
            guard sameClock else { throw error }
            Self.log.info("device tap unavailable, using mixdown: \(String(describing: error), privacy: .public)")
            if tapID != kAudioObjectUnknown { AudioHardwareDestroyProcessTap(tapID) }
            tapID = AudioObjectID(kAudioObjectUnknown)
            sameClock = false
            tapDescription = Self.makeDescription(target, deviceUID: nil)
            format = try createTap()
        }
        let channels = Int(format.mChannelsPerFrame)
        guard channels > 0 else {
            throw TapError(step: "tap format (0 channels)", status: OSStatus(kAudioHardwareUnsupportedOperationError))
        }
        let nonInterleaved = format.mFormatFlags & kAudioFormatFlagIsNonInterleaved != 0
        let tapBufferCount = nonInterleaved ? channels : 1

        // 4) Aggregate device: output device + tap.
        let description: [String: Any] = [
            kAudioAggregateDeviceNameKey: "VolumeDeck",
            kAudioAggregateDeviceUIDKey: UUID().uuidString,
            kAudioAggregateDeviceMainSubDeviceKey: outputDeviceUID,
            kAudioAggregateDeviceIsPrivateKey: true,
            kAudioAggregateDeviceIsStackedKey: false,
            // With true, AudioDeviceStart may wait for the first audio (and block the main thread); with false IO starts at once.
            kAudioAggregateDeviceTapAutoStartKey: false,
            kAudioAggregateDeviceSubDeviceListKey: [[kAudioSubDeviceUIDKey: outputDeviceUID]],
            kAudioAggregateDeviceTapListKey: [[
                // Needless on the same clock (it resamples); on a separate clock, turning it off makes the audio drift.
                kAudioSubTapDriftCompensationKey: !sameClock,
                kAudioSubTapUIDKey: tapDescription.uuid.uuidString,
            ]],
        ]
        var newAggregate = AudioObjectID(kAudioObjectUnknown)
        try check("AudioHardwareCreateAggregateDevice",
                  AudioHardwareCreateAggregateDevice(description as CFDictionary, &newAggregate))
        aggregateID = newAggregate

        // 5) IOProc: captures only preallocated pointers and value types (no self).
        let targetGain = state
        let currentGain = state + 1
        let peak = state + 2
        let block: AudioDeviceIOBlock = { _, inInputData, _, outOutputData, _ in
            let input = UnsafeMutableAudioBufferListPointer(UnsafeMutablePointer(mutating: inInputData))
            let output = UnsafeMutableAudioBufferListPointer(outOutputData)
            let end = targetGain.pointee
            let bufferPeak = TapRenderer.render(input: input, tapBufferCount: tapBufferCount, output: output,
                                                startGain: currentGain.pointee, endGain: end)
            currentGain.pointee = end
            if bufferPeak > peak.pointee { peak.pointee = bufferPeak }
        }
        var newProc: AudioDeviceIOProcID?
        try check("AudioDeviceCreateIOProcIDWithBlock",
                  AudioDeviceCreateIOProcIDWithBlock(&newProc, aggregateID, nil, block))   // nil: real-time IO thread
        // With a nil IOProc, AudioDeviceStart runs the hardware without one: the app would be muted but never played back.
        guard let newProc else {
            throw TapError(step: "AudioDeviceCreateIOProcIDWithBlock (nil proc)",
                           status: OSStatus(kAudioHardwareUnspecifiedError))
        }
        ioProcID = newProc

        logLabel += " tap=\(channels)ch@\(format.mSampleRate)Hz \(nonInterleaved ? "non-interleaved" : "interleaved")"
            + " tapBuffers=\(tapBufferCount) sameClock=\(sameClock)"
            + " input/output buffers=\(Self.bufferCount(aggregateID, kAudioObjectPropertyScopeInput))"
            + "/\(Self.bufferCount(aggregateID, kAudioObjectPropertyScopeOutput))"

        // 6) Start, only if requested; the tap keeps muting while IO is stopped.
        if startRunning {
            try check("AudioDeviceStart", AudioDeviceStart(aggregateID, newProc))
            isRunning = true
        }
        Self.log.info("session started: \(self.logLabel, privacy: .public) output=\(self.outputDeviceUID, privacy: .public) running=\(self.isRunning, privacy: .public)")
    }

    /// Starts or stops IO (idempotent). On error it logs and keeps the state. Main thread only.
    public func setRunning(_ running: Bool) {
        guard !stopped, running != isRunning, let ioProcID else { return }
        if running {
            // Do not ramp over a gain change made while stopped. Writing is safe because IO is stopped.
            state[1] = state[0]
            let status = AudioDeviceStart(aggregateID, ioProcID)
            guard status == noErr else {
                Self.log.error("\(TapError(step: "AudioDeviceStart", status: status).description, privacy: .public): \(self.logLabel, privacy: .public)")
                return
            }
            isRunning = true
            Self.log.info("io started: \(self.logLabel, privacy: .public)")
        } else {
            let status = AudioDeviceStop(aggregateID, ioProcID)
            guard status == noErr else {
                Self.log.error("\(TapError(step: "AudioDeviceStop", status: status).description, privacy: .public): \(self.logLabel, privacy: .public)")
                return
            }
            isRunning = false
            Self.log.info("io stopped: \(self.logLabel, privacy: .public)")
        }
    }

    /// May be called from any thread, but not concurrently with `stop()`.
    public func setGain(_ gain: Float) {
        guard !stopped else { return }
        state[0] = gain
    }

    /// Only for a `.processes` target; changes the tap's process list in place.
    public func updateProcesses(_ ids: [AudioObjectID]) throws {
        guard !stopped, case .processes(let old) = target else {
            throw TapError(step: "updateProcesses (target is not a process list, or session stopped)",
                           status: OSStatus(kAudioHardwareIllegalOperationError))
        }
        guard ids != old else { return }
        tapDescription.processes = ids
        var address = caAddress(kAudioTapPropertyDescription)
        var reference = Unmanaged.passUnretained(tapDescription)
        let status = AudioObjectSetPropertyData(tapID, &address, 0, nil,
                                                UInt32(MemoryLayout<Unmanaged<CATapDescription>>.size), &reference)
        guard status == noErr else {
            tapDescription.processes = old
            throw TapError(step: "kAudioTapPropertyDescription write", status: status)
        }
        target = .processes(ids)
        Self.log.info("session processes updated: \(old.count, privacy: .public) → \(ids.count, privacy: .public)")
    }

    /// Idempotent. Order: AudioDeviceStop (only if running) → AudioDeviceDestroyIOProcID →
    /// AudioHardwareDestroyAggregateDevice → AudioHardwareDestroyProcessTap → free the pointers.
    public func stop() {
        guard !stopped else { return }
        stopped = true
        if let ioProcID, aggregateID != kAudioObjectUnknown {
            if isRunning { AudioDeviceStop(aggregateID, ioProcID) }
            AudioDeviceDestroyIOProcID(aggregateID, ioProcID)
        }
        isRunning = false
        ioProcID = nil
        if aggregateID != kAudioObjectUnknown {
            AudioHardwareDestroyAggregateDevice(aggregateID)
            aggregateID = AudioObjectID(kAudioObjectUnknown)
        }
        if tapID != kAudioObjectUnknown {
            AudioHardwareDestroyProcessTap(tapID)
            tapID = AudioObjectID(kAudioObjectUnknown)
        }
        finalPeak = state[2]
        // IO is stopped and destroyed; still leave room for a last IO cycle.
        let released = state
        DispatchQueue.global().asyncAfter(deadline: .now() + 1) { released.deallocate() }
        Self.log.info("session stopped: \(self.logLabel, privacy: .public)")
    }

    /// Highest tap input peak seen during the session (never reset).
    public var lastInputPeak: Float {
        stopped ? finalPeak : state[2]
    }

    private func check(_ step: String, _ status: OSStatus) throws {
        guard status == noErr else { throw TapError(step: step, status: status) }
    }

    private static func bufferCount(_ device: AudioObjectID, _ scope: AudioObjectPropertyScope) -> Int {
        var address = caAddress(kAudioDevicePropertyStreamConfiguration, scope: scope)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(device, &address, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(device, &address, 0, nil, &size, raw) == noErr else { return 0 }
        return Int(raw.assumingMemoryBound(to: AudioBufferList.self).pointee.mNumberBuffers)
    }
}

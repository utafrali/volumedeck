import AppKit
import AudioToolbox
import CoreAudio

/// Interprets system volume changes and the volume-up key.
public struct VolumeRaiseDetector {
    /// `raisedAtMax`: volume-up was pressed while already at maximum (or on a device without a volume control).
    public enum Event: Equatable { case raised, unmuted, raisedAtMax }

    private var volume: Float?
    private var muted: Bool
    private var lastChange: Date?
    private var lastKey: Date?

    /// `volume` nil: the output device has no volume control (e.g. HDMI).
    public init(volume: Float?, muted: Bool) {
        self.volume = volume
        self.muted = muted
    }

    public mutating func volumeChanged(to newVolume: Float?, muted newMuted: Bool, now: Date) -> Event? {
        defer { volume = newVolume; muted = newMuted; lastChange = now }
        if let old = volume, let new = newVolume, new > old + 0.001 { return .raised }
        return muted && !newMuted ? .unmuted : nil
    }

    /// The volume-up key. A press that raises the volume is reported by `volumeChanged`; only presses at maximum count here.
    public mutating func volumeUpKey(now: Date) -> Event? {
        // The system can deliver one press as two events; key repeat comes about every 80–150 ms.
        if let lastKey, now.timeIntervalSince(lastKey) < 0.06 { return nil }
        lastKey = now
        guard let volume else { return .raisedAtMax }
        if let lastChange, now.timeIntervalSince(lastChange) < 0.1 { return nil }   // this press already changed the volume
        return volume >= 0.999 && !muted ? .raisedAtMax : nil
    }
}

/// Watches the default output device's volume and the volume-up key. Main thread only.
public final class SystemVolumeWatcher {
    public var onEvent: ((VolumeRaiseDetector.Event) -> Void)?
    /// The system volume or mute changed (`volume`/`muted` are current).
    public var onChange: (() -> Void)?
    /// The output device changed; `volume`/`muted` belong to the new device.
    public var onDeviceChange: (() -> Void)?

    /// nil: the device has no volume control.
    public private(set) var volume: Float?
    public private(set) var muted = false

    private var detector = VolumeRaiseDetector(volume: nil, muted: false)
    private var device: AudioObjectID?
    private var removeDeviceListener: (() -> Void)?
    private var removeVolumeListeners: [() -> Void] = []
    private var monitors: [Any] = []

    public init() {}

    public func start() {
        guard removeDeviceListener == nil else { return }
        removeDeviceListener = caListen(AudioObjectID(kAudioObjectSystemObject),
                                        kAudioHardwarePropertyDefaultOutputDevice) { [weak self] in
            self?.attach()
            self?.onDeviceChange?()
        }
        attach()
        if let global = NSEvent.addGlobalMonitorForEvents(matching: .systemDefined, handler: { [weak self] event in
            self?.handle(event)
        }) { monitors.append(global) }
        if let local = NSEvent.addLocalMonitorForEvents(matching: .systemDefined, handler: { [weak self] event in
            self?.handle(event)
            return event
        }) { monitors.append(local) }
    }

    public func stop() {
        removeDeviceListener?()
        removeDeviceListener = nil
        removeVolumeListeners.forEach { $0() }
        removeVolumeListeners = []
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }

    deinit { stop() }

    private func attach() {
        removeVolumeListeners.forEach { $0() }
        removeVolumeListeners = []
        device = caDefaultOutputDeviceID()
        volume = readVolume()
        muted = readMuted()
        detector = VolumeRaiseDetector(volume: volume, muted: muted)   // a device change does not count as raising
        guard let device else { return }
        for selector in [kAudioHardwareServiceDeviceProperty_VirtualMainVolume, kAudioDevicePropertyMute] {
            removeVolumeListeners.append(caListen(device, selector, scope: kAudioObjectPropertyScopeOutput) { [weak self] in
                guard let self else { return }
                self.volume = self.readVolume()
                self.muted = self.readMuted()
                let event = self.detector.volumeChanged(to: self.volume, muted: self.muted, now: Date())
                self.onChange?()
                if let event { self.onEvent?(event) }
            })
        }
    }

    public func setVolume(_ newVolume: Float) {
        guard let device else { return }
        var address = caAddress(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioObjectPropertyScopeOutput)
        var value = min(max(newVolume, 0), 1)
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<Float>.size), &value)
    }

    /// Does nothing if the device has no mute control.
    public func setMuted(_ newMuted: Bool) {
        guard let device else { return }
        var address = caAddress(kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput)
        var value: UInt32 = newMuted ? 1 : 0
        AudioObjectSetPropertyData(device, &address, 0, nil, UInt32(MemoryLayout<UInt32>.size), &value)
    }

    private func handle(_ event: NSEvent) {
        // Media key: subtype 8; upper 16 bits of data1 are the key code (0 = volume up), the next byte 0x0A = key down.
        guard event.subtype.rawValue == 8, (event.data1 >> 16) & 0xFFFF == 0, (event.data1 >> 8) & 0xFF == 0x0A else { return }
        if let raised = detector.volumeUpKey(now: Date()) { onEvent?(raised) }
    }

    private func readVolume() -> Float? {
        guard let device else { return nil }
        var address = caAddress(kAudioHardwareServiceDeviceProperty_VirtualMainVolume, scope: kAudioObjectPropertyScopeOutput)
        var value: Float = 0
        var size = UInt32(MemoryLayout<Float>.size)
        return AudioObjectGetPropertyData(device, &address, 0, nil, &size, &value) == noErr ? value : nil
    }

    private func readMuted() -> Bool {
        guard let device else { return false }
        return (caUInt32(device, kAudioDevicePropertyMute, scope: kAudioObjectPropertyScopeOutput) ?? 0) != 0
    }
}

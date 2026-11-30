import CoreAudio
import XCTest
@testable import VolumeDeckCore

private func group(_ key: String, _ ids: [AudioObjectID], playing: Bool = false) -> AppGroup {
    AppGroup(key: key, name: key, bundleURL: nil, processObjectIDs: ids, isPlaying: playing)
}

final class SessionPlanTests: XCTestCase {
    func test_defaultSettingsNoSessions() {
        let plan = planSessions(groups: [group("a", [1]), group("c", [10, 11])], settings: [:], muteAll: false)
        XCTAssertEqual(plan.perApp, [:])
        XCTAssertFalse(plan.global)
    }

    func test_nonDefaultCreatesSession() {
        let plan = planSessions(groups: [group("a", [1]), group("c", [10, 11])],
                                settings: ["c": AppSetting(volume: 0.5, muted: false)], muteAll: false)
        XCTAssertEqual(plan.perApp, ["c": AppSessionSpec(processIDs: [10, 11], gain: 0.25, isPlaying: false)])
        XCTAssertFalse(plan.global)
    }

    func test_mutedGainZero() {
        let plan = planSessions(groups: [group("c", [10])],
                                settings: ["c": AppSetting(volume: 0.8, muted: true)], muteAll: false)
        XCTAssertEqual(plan.perApp["c"]?.gain, 0)
    }

    func test_noProcessesNoSession() {
        let plan = planSessions(groups: [group("c", [])],
                                settings: ["c": AppSetting(volume: 0.5, muted: false)], muteAll: false)
        XCTAssertEqual(plan.perApp, [:])
    }

    func test_settingWithoutGroupIgnored() {
        let plan = planSessions(groups: [group("a", [1])],
                                settings: ["c": AppSetting(volume: 0.5, muted: false)], muteAll: false)
        XCTAssertEqual(plan.perApp, [:])
    }

    func test_muteAllZeroesAndGlobal() {
        let plan = planSessions(groups: [group("a", [1]), group("c", [10, 11])],
                                settings: ["c": AppSetting(volume: 0.5, muted: false)], muteAll: true)
        XCTAssertTrue(plan.global)
        XCTAssertEqual(plan.perApp, ["c": AppSessionSpec(processIDs: [10, 11], gain: 0, isPlaying: false)])
        XCTAssertNil(plan.perApp["a"])
    }

    func test_specCarriesIsPlaying() {
        let plan = planSessions(groups: [group("c", [10], playing: true), group("d", [20])],
                                settings: ["c": AppSetting(volume: 0.5, muted: false),
                                           "d": AppSetting(volume: 0.5, muted: false)], muteAll: false)
        XCTAssertEqual(plan.perApp["c"]?.isPlaying, true)
        XCTAssertEqual(plan.perApp["d"]?.isPlaying, false)
    }

    func test_lingerLastsFiveSeconds() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        XCTAssertTrue(shouldLinger(since: now, now: now))
        XCTAssertTrue(shouldLinger(since: now.addingTimeInterval(-4.9), now: now))
        XCTAssertFalse(shouldLinger(since: now.addingTimeInterval(-5), now: now))
    }

    func test_playsOnlyOnDevice() {
        XCTAssertTrue(playsOnlyOn(72, processDevices: []))
        XCTAssertTrue(playsOnlyOn(72, processDevices: [[], [72]]))
        XCTAssertFalse(playsOnlyOn(72, processDevices: [[72], [80]]))
        XCTAssertFalse(playsOnlyOn(72, processDevices: [[72, 80]]))
    }

    func test_onlyStereoFloat32DeviceTapsAreUsed() {
        var format = AudioStreamBasicDescription(mSampleRate: 48_000, mFormatID: kAudioFormatLinearPCM,
                                                 mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
                                                 mBytesPerPacket: 8, mFramesPerPacket: 1, mBytesPerFrame: 8,
                                                 mChannelsPerFrame: 2, mBitsPerChannel: 32, mReserved: 0)
        XCTAssertTrue(isStereoFloat32(format))
        format.mChannelsPerFrame = 8
        XCTAssertFalse(isStereoFloat32(format))
        format.mChannelsPerFrame = 2
        format.mFormatFlags = kAudioFormatFlagIsSignedInteger
        XCTAssertFalse(isStereoFloat32(format))
    }

    func test_shouldRunIO() {
        let now = Date(timeIntervalSinceReferenceDate: 1_000)
        XCTAssertTrue(shouldRunIO(isPlaying: true, lastPlayingAt: nil, now: now))
        XCTAssertFalse(shouldRunIO(isPlaying: false, lastPlayingAt: nil, now: now))
        XCTAssertTrue(shouldRunIO(isPlaying: false, lastPlayingAt: now.addingTimeInterval(-9.9), now: now))
        XCTAssertFalse(shouldRunIO(isPlaying: false, lastPlayingAt: now.addingTimeInterval(-10.1), now: now))
    }
}

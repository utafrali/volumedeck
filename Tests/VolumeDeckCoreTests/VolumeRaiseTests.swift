import XCTest
@testable import VolumeDeckCore

final class VolumeRaiseTests: XCTestCase {
    private let t0 = Date(timeIntervalSinceReferenceDate: 1_000)

    func test_raisingIsReportedLoweringIsNot() {
        var detector = VolumeRaiseDetector(volume: 0.5, muted: false)
        XCTAssertEqual(detector.volumeChanged(to: 0.5625, muted: false, now: t0), .raised)
        XCTAssertNil(detector.volumeChanged(to: 0.5, muted: false, now: t0))
        XCTAssertNil(detector.volumeChanged(to: 0.5, muted: false, now: t0))
    }

    func test_unmutingIsReportedMutingIsNot() {
        var detector = VolumeRaiseDetector(volume: 0.5, muted: false)
        XCTAssertNil(detector.volumeChanged(to: 0.5, muted: true, now: t0))
        XCTAssertEqual(detector.volumeChanged(to: 0.5, muted: false, now: t0), .unmuted)
    }

    private func key(_ volume: Float?, muted: Bool = false) -> VolumeRaiseDetector.Event? {
        var detector = VolumeRaiseDetector(volume: volume, muted: muted)
        return detector.volumeUpKey(now: t0)
    }

    func test_keyCountsOnlyAtMax() {
        XCTAssertNil(key(0.94))
        XCTAssertEqual(key(1), .raisedAtMax)
        XCTAssertNil(key(1, muted: true))
    }

    func test_onePressDeliveredTwiceCountsOnce() {
        var detector = VolumeRaiseDetector(volume: 1, muted: false)
        XCTAssertEqual(detector.volumeUpKey(now: t0), .raisedAtMax)
        XCTAssertNil(detector.volumeUpKey(now: t0.addingTimeInterval(0.003)))
        XCTAssertEqual(detector.volumeUpKey(now: t0.addingTimeInterval(0.15)), .raisedAtMax)
    }

    func test_keyThatReachedMaxIsNotCountedTwice() {
        var detector = VolumeRaiseDetector(volume: 0.94, muted: false)
        XCTAssertEqual(detector.volumeChanged(to: 1, muted: false, now: t0), .raised)
        XCTAssertNil(detector.volumeUpKey(now: t0.addingTimeInterval(0.02)))
        XCTAssertEqual(detector.volumeUpKey(now: t0.addingTimeInterval(0.15)), .raisedAtMax)
    }

    func test_deviceWithoutVolumeControlAlwaysCounts() {
        XCTAssertEqual(key(nil), .raisedAtMax)
    }

    func test_appFollowsSystemVolumeUpAndBackDown() {
        func level(_ system: Double) -> Double { followedVolume(base: 0.12, anchor: 0.25, system: system) }
        XCTAssertEqual(level(0.25), 0.12, accuracy: 1e-9)
        XCTAssertEqual(level(0.5), 0.37, accuracy: 1e-9)
        XCTAssertEqual(level(1), 0.87, accuracy: 1e-9)
        XCTAssertEqual(level(0.25), 0.12, accuracy: 1e-9)
        XCTAssertEqual(level(0.1), 0.12, accuracy: 1e-9)
    }

    func test_followedVolumeNeverExceedsFull() {
        XCTAssertEqual(followedVolume(base: 0.5, anchor: 0.125, system: 1), 1)
        XCTAssertEqual(followedVolume(base: 0.5, anchor: -0.4, system: 1), 1)
    }
}

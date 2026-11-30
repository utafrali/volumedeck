import XCTest
@testable import VolumeDeckCore

final class GainTests: XCTestCase {
    func test_sliderCurve() {
        XCTAssertEqual(gain(forSlider: 0), 0)
        XCTAssertEqual(gain(forSlider: 1), 1)
        XCTAssertEqual(gain(forSlider: 0.5), 0.25, accuracy: 1e-6)
        XCTAssertEqual(gain(forSlider: -3), 0)
        XCTAssertEqual(gain(forSlider: 7), 1)
    }

    func test_effectiveGain() {
        XCTAssertEqual(effectiveGain(.init(volume: 0.5, muted: true), muteAll: false), 0)
        XCTAssertEqual(effectiveGain(.init(volume: 0.5, muted: false), muteAll: true), 0)
        XCTAssertEqual(effectiveGain(.init(volume: 0.5, muted: false), muteAll: false), 0.25, accuracy: 1e-6)
    }

    func test_isDefault() {
        XCTAssertTrue(AppSetting.default.isDefault)
        XCTAssertFalse(AppSetting(volume: 1, muted: true).isDefault)
        XCTAssertFalse(AppSetting(volume: 0.8, muted: false).isDefault)
    }

    func test_snappedVolume() {
        XCTAssertEqual(snappedVolume(0.97), 1)
        XCTAssertEqual(snappedVolume(0.969), 0.969)
        XCTAssertEqual(snappedVolume(1), 1)
        XCTAssertEqual(snappedVolume(0.5), 0.5)
        XCTAssertEqual(snappedVolume(-1), 0)
        XCTAssertEqual(snappedVolume(3), 1)
    }
}

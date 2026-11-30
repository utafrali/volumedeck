import XCTest
@testable import VolumeDeckCore

final class SectionsTests: XCTestCase {
    private func group(_ key: String, name: String? = nil, playing: Bool) -> AppGroup {
        AppGroup(key: key, name: name ?? key, bundleURL: nil, processObjectIDs: [1], isPlaying: playing)
    }

    func test_playingOnlyInPlaying() {
        let s = buildSections(groups: [group("c", playing: true)], recent: [],
                              settings: ["c": AppSetting(volume: 0.5, muted: false)], knownOwners: [:])
        XCTAssertEqual(s.playing.count, 1)
        XCTAssertEqual(s.playing[0].setting.volume, 0.5)
        XCTAssertTrue(s.recent.isEmpty)
        XCTAssertTrue(s.adjusted.isEmpty)
    }

    func test_recentRowHasStoppedAt() {
        let t = Date(timeIntervalSince1970: 1000)
        let s = buildSections(groups: [group("s", playing: false)], recent: [RecentEntry(key: "s", stoppedAt: t)],
                              settings: [:], knownOwners: [:])
        XCTAssertEqual(s.recent[0].stoppedAt, t)
        XCTAssertTrue(s.adjusted.isEmpty)
    }

    func test_adjustedForSilentNonDefault() {
        let s = buildSections(groups: [group("z", playing: false)], recent: [],
                              settings: ["z": AppSetting(volume: 1, muted: true)], knownOwners: [:])
        XCTAssertEqual(s.adjusted.count, 1)
    }

    func test_defaultSilentAppHidden() {
        let s = buildSections(groups: [group("q", playing: false)], recent: [], settings: [:], knownOwners: [:])
        XCTAssertEqual(s, RowSections(playing: [], recent: [], adjusted: []))
    }

    func test_quitAppNameFromKnownOwners() {
        let s = buildSections(groups: [], recent: [],
                              settings: ["z": AppSetting(volume: 0.2, muted: false)],
                              knownOwners: ["z": OwnerInfo(key: "z", name: "Zoom", bundleURL: nil)])
        XCTAssertEqual(s.adjusted[0].name, "Zoom")
    }

    func test_unknownKeyFallsBackToKey() {
        let s = buildSections(groups: [], recent: [],
                              settings: ["z": AppSetting(volume: 0.2, muted: false)], knownOwners: [:])
        XCTAssertEqual(s.adjusted[0].name, "z")
    }

    func test_recentOrderPreserved() {
        let t = Date()
        let s = buildSections(groups: [group("a", playing: false), group("b", playing: false)],
                              recent: [RecentEntry(key: "b", stoppedAt: t), RecentEntry(key: "a", stoppedAt: t)],
                              settings: [:], knownOwners: [:])
        XCTAssertEqual(s.recent.map(\.id), ["b", "a"])
    }

    func test_menuBarIconShowsTenVolumeSteps() {
        func step(_ volume: Double?) -> Int { MenuBarIconState(volume: volume, muted: false, playing: false).step }
        XCTAssertEqual((1...10).map { step(Double($0) / 10) }, Array(1...10))
        XCTAssertEqual(step(0.01), 1)
        XCTAssertEqual(step(0), 0)
        XCTAssertEqual(step(nil), 10)
        XCTAssertEqual(MenuBarIconState(volume: 0.5, muted: false, playing: false).bars, [1, 1, 0.5, 0, 0])
        XCTAssertEqual(MenuBarIconState(volume: 1, muted: false, playing: false).bars, [1, 1, 1, 1, 1])
    }

    func test_menuBarIconSpeakerShowsMutedAndPlaying() {
        XCTAssertEqual(MenuBarIconState(volume: 0.5, muted: true, playing: true).symbolName, "speaker.slash.fill")
        XCTAssertEqual(MenuBarIconState(volume: 0.5, muted: true, playing: true).bars, [0, 0, 0, 0, 0])
        XCTAssertEqual(MenuBarIconState(volume: 0, muted: false, playing: false).symbolName, "speaker.slash.fill")
        XCTAssertEqual(MenuBarIconState(volume: 0.5, muted: false, playing: true).symbolName, "speaker.fill")
        XCTAssertEqual(MenuBarIconState(volume: 0.5, muted: false, playing: false).symbolName, "speaker")
    }
}

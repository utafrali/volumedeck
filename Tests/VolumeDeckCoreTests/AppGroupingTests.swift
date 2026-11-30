import XCTest
@testable import VolumeDeckCore

private struct FakeResolver: OwnerResolving {
    func owner(pid: pid_t, bundleID: String) -> OwnerInfo {
        switch bundleID {
        case "c.helper", "c": return OwnerInfo(key: "c", name: "Chrome", bundleURL: nil)
        case "s": return OwnerInfo(key: "s", name: "Slack", bundleURL: nil)
        default: return OwnerInfo(key: bundleID, name: bundleID, bundleURL: nil)
        }
    }
}

private func proc(_ id: UInt32, _ bundle: String, playing: Bool) -> AudioProcessInfo {
    AudioProcessInfo(objectID: id, pid: pid_t(id), bundleID: bundle, isRunningOutput: playing)
}

final class AppGroupingTests: XCTestCase {
    func test_helpersMergeUnderOwner() {
        let groups = groupProcesses([
            proc(30, "c", playing: false),
            proc(10, "c.helper", playing: true),
            proc(20, "s", playing: false),
        ], resolver: FakeResolver())
        XCTAssertEqual(groups.count, 2)
        let chrome = groups.first { $0.key == "c" }
        let slack = groups.first { $0.key == "s" }
        XCTAssertEqual(chrome?.processObjectIDs, [10, 30])
        XCTAssertEqual(chrome?.isPlaying, true)
        XCTAssertEqual(slack?.isPlaying, false)
    }

    func test_groupsSortedByName() {
        let groups = groupProcesses([
            proc(1, "Zoom", playing: false),
            proc(2, "chrome", playing: false),
            proc(3, "Arc", playing: false),
        ], resolver: FakeResolver())
        XCTAssertEqual(groups.map(\.name), ["Arc", "chrome", "Zoom"])
    }

    private let t0 = Date(timeIntervalSince1970: 1_000_000)

    func test_recentTracksStop() {
        var tracker = RecentTracker()
        tracker.update(playingKeys: ["a"], now: t0)
        tracker.update(playingKeys: [], now: t0 + 5)
        XCTAssertEqual(tracker.recent(now: t0 + 6), [RecentEntry(key: "a", stoppedAt: t0 + 5)])
    }

    func test_recentDropsWhenPlayingAgain() {
        var tracker = RecentTracker()
        tracker.update(playingKeys: ["a"], now: t0)
        tracker.update(playingKeys: [], now: t0 + 5)
        tracker.update(playingKeys: ["a"], now: t0 + 7)
        XCTAssertTrue(tracker.recent(now: t0 + 8).isEmpty)
    }

    func test_recentExpiresAfterWindow() {
        var tracker = RecentTracker()
        tracker.update(playingKeys: ["a"], now: t0)
        tracker.update(playingKeys: [], now: t0 + 5)
        XCTAssertTrue(tracker.recent(now: t0 + 5 + 601).isEmpty)
        XCTAssertFalse(tracker.recent(now: t0 + 5 + 600).isEmpty)
    }

    func test_recentNewestFirst() {
        var tracker = RecentTracker()
        tracker.update(playingKeys: ["a", "b"], now: t0)
        tracker.update(playingKeys: ["b"], now: t0 + 5)
        tracker.update(playingKeys: [], now: t0 + 9)
        XCTAssertEqual(tracker.recent(now: t0 + 10).map(\.key), ["b", "a"])
    }
}

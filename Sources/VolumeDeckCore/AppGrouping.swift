import CoreAudio
import Foundation

public struct AppGroup: Equatable, Identifiable, Sendable {
    public let key: String
    public let name: String
    public let bundleURL: URL?
    public let processObjectIDs: [AudioObjectID]   // ascending
    public let isPlaying: Bool                     // true if any of the processes is playing
    public var id: String { key }
    public init(key: String, name: String, bundleURL: URL?, processObjectIDs: [AudioObjectID], isPlaying: Bool) {
        self.key = key
        self.name = name
        self.bundleURL = bundleURL
        self.processObjectIDs = processObjectIDs
        self.isPlaying = isPlaying
    }
}

public func groupProcesses(_ processes: [AudioProcessInfo], resolver: OwnerResolving) -> [AppGroup] {
    var byKey: [String: (owner: OwnerInfo, ids: [AudioObjectID], playing: Bool)] = [:]
    for process in processes {
        let owner = resolver.owner(pid: process.pid, bundleID: process.bundleID)
        var entry = byKey[owner.key] ?? (owner, [], false)
        entry.ids.append(process.objectID)
        entry.playing = entry.playing || process.isRunningOutput
        byKey[owner.key] = entry
    }
    return byKey.values.map {
        AppGroup(key: $0.owner.key, name: $0.owner.name, bundleURL: $0.owner.bundleURL,
                 processObjectIDs: $0.ids.sorted(), isPlaying: $0.playing)
    }
    .sorted {
        let order = $0.name.localizedCaseInsensitiveCompare($1.name)
        return order == .orderedSame ? $0.key < $1.key : order == .orderedAscending
    }
}

public struct RecentEntry: Equatable, Sendable {
    public let key: String
    public let stoppedAt: Date
    public init(key: String, stoppedAt: Date) {
        self.key = key
        self.stoppedAt = stoppedAt
    }
}

public struct RecentTracker {
    public static let window: TimeInterval = 600

    private var previouslyPlaying: Set<String> = []
    private var entries: [String: Date] = [:]

    public init() {}

    public mutating func update(playingKeys: Set<String>, now: Date) {
        for key in previouslyPlaying.subtracting(playingKeys) { entries[key] = now }
        for key in playingKeys { entries.removeValue(forKey: key) }
        entries = entries.filter { now.timeIntervalSince($0.value) <= Self.window }
        previouslyPlaying = playingKeys
    }

    public func recent(now: Date) -> [RecentEntry] {
        entries
            .filter { now.timeIntervalSince($0.value) <= Self.window }
            .map { RecentEntry(key: $0.key, stoppedAt: $0.value) }
            .sorted { $0.stoppedAt > $1.stoppedAt }
    }
}

import AppKit
import Foundation

@_silgen_name("responsibility_get_pid_responsible_for_pid")
func responsibility_get_pid_responsible_for_pid(_ pid: pid_t) -> pid_t

public struct OwnerInfo: Equatable, Sendable {
    public let key: String        // bundle ID, or "proc:<process name>"
    public let name: String
    public let bundleURL: URL?
    public init(key: String, name: String, bundleURL: URL?) {
        self.key = key
        self.name = name
        self.bundleURL = bundleURL
    }
}

public protocol OwnerResolving { func owner(pid: pid_t, bundleID: String) -> OwnerInfo }

public struct AppResolver: OwnerResolving {
    public init() {}

    public func owner(pid: pid_t, bundleID: String) -> OwnerInfo {
        let responsible = responsibility_get_pid_responsible_for_pid(pid)
        if responsible > 0, let info = appInfo(pid: responsible) { return info }
        if let info = appInfo(pid: pid) { return info }

        let procName = Self.processName(responsible > 0 ? responsible : pid)
        let base = !procName.isEmpty ? procName : (!bundleID.isEmpty ? bundleID : "pid-\(pid)")
        return OwnerInfo(key: "proc:" + base, name: base, bundleURL: nil)
    }

    private func appInfo(pid: pid_t) -> OwnerInfo? {
        guard let app = NSRunningApplication(processIdentifier: pid),
              let id = app.bundleIdentifier, !id.isEmpty else { return nil }
        return OwnerInfo(key: id, name: app.localizedName ?? id, bundleURL: app.bundleURL)
    }

    private static func processName(_ pid: pid_t) -> String {
        var buffer = [CChar](repeating: 0, count: 256)
        guard proc_name(pid, &buffer, UInt32(buffer.count)) > 0 else { return "" }
        return String(cString: buffer)
    }
}

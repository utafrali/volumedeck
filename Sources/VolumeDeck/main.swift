import AppKit
import Foundation
import VolumeDeckCore
import SwiftUI

if CommandLine.arguments.contains("--dump") {
    let groups = groupProcesses(ProcessMonitor().snapshot(), resolver: AppResolver())
    for group in groups {
        print("\(group.isPlaying ? "🔊" : "·") \(group.name)  [\(group.key)]  processes: \(group.processObjectIDs.count)")
    }
    exit(0)
}

/// Verification helper: `--window` also opens the popover content in a regular window.
@MainActor private var verificationWindow: NSWindow?

@MainActor private func openVerificationWindow(model: AppModel) {
    let hosting = NSHostingController(rootView: PopoverView(model: model))
    hosting.sizingOptions = .preferredContentSize
    let window = NSWindow(contentViewController: hosting)
    window.title = "VolumeDeck"
    window.styleMask = [.titled, .closable, .miniaturizable]
    window.level = .floating
    if CommandLine.arguments.contains("--dark") { window.appearance = NSAppearance(named: .darkAqua) }
    window.isReleasedWhenClosed = false
    window.setContentSize(hosting.view.fittingSize)
    if let screen = NSScreen.main {
        window.setFrameTopLeftPoint(NSPoint(x: screen.frame.minX + 40, y: screen.frame.maxY - 60))
    }
    window.orderFrontRegardless()
    verificationWindow = window
}

/// Verification helper: `--popover` opens the real menu bar window, as if the icon had been clicked.
@MainActor private func clickStatusItem() {
    func button(in view: NSView?) -> NSStatusBarButton? {
        guard let view else { return nil }
        return view as? NSStatusBarButton ?? view.subviews.lazy.compactMap { button(in: $0) }.first
    }
    NSApp.windows.lazy.compactMap { button(in: $0.contentView) }.first?.performClick(nil)
}

struct VolumeDeckApp: App {
    @StateObject private var model: AppModel

    init() {
        let model = MainActor.assumeIsolated { AppModel() }
        MainActor.assumeIsolated { model.start() }
        if CommandLine.arguments.contains("--window") {
            DispatchQueue.main.async { MainActor.assumeIsolated { openVerificationWindow(model: model) } }
        }
        if CommandLine.arguments.contains("--popover") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { MainActor.assumeIsolated { clickStatusItem() } }
        }
        _model = StateObject(wrappedValue: model)
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                               object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { model.shutdown() }
        }
    }

    var body: some Scene {
        MenuBarExtra {
            PopoverView(model: model)
        } label: {
            Image(nsImage: MenuBarIcon.image(model.iconState))
                .accessibilityLabel(model.strings.text(.systemVolume) + " "
                    + model.strings.percent(model.iconState.muted ? 0 : model.systemVolume ?? 1))
        }
        .menuBarExtraStyle(.window)
    }
}

VolumeDeckApp.main()

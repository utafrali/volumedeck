import AppKit

/// State of the menu bar icon: system volume in ten steps, whether anything plays, whether it is muted.
public struct MenuBarIconState: Hashable, Sendable {
    public static let maxStep = 10

    public let step: Int       // 0 (silent) … 10
    public let muted: Bool
    public let playing: Bool

    /// `volume` nil: the output device has no volume control; treated as full volume.
    public init(volume: Double?, muted: Bool, playing: Bool) {
        let level = min(max(volume ?? 1, 0), 1)
        self.muted = muted || level == 0
        self.step = self.muted ? 0 : max(1, Int((level * Double(Self.maxStep)).rounded()))
        self.playing = playing
    }

    /// Fill of the five bars: 0, 0.5 or 1.
    public var bars: [Double] {
        (0..<5).map { min(max(Double(step) / 2 - Double($0), 0), 1) }
    }

    var symbolName: String {
        if muted { return "speaker.slash.fill" }
        return playing ? "speaker.fill" : "speaker"
    }
}

/// A speaker and five rising bars. The width never changes, so neighboring menu bar items do not move.
public enum MenuBarIcon {
    private static var cache: [MenuBarIconState: NSImage] = [:]

    @MainActor public static func image(_ state: MenuBarIconState) -> NSImage {
        if let cached = cache[state] { return cached }
        let image = NSImage(size: NSSize(width: 34, height: 18), flipped: false) { _ in
            draw(state)
            return true
        }
        image.isTemplate = true
        cache[state] = image
        return image
    }

    private static func draw(_ state: MenuBarIconState) {
        let configuration = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
        if let symbol = NSImage(systemSymbolName: state.symbolName, accessibilityDescription: nil)?
            .withSymbolConfiguration(configuration) {
            let size = symbol.size
            symbol.draw(in: NSRect(x: 8 - size.width / 2, y: 9 - size.height / 2, width: size.width, height: size.height))
        }
        for (index, fill) in state.bars.enumerated() {
            let bar = NSRect(x: 17 + CGFloat(index) * 3.5, y: 3, width: 2.25, height: 4 + CGFloat(index) * 2)
            let shape = NSBezierPath(roundedRect: bar, xRadius: 1, yRadius: 1)
            NSColor.black.withAlphaComponent(0.28).setFill()
            shape.fill()
            guard fill > 0 else { continue }
            NSGraphicsContext.saveGraphicsState()
            NSRect(x: bar.minX, y: bar.minY, width: bar.width, height: bar.height * fill).clip()
            NSColor.black.setFill()
            shape.fill()
            NSGraphicsContext.restoreGraphicsState()
        }
    }
}

import SwiftUI
import XCTest
@testable import VolumeDeckCore

/// The menu bar window opens at the content's minimum size: the list must be visible at that size too.
@MainActor
final class PopoverLayoutTests: XCTestCase {
    private func height<V: View>(_ view: V, proposed: CGFloat) -> CGFloat {
        NSHostingController(rootView: view).sizeThatFits(in: CGSize(width: 340, height: proposed)).height
    }

    func testPopoverKeepsItsListWhenProposedNoHeight() {
        let popover = PopoverView(model: AppModel())
        XCTAssertEqual(height(popover, proposed: 0), height(popover, proposed: 2000), accuracy: 1)
        XCTAssertGreaterThan(height(popover, proposed: 0), 200)
    }

    func testShortContentKeepsItsHeightAndLongContentIsCapped() {
        func list(_ contentHeight: CGFloat) -> some View {
            CappedHeight(maxHeight: 440) { ScrollView { Color.clear.frame(height: contentHeight) } }
        }
        for proposed: CGFloat in [0, 300, 2000] {
            XCTAssertEqual(height(list(150), proposed: proposed), 150, accuracy: 1)
            XCTAssertEqual(height(list(900), proposed: proposed), 440, accuracy: 1)
        }
    }

    /// A menu bar window never shrinks by itself: shorter content must pull it up to the menu bar, not float in it.
    func testWindowShrinksToItsContentAndKeepsItsTopEdge() {
        let window = NSWindow(contentRect: NSRect(x: 100, y: 100, width: 340, height: 900),
                              styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let hosting = NSHostingView(rootView: PopoverView(model: AppModel()))
        hosting.sizingOptions = []   // like the menu bar window: the content does not drive the window's size
        window.contentView = hosting
        hosting.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.2))

        XCTAssertEqual(window.frame.maxY, 1000, accuracy: 0.5)
        XCTAssertEqual(window.frame.height, height(PopoverView(model: AppModel()), proposed: 0), accuracy: 1)
    }
}

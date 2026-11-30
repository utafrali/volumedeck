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
}

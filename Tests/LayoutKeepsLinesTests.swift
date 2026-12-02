import XCTest
@testable import Ardane

/// Un style change l'apparence, jamais le contenu : une mise en page qui perdrait les lignes du widget passe en vertical.
final class LayoutKeepsLinesTests: XCTestCase {
    func testSmallWidgetWithLinesNeverUsesALayoutThatDropsThem() {
        for layout in LayoutKind.allCases {
            let resolved = LayoutKind.keepingLines(layout, isSmall: true, isMedium: false, hasRows: true)
            XCTAssertFalse([.centered, .minimal, .horizontal, .graph, .progress].contains(resolved), "\(layout)")
        }
    }

    func testMediumProgressKeepsLinesAndLargeIsUntouched() {
        XCTAssertEqual(LayoutKind.keepingLines(.progress, isSmall: false, isMedium: true, hasRows: true), .vertical)
        XCTAssertEqual(LayoutKind.keepingLines(.centered, isSmall: false, isMedium: true, hasRows: true), .centered)
        XCTAssertEqual(LayoutKind.keepingLines(.progress, isSmall: false, isMedium: false, hasRows: true), .progress)
    }

    func testWidgetWithoutLinesKeepsItsLayout() {
        for layout in LayoutKind.allCases {
            XCTAssertEqual(LayoutKind.keepingLines(layout, isSmall: true, isMedium: false, hasRows: false), layout)
        }
    }
}

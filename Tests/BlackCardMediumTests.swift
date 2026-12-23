import XCTest
import SwiftUI
import WidgetKit
@testable import Ardane

/// « Carte Noire », taille moyenne : l'anneau et la barre des catégories vont à droite du chiffre (2026-12-22). Dans la
/// bande de 42 points sous le chiffre, « 43 % » dépassait de l'anneau et la barre cachait la ligne « décembre · 6 catégories ».
@MainActor
final class BlackCardMediumTests: XCTestCase {
    private func style(_ look: StyleLook) -> StyleOptions {
        look.applied(to: WidgetDesign(kind: .savingsGoal)).effectiveStyle
    }

    func testOnlyTheBlackCardPutsItsMediumChartBesideTheFigure() {
        let moved = StyleCatalog.all.filter { LayoutKind.putsMediumChartBeside(style($0)) }.map(\.id)
        XCTAssertEqual(moved, ["prime-carte-noire"])
    }

    func testAWidgetWhoseColorsWereChangedFollows() throws {
        let look = try XCTUnwrap(StyleCatalog.look("prime-carte-noire"))
        var options = style(look)
        options.numberHex = "FFD700"
        options.chartHex = "FFD700"
        options.density = .balanced
        XCTAssertTrue(LayoutKind.putsMediumChartBeside(options))
        options.layout = .split
        XCTAssertFalse(LayoutKind.putsMediumChartBeside(options))
    }

    /// Images « carte-noire-… » dans report/tests/ : en français, à la taille des aperçus et à celle du plus petit iPhone.
    func testCapturesTheThreeMediumWidgets() throws {
        let look = try XCTUnwrap(StyleCatalog.look("prime-carte-noire"))
        for kind in [WidgetKind.savingsGoal, .caloriesLeft, .spendingByCategory] {
            let design = look.applied(to: WidgetDesign(kind: kind))
            for size in [CGSize(width: 364, height: 170), CGSize(width: 321, height: 148)] {
                let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
                let widget = WidgetCanvas(design: design, family: .systemMedium, date: Date(), payload: SamplePayload.make(for: design),
                                          isPremium: true, isInteractive: false)
                    .frame(width: size.width, height: size.height)
                    .containerShape(shape)
                    .background(DesignBackground(design: design))
                    .clipShape(shape)
                let renderer = ImageRenderer(content: widget)
                renderer.scale = 3
                let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
                attachment.name = "carte-noire-\(kind.rawValue)-\(Int(size.width))"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
        }
    }
}

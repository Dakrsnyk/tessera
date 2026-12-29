import XCTest
import SwiftUI
import WidgetKit
@testable import Ardane

/// « Carte Noire », taille moyenne : l'anneau et la barre des catégories vont à droite du chiffre (2026-12-22). Dans la
/// bande de 42 points sous le chiffre, « 43 % » dépassait de l'anneau et la barre cachait la ligne « décembre · 6 catégories ».
@MainActor
final class BlackCardMediumTests: XCTestCase {
    /// Images « carte-noire-… » dans report/tests/ : en français, à la taille des aperçus et à celle du plus petit iPhone.
    func testCapturesTheMediumWidgets() throws {
        for kind in [WidgetKind.savingsGoal, .caloriesLeft, .spendingByCategory, .allocation, .investments] {
            let design = try blackCard(kind)
            try capture(design, SamplePayload.make(for: design), name: kind.rawValue)
        }
    }

    /// « Placements » et « Répartition » tels qu'un utilisateur les remplit (2026-12-23) : un nom long, un gain de plus d'un
    /// million, un placement sans prix, des prix jamais chargés. La note de « Placements » passe alors sur deux lignes au
    /// plus petit iPhone.
    func testCapturesThePlacementsOfAPerson() throws {
        let holdings = [
            Holding(kind: .etf, name: "Vanguard S&P 500 UCITS ETF", symbol: "VFV", quantity: 12_000, costBasis: 480_000, manualPrice: 165.4),
            Holding(kind: .crypto, name: "Bitcoin", symbol: "bitcoin", quantity: 4.2, costBasis: 150_000),
            Holding(kind: .stock, name: "Exemple Inc.", symbol: "SANSPRIX", quantity: 100, costBasis: 82_000),
            Holding(kind: .cash, name: "Liquidités", symbol: "CAD", quantity: 21_500, costBasis: 21_500),
        ]
        for kind in [WidgetKind.investments, .allocation] {
            let design = try blackCard(kind)
            var payload = SamplePayload.make(for: design)
            payload.domains.portfolio.holdings = holdings
            try capture(design, payload, name: "\(kind.rawValue)-sans-prix")
            payload.domains.prices = PriceBook()
            try capture(design, payload, name: "\(kind.rawValue)-jamais-charge")
            if kind == .investments {
                // La note de deux lignes est bien celle que ces captures montrent.
                let note = try XCTUnwrap(MoneyTiles.investments(payload.domains, currency: "CAD").footnote)
                XCTAssertGreaterThan(note.count, 60)
                // « Épaisseur » du Studio au maximum : deux noms sous la barre au lieu de trois, jamais sur la note.
                var thick = design
                thick.style.chartThickness = 2.5
                try capture(thick, payload, name: "investments-barre-epaisse")
            }
        }
    }

    /// « 70 %, en crypto » : la légende nomme toujours la part dont parle le chiffre. Ailleurs, l'ordre ne change pas.
    func testTheLegendNamesTheLargestParts() {
        let parts = [10.0, 20, 70, 5].map { TileSegment(label: "\($0)", value: $0, colorHex: "3366FF") }
        XCTAssertEqual(SegmentsChart.named(parts, limit: 2, largest: true), [1, 2])
        XCTAssertEqual(SegmentsChart.named(parts, limit: 3, largest: true), [0, 1, 2])
        XCTAssertEqual(SegmentsChart.named(parts, limit: 2, largest: false), [0, 1])
        XCTAssertEqual(SegmentsChart.named(Array(parts.prefix(1)), limit: 3, largest: true), [0])
    }

    /// Les graphiques en demi-largeur les plus serrés, au plus petit iPhone (2026-12-29) : huit trimestres d'une grande
    /// société, des montants longs, quatre habitudes. Une image par style : « serre-… ».
    func testCapturesTheTightestCharts() throws {
        let looks = [("sombre", "dark"), ("noire", "prime-carte-noire"), ("hud", "jeu-hud"),
                     ("ocean", "nat-ocean"), ("jaune", "brut-jaune")]
        for (name, id) in looks {
            let look = try XCTUnwrap(StyleCatalog.look(id), id)
            var pictures: [UIImage] = []
            for kind in [WidgetKind.companyRevenue, .companySnapshot, .mrr, .revenueTrend, .weeklyVolume, .habits, .spendingByCategory] {
                let design = look.applied(to: WidgetDesign(kind: kind))
                var payload = SamplePayload.make(for: design)
                for index in payload.domains.companies.indices {
                    payload.domains.companies[index].quarterlyRevenue = (0..<8).map { quarter in
                        FinancialPeriod(label: "T\(quarter % 4 + 1) 20\(24 + quarter / 4)", end: Date(), value: 94_900_000_000 + Double(quarter) * 7_300_000_000)
                    }
                }
                pictures.append(try picture(design, payload, size: CGSize(width: 321, height: 148)))
            }
            let sheet = VStack(spacing: 6) { ForEach(pictures.indices, id: \.self) { Image(uiImage: pictures[$0]).resizable().frame(width: 321, height: 148) } }
                .padding(6).background(Color.gray)
            let renderer = ImageRenderer(content: sheet)
            renderer.scale = 2
            let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
            attachment.name = "serre-\(name)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    /// Les étiquettes des graphiques : un milliard s'écrit « G », et une étiquette longue prend plus de place qu'un jour.
    func testChartLabelsStayShort() {
        XCTAssertEqual(ChartText.short(94_900_000_000).last, "G")
        XCTAssertEqual(ChartText.short(94_900_000).last, "M")
        XCTAssertLessThan(ChartText.short(94_900_000_000).count, 6)
        XCTAssertEqual(ChartText.short(124_600_000_000), "125G")
        XCTAssertGreaterThan(ChartText.width("T1 24", size: 9), 18)
        XCTAssertLessThan(ChartText.width("L", size: 9), 18)
    }

    private func blackCard(_ kind: WidgetKind) throws -> WidgetDesign {
        try XCTUnwrap(StyleCatalog.look("prime-carte-noire")).applied(to: WidgetDesign(kind: kind))
    }

    private func capture(_ design: WidgetDesign, _ payload: WidgetPayload, name: String) throws {
        for size in [CGSize(width: 364, height: 170), CGSize(width: 321, height: 148)] {
            let attachment = XCTAttachment(image: try picture(design, payload, size: size))
            attachment.name = "carte-noire-\(name)-\(Int(size.width))"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    private func picture(_ design: WidgetDesign, _ payload: WidgetPayload, size: CGSize) throws -> UIImage {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        let widget = WidgetCanvas(design: design, family: .systemMedium, date: Date(), payload: payload,
                                  isPremium: true, isInteractive: false)
            .frame(width: size.width, height: size.height)
            .containerShape(shape)
            .background(DesignBackground(design: design))
            .clipShape(shape)
        let renderer = ImageRenderer(content: widget)
        renderer.scale = 3
        return try XCTUnwrap(renderer.uiImage)
    }
}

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

    /// La première et la dernière valeur d'une courbe : jamais sur la ligne (même un pic étroit), jamais l'une sur
    /// l'autre, toujours dans le cadre. Sans place, elles ne sont pas écrites.
    func testCurveValuesStayOffTheLine() {
        var spike = (0..<30).map { 1000 + 10 * Double($0) }
        spike[3] = 2000
        var series: [[Double]] = [spike, [2000, 2700, 2800, 2800, 1300, 3000, 1600], [2100, 2400, 2600, 2900, 3200, 3420],
                                  [3700, 1400, 0, 0, 0, 0, 0], [5, 5, 5], [-4, 3, -8, 2], [1, 9]]
        var seed: UInt64 = 7
        func random() -> Double {
            seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
            return Double(seed >> 40) / Double(1 << 24)
        }
        for count in [7, 12, 30, 60] {
            for _ in 0..<40 { series.append((0..<count).map { _ in 500 + 3000 * random() }) }
        }
        for values in series {
            for size in [CGSize(width: 128, height: 58), CGSize(width: 64, height: 42), CGSize(width: 290, height: 90), CGSize(width: 10, height: 8)] {
                let rect = CGRect(origin: .zero, size: size).insetBy(dx: 4, dy: 2)
                let texts = (ChartText.short(values[0]), ChartText.short(values[values.count - 1]))
                let places = SeriesLineChart.labelPlaces(values, first: texts.0, last: texts.1, in: rect, height: size.height)
                let boxes = [places.first.map { SeriesLineChart.labelBox(texts.0, at: $0) },
                             places.last.map { SeriesLineChart.labelBox(texts.1, at: $0) }].compactMap { $0 }
                let frame = CGRect(origin: .zero, size: size).insetBy(dx: -0.6, dy: -0.6)
                XCTAssertTrue(boxes.allSatisfy { frame.contains($0) }, "Une valeur sort du cadre : \(values)")
                if boxes.count == 2 { XCTAssertFalse(boxes[0].intersects(boxes[1]), "Les deux valeurs se chevauchent : \(values)") }
                let low = values.min() ?? 0, range = max((values.max() ?? 0) - low, 0.000_001)
                for step in 0...600 {
                    let position = Double(step) / 600 * Double(values.count - 1)
                    let index = min(Int(position), values.count - 2)
                    let value = values[index] + (values[index + 1] - values[index]) * (position - Double(index))
                    let point = CGPoint(x: rect.minX + CGFloat(step) / 600 * rect.width, y: rect.maxY - CGFloat((value - low) / range) * rect.height)
                    XCTAssertFalse(boxes.contains { $0.contains(point) }, "Une valeur est sur la ligne : \(values)")
                }
            }
        }
        // Une courbe simple garde ses deux valeurs ; une série d'un seul point n'en place aucune.
        let simple = SeriesLineChart.labelPlaces([2100, 2400, 2600, 2900, 3200, 3420], first: "2,1k", last: "3,4k",
                                                 in: CGRect(x: 4, y: 2, width: 120, height: 54), height: 58)
        XCTAssertNotNil(simple.first)
        XCTAssertNotNil(simple.last)
        XCTAssertNil(SeriesLineChart.labelPlaces([3], first: "3", last: "3", in: CGRect(x: 0, y: 0, width: 50, height: 50), height: 50).last)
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

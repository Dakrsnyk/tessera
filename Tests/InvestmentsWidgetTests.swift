import WidgetKit
import XCTest
@testable import Ardane

/// Requête du 2026-12-06 : le widget « Placements » de Finances, la couleur de chaque placement (la même sur la page et dans
/// les widgets) et l'ouverture de Finances › Placements au toucher d'un widget de placements.
@MainActor
final class InvestmentsWidgetTests: XCTestCase {
    private func holding(preferring index: Int, name: String = "Titre") -> Holding {
        var id = UUID()
        while PlacementColors.preferredIndex(for: id) != index { id = UUID() }
        return Holding(id: id, kind: .stock, name: name, symbol: name, quantity: 1, costBasis: 100)
    }

    private func temporaryStore() -> SharedStore {
        SharedStore(directory: FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true))
    }

    // MARK: Palette

    func testThePreferredShadeIsStableAndInThePalette() {
        let id = UUID(uuidString: "6F1C2A4E-8B3D-4C5E-9A70-1D2E3F405162")!
        XCTAssertEqual(PlacementColors.preferredIndex(for: id), PlacementColors.preferredIndex(for: id))
        XCTAssertTrue((0..<PlacementColors.palette.count).contains(PlacementColors.preferredIndex(for: id)))
        XCTAssertEqual(PlacementColors.palette.count, 9)
        XCTAssertEqual(PlacementColors.othersHex, "8A94A6")
    }

    func testNinePlacementsGetNineDistinctColours() {
        let holdings = (0..<9).map { _ in holding(preferring: 3) }
        let colors = PlacementColors.assignment(for: holdings)
        XCTAssertEqual(colors.count, 9)
        XCTAssertEqual(Set(colors.values).count, 9, "All the shades are used, none twice, even when every placement wants the same one")
        XCTAssertEqual(PlacementColors.assignment(for: holdings), colors, "Same portfolio, same colours")
    }

    func testAPlacementKeepsItsPreferredShadeWhenFree() {
        let first = holding(preferring: 2)
        let second = holding(preferring: 5)
        let colors = PlacementColors.assignment(for: [first, second])
        XCTAssertEqual(colors[first.id], PlacementColors.palette[2])
        XCTAssertEqual(colors[second.id], PlacementColors.palette[5])
        XCTAssertEqual(PlacementColors.hex(of: second, in: [first, second]), PlacementColors.palette[5])
    }

    func testARemovedPlacementOnlyChangesThoseItHadPushedAside() {
        let a = holding(preferring: 0)
        let b = holding(preferring: 4)
        let c = holding(preferring: 7)
        let clash = holding(preferring: 4)
        let before = PlacementColors.assignment(for: [a, b, clash, c])
        XCTAssertEqual(before[clash.id], PlacementColors.palette[5], "The next free shade after the one taken")
        let after = PlacementColors.assignment(for: [a, clash, c])
        XCTAssertEqual(after[a.id], before[a.id])
        XCTAssertEqual(after[c.id], before[c.id])
        XCTAssertEqual(after[clash.id], PlacementColors.palette[4], "Back to its preferred shade")
    }

    func testMoreThanNinePlacementsStartTheCycleAgain() {
        let holdings = (0..<11).map { _ in holding(preferring: 1) }
        let colors = PlacementColors.assignment(for: holdings)
        XCTAssertEqual(colors.count, 11)
        XCTAssertEqual(Set(holdings.prefix(9).compactMap { colors[$0.id] }).count, 9)
        XCTAssertEqual(colors[holdings[9].id], PlacementColors.palette[1], "The tenth starts again from its own shade")
    }

    // MARK: Tuile

    private func data(_ holdings: [Holding], prices: PriceBook = PriceBook()) -> DomainData {
        var data = DomainData()
        data.portfolio.holdings = holdings
        data.prices = prices
        return data
    }

    func testTheEmptyTileSendsToFinances() {
        let tile = MoneyTiles.investments(data([]), currency: "CAD")
        XCTAssertEqual(tile.empty?.message, tr("Ajoute tes placements dans Ardane, Finances › Placements."))
        XCTAssertEqual(tile.title, tr("Placements"))
    }

    func testASinglePlacementHasNoSegments() throws {
        let apple = Holding(kind: .stock, name: "Apple", symbol: "AAPL", quantity: 10, costBasis: 1_000)
        let tile = MoneyTiles.investments(data([apple], prices: PriceBook(prices: ["AAPL": 120])), currency: "CAD")
        XCTAssertNil(tile.empty)
        XCTAssertEqual(tile.value, TF.money(1_200, "CAD"))
        XCTAssertEqual(tile.visual, TileVisual.none, "One placement would be a bar of 100 %")
        XCTAssertEqual(tile.trend, true)
        XCTAssertEqual(tile.caption, Fmt.signedMoney(200, currency: "CAD", decimals: 0) + " (\(Fmt.signedPercent(20)))")
        XCTAssertEqual(tile.rows.count, 1)
    }

    func testSeveralPlacementsShowTheColoursOfThePalette() throws {
        let apple = Holding(kind: .stock, name: "Apple", symbol: "AAPL", quantity: 10, costBasis: 1_000)
        let coin = Holding(kind: .crypto, name: "Bitcoin", symbol: "bitcoin", quantity: 1, costBasis: 50_000)
        let unpriced = Holding(kind: .etf, name: "Fonds", symbol: "NOPE", quantity: 5, costBasis: 100)
        let holdings = [apple, coin, unpriced]
        let prices = PriceBook(prices: ["AAPL": 120, "bitcoin": 40_000])
        let colors = PlacementColors.assignment(for: holdings)

        let large = MoneyTiles.investments(data(holdings, prices: prices), currency: "CAD", isLarge: true)
        guard case let .segments(segments) = large.visual else { return XCTFail("The parts of the portfolio") }
        XCTAssertEqual(segments.count, 3)
        XCTAssertEqual(segments.first?.label, "Bitcoin", "The biggest first")
        XCTAssertEqual(segments.first?.colorHex, colors[coin.id])
        XCTAssertEqual(large.rows.compactMap(\.colorHex), segments.map(\.colorHex), "Lines and bar share the colours")
        XCTAssertEqual(large.rows.first(where: { $0.title == "Bitcoin" })?.detail, PriceChange.percent(-20))
        XCTAssertEqual(large.rows.first(where: { $0.title == "Fonds" })?.detail, tr("prix à renseigner"))
        XCTAssertEqual(large.trend, false, "A loss in total (1 200 + 40 000 + 100 against 51 100)")
        XCTAssertNotNil(large.footnote)

        let small = MoneyTiles.investments(data(holdings, prices: prices), currency: "CAD", isSmall: true)
        XCTAssertTrue(small.rows.isEmpty, "A small widget keeps the figure, the gain and the bar")
        XCTAssertEqual(small.visual, large.visual)
        XCTAssertEqual(small.inline, tr("Placements \(TF.money(41_300, "CAD"))"))
    }

    func testTheRingGroupsTheSmallestPlacementsInOthers() {
        let holdings = (0..<9).map { index in
            Holding(kind: .stock, name: "T\(index)", symbol: "S\(index)", quantity: 1, costBasis: 10)
        }
        let prices = PriceBook(prices: Dictionary(uniqueKeysWithValues: (0..<9).map { ("S\($0)", Double(100 - $0)) }))
        let tile = MoneyTiles.investments(data(holdings, prices: prices), currency: "CAD", isLarge: true)
        guard case let .segments(segments) = tile.visual else { return XCTFail("Segments") }
        XCTAssertEqual(segments.count, 8, "Seven placements then « Autres »")
        XCTAssertEqual(segments.last?.label, tr("Autres"))
        XCTAssertEqual(segments.last?.colorHex, PlacementColors.othersHex)
        XCTAssertEqual(tile.rows.count, 8)
    }

    func testThePortfolioWidgetUsesTheSameColours() {
        let apple = Holding(kind: .stock, name: "Apple", symbol: "AAPL", quantity: 10, costBasis: 1_000)
        let coin = Holding(kind: .crypto, name: "Bitcoin", symbol: "bitcoin", quantity: 1, costBasis: 50_000)
        let colors = PlacementColors.assignment(for: [apple, coin])
        let tile = MoneyTiles.portfolio(data([apple, coin], prices: PriceBook(prices: ["AAPL": 120, "bitcoin": 60_000])), currency: "CAD")
        XCTAssertEqual(tile.rows.first(where: { $0.title == "Apple" })?.colorHex, colors[apple.id])
        XCTAssertEqual(tile.rows.first(where: { $0.title == "Bitcoin" })?.colorHex, colors[coin.id])
    }

    // MARK: Catalogue

    func testTheWidgetIsInPlacementsAndInFinances() {
        let kind = WidgetKind.investments
        XCTAssertEqual(kind.space, .investing)
        XCTAssertEqual(kind.category, .investing)
        XCTAssertFalse(kind.isPremium)
        XCTAssertTrue(kind.families.contains(.accessoryRectangular) && kind.families.contains(.accessoryInline))
        XCTAssertTrue(SpaceCatalog.kinds(in: .investing).contains(kind))
        XCTAssertTrue(SpaceCatalog.kinds(in: .budget).contains(kind))
        XCTAssertEqual(SpaceCatalog.kinds(in: .budget).filter { $0 == kind }.count, 1)
        XCTAssertEqual(SpaceCatalog.kinds(in: .budget).dropFirst().first, kind, "Right after « Solde »")
        XCTAssertEqual(DataNeeds.needs(for: kind), DataNeeds.needs(for: .portfolio))
        XCTAssertTrue(LivePrices.follows(kind))
        XCTAssertTrue(TileFactory.isSensitive(kind), "Amounts are hidden on the locked iPhone")
        XCTAssertEqual(WidgetGroup.allCases.filter { $0.kinds.contains(kind) }, [.investing])
    }

    // MARK: Réunir des widgets

    /// « Placements » est montré dans Finances à côté de « Solde » : les deux se réunissent, mais Solde ne se mêle pas aux
    /// autres widgets de placements.
    func testPlacementsMergesWithSoldeAndWithItsOwnSpace() {
        XCTAssertTrue(Fusion.shareFamily([.balance, .investments]))
        XCTAssertTrue(Fusion.shareFamily([.investments, .portfolio]))
        XCTAssertFalse(Fusion.shareFamily([.balance, .portfolio]))
        XCTAssertFalse(Fusion.shareFamily([.balance, .investments, .portfolio]))
        XCTAssertTrue(ComboEditing.sameFamily(.balance, .investments))
        XCTAssertFalse(ComboEditing.sameFamily(.balance, .allocation))
        // « Va bien avec » du Studio, dans les deux sens.
        XCTAssertTrue(StudioPartRules.candidates(for: .investments).contains(.balance))
        XCTAssertTrue(StudioPartRules.candidates(for: .investments).contains(.portfolio))
        XCTAssertTrue(StudioPartRules.candidates(for: .balance).contains(.investments))
        XCTAssertFalse(StudioPartRules.candidates(for: .balance).contains(.portfolio))
    }

    // MARK: Toucher un widget

    func testAPlacementsWidgetOpensFinancesPlacements() {
        let store = temporaryStore()
        let model = AppModel(store: store)
        let router = Router()
        router.handle(.space(Space.investing.rawValue), model: model)
        XCTAssertEqual(router.tab, .home)
        XCTAssertEqual(router.homePath, [.app(.finances), .page(.financesInvestments)])
        router.handle(.space(Space.markets.rawValue), model: model)
        XCTAssertEqual(router.homePath, [.app(.finances), .page(.financesCompanies)])
        router.handle(.space(Space.budget.rawValue), model: model)
        XCTAssertEqual(router.homePath, [.app(.finances)], "The other spaces keep their behaviour")
    }
}

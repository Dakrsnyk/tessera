import UIKit
import XCTest
@testable import Ardane

/// The Store in the styles of the Studio: every style, wallpaper and icon named in the code exists.
@MainActor
final class StoreLooksTests: XCTestCase {
    func testEverySetupHasItsStyleItsWallpaperAndItsIcons() {
        let photos = Set(WallpaperCatalog.all.compactMap { wallpaper -> String? in
            if case let .photo(name) = wallpaper.style { return name }
            return nil
        })
        XCTAssertGreaterThanOrEqual(HomeSetupCatalog.all.count, 40)
        for setup in HomeSetupCatalog.all {
            XCTAssertTrue(setup.photo.map(photos.contains) == true, "\(setup.id): \(setup.photo ?? "no wallpaper")")
            XCTAssertNotNil(setup.photo.flatMap { UIImage(named: $0 + "-thumb") }, "\(setup.id): no thumbnail")
            for widget in setup.homeWidgets {
                XCTAssertNotNil(widget.look.flatMap { StyleCatalog.look($0) }, "\(setup.id): \(widget.look ?? "no style")")
            }
            for app in setup.dock + SetupApps.around(setup.tags[0]) {
                let name = app.packSymbol.flatMap { symbol in setup.pack?.picture(symbol) }
                XCTAssertNotNil(name.flatMap { UIImage(named: $0) }, "\(setup.id): \(app.symbol)")
            }
        }
        let used = HomeSetupCatalog.all.compactMap(\.photo)
        XCTAssertEqual(Set(used).count, used.count, "A wallpaper is used twice")
        // The old ids stay (favorites, links), and the ads keep the drawn screens.
        for id in ["creme", "aurore", "graphite", "neon", "minuit", "jade", "ocean", "espace", "vagues"] {
            XCTAssertNotNil(HomeSetupCatalog.setup(id), id)
            XCTAssertTrue(HomeSetupCatalog.classics.contains { $0.id == id }, id)
        }
    }

    /// A free Home Screen brings nothing Premium: neither its icons nor its wallpaper.
    func testFreeSetupsAreFreeWhole() {
        let free = HomeSetupCatalog.all.filter { !$0.isPremium }
        XCTAssertGreaterThanOrEqual(free.count, 4, "\(free.map(\.id))")
        for setup in free {
            XCTAssertFalse(setup.matchingPack.isPremium, setup.id)
            XCTAssertTrue(setup.homeWidgets.allSatisfy { $0.look.flatMap { StyleCatalog.look($0) }?.isFree == true }, setup.id)
            XCTAssertEqual(WallpaperCatalog.all.first { $0.style == .photo(setup.photo ?? "") }?.isPremium, false, setup.id)
        }
    }

    func testPacksAndCombosWearKnownStyles() {
        for pack in PackCatalog.all where pack.lookID != nil {
            XCTAssertNotNil(pack.look, pack.id)
            XCTAssertTrue(pack.isPremium, pack.id)
            XCTAssertFalse(pack.name.isEmpty, pack.id)
        }
        XCTAssertTrue(PackCatalog.all.contains { !$0.isPremium }, "Some packs stay free")
        for combo in StoreComboCatalog.all {
            if let id = combo.lookID { XCTAssertNotNil(StyleCatalog.look(id), combo.id) }
        }
        XCTAssertTrue(StoreComboCatalog.all.contains { !$0.isPremium }, "Some combinations stay free")
    }

    func testEveryCategoryHasLegibleStyles() {
        for id in StoreLooks.avoided { XCTAssertNotNil(StyleCatalog.look(id), id) }
        for category in WidgetCategory.allCases {
            let looks = StoreLooks.looks(for: category)
            XCTAssertGreaterThan(looks.count, 40, "\(category)")
            XCTAssertTrue(looks.allSatisfy { !StoreLooks.avoided.contains($0.id) })
        }
        for family in StyleCatalog.families {
            XCTAssertTrue(StoreLooks.sampleKind(for: family.id).families.contains(.systemSmall), family.id)
        }
    }

    /// A free look at every kind of widget stays in the Store.
    func testTemplatesKeepAFreeOnePerKind() {
        let dressed = TemplateCatalog.all.filter { StoreLooks.look(for: $0) != nil }
        XCTAssertGreaterThan(dressed.count, 40)
        let freeBefore = Set(TemplateCatalog.all.filter { !$0.isPremium }.map(\.kind))
        let freeNow = Set(TemplateCatalog.all.filter { !$0.isPremium && StoreLooks.look(for: $0) == nil }.map(\.kind))
        XCTAssertEqual(freeBefore, freeNow)
    }
}

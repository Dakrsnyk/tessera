import XCTest
@testable import Ardane

/// The Store's wallpapers: every one is distinct, each mood has its share, a third are free.
final class WallpaperCatalogTests: XCTestCase {
    func testEveryWallpaperHasItsOwnId() {
        let ids = WallpaperCatalog.all.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertGreaterThanOrEqual(ids.count, 27, "The photo collection (to grow to 200 and more)")
    }

    func testEveryMoodIsFilledAndHasFreeAndPremiumWallpapers() {
        XCTAssertGreaterThanOrEqual(WallpaperCatalog.categories.count, 5)
        for category in WallpaperCatalog.categories {
            let list = WallpaperCatalog.wallpapers(in: category)
            XCTAssertGreaterThanOrEqual(list.count, 3, "\(category)")
            XCTAssertTrue(list.contains { !$0.isPremium }, "\(category) has a free wallpaper")
            XCTAssertTrue(list.contains { $0.isPremium }, "\(category) has a Premium wallpaper")
            XCTAssertEqual(list.map(\.number), Array(1...list.count), "Numbered one to n, in order")
        }
    }

    func testAboutAThirdIsFree() {
        let all = WallpaperCatalog.all
        let free = all.filter { !$0.isPremium }.count
        XCTAssertGreaterThanOrEqual(Double(free) / Double(all.count), 0.25)
        XCTAssertLessThanOrEqual(Double(free) / Double(all.count), 0.5)
    }

    /// Every wallpaper is a picture « wp-photo-… » of the asset catalog, named once (the wallpapers drawn in code were
    /// removed the 2026-11-30).
    func testEveryWallpaperIsADistinctPicture() {
        var names: [String] = []
        for wallpaper in WallpaperCatalog.all {
            guard case .photo(let name) = wallpaper.style else { return XCTFail("\(wallpaper.id) is not a picture") }
            XCTAssertTrue(name.hasPrefix("wp-photo-"), name)
            names.append(name)
        }
        XCTAssertEqual(Set(names).count, names.count)
    }

    func testPalettesAreHexColors() {
        for wallpaper in WallpaperCatalog.all {
            XCTAssertFalse(wallpaper.palette.isEmpty, wallpaper.id)
            for color in wallpaper.palette {
                XCTAssertEqual(color.count, 6, "\(wallpaper.id): \(color)")
                XCTAssertNotNil(UInt32(color, radix: 16), "\(wallpaper.id): \(color)")
            }
        }
    }
}

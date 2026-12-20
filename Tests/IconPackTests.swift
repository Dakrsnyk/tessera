import XCTest
@testable import Ardane

/// The Store's icon packs: ten are free, every icon of every pack is in the app.
final class IconPackTests: XCTestCase {
    func testFortyPacksAndTenAreFree() {
        XCTAssertEqual(IconPack.allCases.count, 40)
        XCTAssertEqual(IconPack.allCases.filter { !$0.isPremium }.count, 10)
    }

    /// Every pack is in one mood only, and each mood starts with a free pack.
    func testEveryPackHasItsMood() {
        let packs = IconPackCategory.allCases.flatMap(\.packs)
        XCTAssertEqual(packs.count, IconPack.allCases.count)
        XCTAssertEqual(Set(packs), Set(IconPack.allCases))
        for category in IconPackCategory.allCases {
            XCTAssertEqual(category.packs.first?.isPremium, false, category.rawValue)
        }
    }

    func testEveryPictureIsInTheApp() {
        XCTAssertEqual(IconPackSymbol.allCases.count, 40)
        for pack in IconPack.allCases {
            XCTAssertNotNil(UIImage(named: pack.cover), pack.cover)
            for symbol in IconPackSymbol.allCases {
                let name = pack.picture(symbol)
                guard let image = UIImage(named: name) else {
                    XCTFail("\(name) is missing")
                    continue
                }
                XCTAssertEqual(image.size.width * image.scale, 512, name)
                XCTAssertEqual(image.size.height * image.scale, 512, name)
            }
        }
    }

    func testNamesAreDistinct() {
        XCTAssertEqual(Set(IconPack.allCases.map(\.name)).count, IconPack.allCases.count)
        XCTAssertEqual(Set(IconPackSymbol.allCases.map(\.title)).count, IconPackSymbol.allCases.count)
    }

    /// Light Home Screens get a pack of the same mood.
    func testHomeScreensHaveAMatchingPack() {
        XCTAssertEqual(IconPack.matching(.cream), .cream)
        XCTAssertEqual(IconPack.matching(.ocean), .ocean)
        XCTAssertEqual(IconPack.matching(.bureau), .blackMarble)
    }
}

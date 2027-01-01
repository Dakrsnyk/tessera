import XCTest
@testable import Ardane

/// « sur 500 $ » (an amount out of a limit) and « sur 3 mois » (a period) are two meanings of the same French words.
/// One shared translation once showed « over $500 », read as a budget that was exceeded.
final class AmountTranslationTests: XCTestCase {
    private func text(_ key: String, _ language: String) throws -> String {
        let path = try XCTUnwrap(Bundle.main.path(forResource: language, ofType: "lproj"), language)
        let bundle = try XCTUnwrap(Bundle(path: path), language)
        return bundle.localizedString(forKey: key, value: "missing", table: nil)
    }

    func testAnAmountOutOfALimitNeverReadsAsExceeded() throws {
        let expected = ["fr": "sur %@", "en": "of %@", "es": "de %@", "de": "von %@", "it": "su %@", "pt-BR": "de %@", "ja": "/ %@"]
        for (language, value) in expected {
            XCTAssertEqual(try text("sur %@", language), value, language)
        }
    }

    func testAPeriodKeepsItsOwnTranslation() throws {
        let expected = ["fr": "sur %@", "en": "over %@", "es": "en %@", "de": "über %@", "it": "su %@", "pt-BR": "em %@", "ja": "%@"]
        for (language, value) in expected {
            XCTAssertEqual(try text("sur %@ [period]", language), value, language)
        }
    }
}

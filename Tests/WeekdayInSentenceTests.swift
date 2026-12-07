import XCTest
@testable import Ardane

/// Jour de la semaine au milieu d'une phrase : la casse de la langue, jamais une minuscule forcée (« last Sunday », « dimanche dernier »).
final class WeekdayInSentenceTests: XCTestCase {
    private var sunday: Date {
        DateComponents(calendar: DateMath.calendar, timeZone: Fmt.timeZone, year: 2026, month: 12, day: 20, hour: 12).date!
    }

    func testSameDayAsTheTitleForm() {
        let word = Fmt.weekdayInSentence(sunday)
        XCTAssertFalse(word.isEmpty)
        XCTAssertEqual(word.lowercased(), Fmt.weekday(sunday).lowercased())
        XCTAssertEqual(word, Fmt.format(sunday, template: "EEEE"))
    }

    func testLanguageCase() {
        let word = Fmt.weekdayInSentence(sunday)
        if Localization.isFrench { XCTAssertEqual(word, "dimanche") }
        if Localization.language.hasPrefix("en") { XCTAssertEqual(word, "Sunday") }
        if Localization.language.hasPrefix("de") { XCTAssertEqual(word, "Sonntag") }
    }

    func testTimeOfNextEventIsTranslated() {
        XCTAssertFalse(tr("à \("10:41")").isEmpty)
        if !Localization.isFrench { XCTAssertFalse(tr("à \("10:41")").hasPrefix("à ")) }
    }
}

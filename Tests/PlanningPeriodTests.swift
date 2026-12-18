import XCTest
@testable import Ardane

/// The period of a weekly entry (2026-12-18): from a first day to a last day, « Toujours » without one.
final class PlanningPeriodTests: XCTestCase {
    private func day(_ key: String) -> Date { DateMath.date(fromKey: key)! }

    /// 2027-01-04 is a Monday.
    private func mondayClass() -> ClassSlot {
        ClassSlot(courseID: nil, weekday: 1, startMinute: 8 * 60, endMinute: 9 * 60)
    }

    func testWithoutPeriodItComesBackEveryWeekAsBefore() {
        let slot = mondayClass()
        XCTAssertTrue(slot.falls(on: day("2027-01-04")))
        XCTAssertTrue(slot.falls(on: day("2030-06-03")))
        XCTAssertEqual(slot.periodText, tr("Toujours"))
    }

    func testThePeriodLimitsTheWeeksBothEndsIncluded() {
        var slot = mondayClass()
        slot.periodStart = "2027-01-11"
        slot.periodEnd = "2027-01-25"
        XCTAssertFalse(slot.falls(on: day("2027-01-04")))
        XCTAssertTrue(slot.falls(on: day("2027-01-11")))
        XCTAssertTrue(slot.falls(on: day("2027-01-18")))
        XCTAssertTrue(slot.falls(on: day("2027-01-25")))
        XCTAssertFalse(slot.falls(on: day("2027-02-01")))
        XCTAssertNil(slot.resolved(on: day("2027-02-01")))
        XCTAssertFalse(slot.falls(on: day("2027-01-12")), "Still only on Mondays")
    }

    func testAnOpenEndedPeriod() {
        var slot = mondayClass()
        slot.periodStart = "2027-01-11"
        XCTAssertFalse(slot.falls(on: day("2027-01-04")))
        XCTAssertTrue(slot.falls(on: day("2028-01-10")))
    }

    func testOldSavedEntriesDecodeWithoutPeriodAndTheNewOnesKeepIt() throws {
        let old = #"{"weekday":1,"startMinute":480,"endMinute":540}"#.data(using: .utf8)!
        let decoded = try JSONDecoder().decode(ClassSlot.self, from: old)
        XCTAssertNil(decoded.periodStart)
        XCTAssertNil(decoded.periodEnd)

        var slot = mondayClass()
        slot.periodStart = "2027-01-11"
        slot.periodEnd = "2027-04-30"
        let again = try JSONDecoder().decode(ClassSlot.self, from: JSONEncoder().encode(slot))
        XCTAssertEqual(again.periodStart, "2027-01-11")
        XCTAssertEqual(again.periodEnd, "2027-04-30")

        let broken = #"{"weekday":1,"startMinute":480,"endMinute":540,"periodStart":"n'importe"}"#.data(using: .utf8)!
        XCTAssertNil(try JSONDecoder().decode(ClassSlot.self, from: broken).periodStart)
    }

    func testTheCalendarPicksTheStartThenTheEnd() {
        var picked = PeriodCalendarMath.pick(day("2027-01-11"), start: nil, end: nil)
        XCTAssertEqual(picked.start, day("2027-01-11"))
        XCTAssertNil(picked.end)
        picked = PeriodCalendarMath.pick(day("2027-04-30"), start: picked.start, end: picked.end)
        XCTAssertEqual(picked.end, day("2027-04-30"))
        // A third touch starts again.
        picked = PeriodCalendarMath.pick(day("2027-02-01"), start: picked.start, end: picked.end)
        XCTAssertEqual(picked.start, day("2027-02-01"))
        XCTAssertNil(picked.end)
        // A touch before the start moves the start.
        picked = PeriodCalendarMath.pick(day("2027-01-20"), start: picked.start, end: nil)
        XCTAssertEqual(picked.start, day("2027-01-20"))
        XCTAssertNil(picked.end)
    }

    func testTheMonthGridStartsOnTheRightColumn() {
        let grid = PeriodCalendarMath.grid(of: day("2027-02-15"))
        XCTAssertEqual(grid.compactMap { $0 }.count, 28)
        let lead = grid.prefix { $0 == nil }.count
        XCTAssertLessThan(lead, 7)
    }
}

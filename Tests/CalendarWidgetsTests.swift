import XCTest
import SwiftUI
import WidgetKit
@testable import Ardane

/// Les événements du calendrier Apple dans « Calendrier », « Ma semaine » et « Horaire », et les heures en 12 h (PDG, 2026-12-31).
@MainActor
final class CalendarWidgetsTests: XCTestCase {
    /// Septembre 2026 : le 14 est un lundi, le 16 un mercredi.
    private func at(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Date {
        DateMath.calendar.date(from: DateComponents(year: 2026, month: 9, day: day, hour: hour, minute: minute))!
    }

    private func event(_ title: String, _ start: Date, _ end: Date, allDay: Bool = false, hex: String = "FF6B57", place: String? = nil) -> EventSnapshot {
        EventSnapshot(id: title, title: title, start: start, end: end, isAllDay: allDay, colorHex: hex, location: place)
    }

    private let classes: StudentState = {
        var state = StudentState()
        let maths = Course(name: "Maths", colorHex: "3366FF"), chemistry = Course(name: "Chimie", colorHex: "2F8F7A")
        state.courses = [maths, chemistry]
        state.slots = [
            ClassSlot(courseID: maths.id, weekday: 1, startMinute: 9 * 60, endMinute: 11 * 60, room: "B-12"),
            ClassSlot(courseID: maths.id, weekday: 3, startMinute: 9 * 60, endMinute: 11 * 60, room: "B-12"),
            ClassSlot(courseID: chemistry.id, weekday: 4, startMinute: 13 * 60, endMinute: 16 * 60, room: "C-3"),
        ]
        return state
    }()

    private var events: [EventSnapshot] {
        [
            event("Maths", at(16, 9), at(16, 11), hex: "FF6B57"),
            event("Dentiste", at(16, 14), at(16, 15), place: "Clinique du Parc\n12, rue Principale"),
            event("Appel avec la banque", at(17, 14), at(17, 15), hex: "8C6CFF"),
            event("Anniversaire de Léa", at(18), at(19), allDay: true, hex: "F2A33A"),
            event("Concert", at(18, 21), at(19, 1), hex: "D6409F"),
            event("Réunion d'équipe", at(24, 9), at(24, 10), hex: "3366FF"),
        ]
    }

    private func payload(_ events: [EventSnapshot]?, _ state: StudentState? = nil, uses24: Bool = true) -> WidgetPayload {
        var payload = WidgetPayload()
        payload.domains.student = state ?? classes
        payload.calendar = events
        payload.settings.uses24HourClock = uses24
        return payload
    }

    private func tile(_ kind: WidgetKind, _ family: WidgetFamily, _ payload: WidgetPayload, now: Date) -> Tile {
        let design = WidgetDesign(kind: kind)
        return TileFactory.make(RenderContext(design: design, style: ResolvedStyle(design: design), family: family, date: now, payload: payload, isInteractive: false))
    }

    // MARK: Horaire

    func testTheDayShowsTheClassesAndTheCalendar() {
        let shown = tile(.timetable, .systemMedium, payload(events), now: at(16, 8))
        XCTAssertEqual(shown.rows.map(\.title), ["Maths", "Dentiste"], "Maths is in both: once")
        XCTAssertEqual(shown.rows.last?.value, "14:00")
        XCTAssertEqual(shown.rows.last?.detail, "Clinique du Parc", "The first line of the place only")
        XCTAssertEqual(shown.rows.last?.colorHex, "FF6B57")
        XCTAssertEqual(Set(shown.rows.map(\.id)).count, 2)
        XCTAssertEqual(shown, tile(.timetable, .systemMedium, payload(events), now: at(16, 8)), "The same ids at each drawing")
    }

    func testWithoutTheCalendarNothingChanges() {
        XCTAssertEqual(tile(.timetable, .systemMedium, payload(nil), now: at(16, 8)).rows.map(\.title), ["Maths"])
        let own = classes
        XCTAssertEqual(payload(nil, own).schedule(at: at(16)), own)
        XCTAssertEqual(tile(.timetable, .systemMedium, payload(nil, StudentState()), now: at(16)).empty?.message, StudentTiles.hint)
        let free = tile(.timetable, .systemMedium, payload([], StudentState()), now: at(16))
        XCTAssertNotEqual(free.empty?.message, StudentTiles.hint, "Linked: no course to add")
    }

    func testTheCalendarAloneFillsTheSchedule() {
        let day = tile(.timetable, .systemMedium, payload(events, StudentState()), now: at(18, 8))
        XCTAssertEqual(day.rows.map(\.title), ["Anniversaire de Léa", "Concert"])
        let lock = tile(.timetable, .accessoryRectangular, payload(events, StudentState()), now: at(16, 14, 30))
        XCTAssertTrue(lock.value.contains("Dentiste"))
        XCTAssertEqual(lock.caption, "14:00 – 15:00")
    }

    func testTheWeekPlacesTheEvents() throws {
        let shown = tile(.timetable, .systemLarge, payload(events), now: at(16, 8))
        guard case let .schedule(blocks, _, _, first, last) = shown.visual else { return XCTFail("The large widget shows the week") }
        XCTAssertEqual(first, 9 * 60)
        XCTAssertEqual(last, 24 * 60)
        let birthday = try XCTUnwrap(blocks.first { $0.title == "Anniversaire de Léa" })
        XCTAssertTrue(birthday.isWholeDay)
        XCTAssertEqual(blocks.filter { $0.title == "Concert" }.map(\.day), [4], "Its end after midnight doesn't open the grid at 0:00")
        // Thursday: the call falls during the class, side by side.
        let thursday = blocks.filter { $0.day == 3 }
        XCTAssertEqual(thursday.map(\.lanes), [2, 2])
        XCTAssertEqual(Set(thursday.map(\.lane)), [0, 1])
        XCTAssertEqual(blocks.filter { $0.day == 0 }.map(\.lanes), [1])
        XCTAssertFalse(blocks.contains { $0.title == "Réunion d'équipe" }, "Next week")
        // Only something next week: that day, not an empty grid.
        let later = tile(.timetable, .systemLarge, payload([events[5]], StudentState()), now: at(17, 12))
        XCTAssertEqual(later.rows.map(\.title), ["Réunion d'équipe"])
        // Half past midnight: the concert is still on.
        let night = tile(.timetable, .accessoryRectangular, payload(events), now: at(19, 0, 30))
        XCTAssertTrue(night.value.contains("Concert"))
    }

    func testThreePlacesAtMostSideBySide() {
        func block(_ start: Double, _ end: Double) -> ScheduleBlock { ScheduleBlock(day: 0, start: start, end: end, colorHex: "3366FF", title: "") }
        let four = ScheduleBlock.placed([block(0, 0.5), block(0.1, 0.5), block(0.2, 0.5), block(0.3, 0.5), block(0.5, 0.6)])
        XCTAssertEqual(four.map(\.lanes), [3, 3, 3, 3, 1])
        XCTAssertEqual(four.map(\.lane), [0, 1, 2, 2, 0])
    }

    // MARK: 12 h

    func testTheHoursFollowTheSetting() {
        guard case let .schedule(blocks, _, _, _, _) = tile(.timetable, .systemLarge, payload(events, uses24: false), now: at(16, 8)).visual else { return XCTFail("week") }
        XCTAssertEqual(blocks.first { $0.title == "Chimie" }?.time, "1:00")
        XCTAssertEqual(Fmt.hourMark(8 * 60, uses24Hour: true), "8h")
        XCTAssertEqual([0, 8, 12, 14, 24].map { Fmt.hourMark($0 * 60, uses24Hour: false) }, ["12 AM", "8 AM", "12 PM", "2 PM", "12 AM"])
        defer { Fmt.uses24HourClock = true }
        XCTAssertEqual(Fmt.clock(at(16, 14, 30)), "14:30")
        Fmt.uses24HourClock = false
        XCTAssertEqual(Fmt.clock(at(16, 14, 30)), "2:30 PM")
        XCTAssertEqual([0, 9 * 60, 13 * 60 + 5].map { Fmt.clock(minute: $0) }, ["12:00 AM", "9:00 AM", "1:05 PM"])
    }

    // MARK: Calendrier, Ma semaine

    func testTheMonthMarksTheDays() {
        let marks = CalendarDays.marks(events, month: at(16))
        XCTAssertEqual(marks[at(16)], ["FF6B57"], "Two events of one calendar: one dot")
        XCTAssertEqual(marks[at(18)], ["F2A33A", "D6409F"])
        XCTAssertEqual(marks[at(19)], ["D6409F"], "The all-day event stops at midnight, the concert goes past it")
        XCTAssertNil(marks[at(20)])
        let trip = event("Voyage", at(28), DateMath.calendar.date(byAdding: .day, value: 6, to: at(28))!, allDay: true)
        XCTAssertEqual(CalendarDays.marks([trip], month: at(16)).count, 3, "28, 29 and 30: not beyond the month")
    }

    func testWhatComesNext() {
        XCTAssertEqual(CalendarDays.next(events, at: at(16, 15)).map(\.title), ["Appel avec la banque", "Anniversaire de Léa", "Concert", "Réunion d'équipe"])
        XCTAssertEqual(CalendarDays.when(events[1], at: at(16, 8), uses24Hour: true), "14:00")
        XCTAssertTrue(CalendarDays.when(events[2], at: at(16, 8), uses24Hour: true).hasSuffix(" 14:00"))
        XCTAssertFalse(CalendarDays.when(events[5], at: at(16, 8), uses24Hour: true).hasPrefix("jeu"), "More than a week ahead: its date")
        XCTAssertEqual(CalendarDays.when(events[4], at: at(19, 0, 30), uses24Hour: true), tr("En cours"))
        let range = CalendarDays.range(around: at(30, 12))
        XCTAssertLessThanOrEqual(range.start, at(1))
        XCTAssertGreaterThan(range.end, DateMath.calendar.date(byAdding: .day, value: 8, to: at(30))!)
    }

    func testMyWeekShowsTheNextEvents() {
        let medium = tile(.weekView, .systemMedium, payload(events), now: at(16, 12))
        XCTAssertEqual(medium.detail, "Dentiste · 14:00")
        XCTAssertTrue(medium.rows.isEmpty, "Lines would hide the seven days")
        XCTAssertEqual(medium.weekMarks.map { $0 != nil }, [false, false, true, true, true, true, false])
        XCTAssertTrue(tile(.weekView, .systemSmall, payload(events), now: at(16, 12)).caption?.hasSuffix("14:00 · Dentiste") == true)
        XCTAssertTrue(tile(.weekView, .systemMedium, payload(nil), now: at(16, 12)).detail == nil)
    }

    /// Un événement d'une heure écrit toujours son nom, même dans une journée longue, sans couvrir son voisin (PDG, 2026-12-31).
    func testAShortEventAlwaysHasRoomForItsName() {
        func block(_ start: Double, _ end: Double) -> ScheduleBlock {
            ScheduleBlock(day: 0, start: start / 24, end: end / 24, colorHex: "3366FF", title: "")
        }
        // 24 heures sur 200 points : 8,3 points par heure.
        let named = ScheduleWeek.namedHeight
        let alone = ScheduleWeek.places([block(8, 9)], height: 200)[0]
        XCTAssertEqual(alone.height, named, accuracy: 0.01)
        XCTAssertEqual(alone.y, 200 / 3, accuracy: 0.01, "It starts at its hour")
        let last = ScheduleWeek.places([block(23, 24)], height: 200)[0]
        XCTAssertEqual(last.y + last.height, 200, accuracy: 0.01, "Never under the grid")
        XCTAssertEqual(last.height, named, accuracy: 0.01)
        let day = ScheduleWeek.places([block(7, 8), block(9, 10), block(10, 11), block(11, 13), block(13, 13.5)], height: 200)
        for (first, second) in zip(day, day.dropFirst()) {
            XCTAssertLessThanOrEqual(first.y + first.height, second.y + 0.01, "Never over the next one")
        }
        for place in day { XCTAssertGreaterThanOrEqual(place.height, named - 0.01, "Each one writes its name, even one after the other") }
        XCTAssertEqual(day[3].y + day[3].height, 200 * 13 / 24, accuracy: 0.01, "The long one gives its room and still ends at its hour")
        // Côte à côte : chacun garde son heure.
        let pair = ScheduleWeek.places(ScheduleBlock.placed([block(9, 10), block(9.5, 10.5)]), height: 200)
        XCTAssertEqual(pair[0].y, 75, accuracy: 0.01)
        XCTAssertEqual(pair[1].y, 200 * 9.5 / 24, accuracy: 0.01)
        // Une journée trop pleine pour tous les noms garde ses heures exactes, dans la grille.
        let full = ScheduleWeek.places((0..<24).map { block(Double($0), Double($0) + 1) }, height: 200)
        XCTAssertEqual(full[12].y, 100, accuracy: 0.01)
        XCTAssertLessThanOrEqual(full[23].y + full[23].height, 200.01)
        XCTAssertEqual(ScheduleWeek.places([block(9, 12)], height: 200)[0].height, 25, accuracy: 0.01, "A long event keeps its size")
        XCTAssertEqual(ScheduleWeek.lines(height: named, hasRoom: false).title, 1)
    }

    /// Deux colonnes, Minimal et Focus ne laissaient que la moitié de la largeur aux sept jours : l'Horaire en grand prend la verticale.
    func testTheWeekGridKeepsTheWholeWidthInTwoColumns() throws {
        func picture(_ layout: LayoutKind) throws -> Data {
            var design = WidgetDesign(kind: .timetable, format: .large)
            design.style.layout = layout
            let widget = WidgetCanvas(design: design, family: .systemLarge, date: at(16, 8), payload: payload(events), isPremium: true, isInteractive: false)
                .frame(width: 329, height: 345)
            return try XCTUnwrap(ImageRenderer(content: widget).uiImage?.pngData())
        }
        let whole = try picture(.vertical)
        for layout in LayoutKind.allCases {
            XCTAssertEqual(try picture(layout), whole, layout.rawValue)
        }
    }

    // MARK: Images « calendrier-… » dans report/tests/

    /// Six semaines (août 2026) et le plus petit iPhone : le mois et la liste doivent tenir.
    func testCapturesTheTightestMonth() throws {
        let now = DateMath.calendar.date(from: DateComponents(year: 2026, month: 8, day: 26, hour: 8))!
        let coming = (0..<5).map { index in
            event("Un rendez-vous au nom plutôt long numéro \(index)", now.addingTimeInterval(Double(index) * 86_400 + 3_600), now.addingTimeInterval(Double(index) * 86_400 + 7_200))
        }
        for id in ["nat-ocean", "prime-carte-noire", "luxe-guilloche"] {
            let design = try XCTUnwrap(StyleCatalog.look(id), id).applied(to: WidgetDesign(kind: .calendar))
            for (family, size) in [(WidgetFamily.systemLarge, CGSize(width: 321, height: 332)), (.systemSmall, CGSize(width: 148, height: 148))] {
                let widget = WidgetCanvas(design: design, family: family, date: now, payload: payload(coming), isPremium: true, isInteractive: false)
                    .frame(width: size.width, height: size.height).clipped()
                let renderer = ImageRenderer(content: widget)
                renderer.scale = 2
                let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
                attachment.name = "calendrier-serre-\(id)-\(family)"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
        }
    }

    /// La semaine du PDG (8 h à 21 h, un événement d'une heure, des demi-heures à la suite) sur le plus petit iPhone,
    /// dans les styles au plus grand chiffre.
    func testCapturesShortEvents() throws {
        let short = [
            event("Test 3", at(15, 13, 30), at(15, 17, 30)), event("Test", at(17, 19, 30), at(17, 21)), event("Test 2", at(18, 8, 30), at(18, 9, 30)),
            event("Appel", at(16, 10), at(16, 10, 30)), event("Réunion", at(16, 10, 30), at(16, 11), hex: "3366FF"), event("Déjeuner", at(16, 11), at(16, 12), hex: "2F8F7A"),
            event("Nouvel An", at(17), at(18), allDay: true), event("Fête", at(17), at(18), allDay: true),
        ]
        let large = StyleCatalog.all.sorted { $0.style.valueScale > $1.style.valueScale }.prefix(3).map(\.id)
        let size = CGSize(width: 321, height: 332)
        let pictures = try ([nil, "prime-carte-noire", "luxe-guilloche"] + large).map { (id: String?) -> UIImage in
            var design = WidgetDesign(kind: .timetable, format: .large)
            if let id { design = try XCTUnwrap(StyleCatalog.look(id), id).applied(to: design) }
            let renderer = ImageRenderer(content: WidgetCanvas(design: design, family: .systemLarge, date: at(16, 8), payload: payload(short, StudentState()), isPremium: true, isInteractive: false)
                .frame(width: size.width, height: size.height).background(DesignBackground(design: design)).clipped())
            renderer.scale = 2
            return try XCTUnwrap(renderer.uiImage)
        }
        let sheet = VStack(spacing: 8) {
            ForEach(0..<2, id: \.self) { line in
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { column in
                        Image(uiImage: pictures[line * 3 + column]).resizable().frame(width: size.width, height: size.height)
                    }
                }
            }
        }
        .padding(8).background(Color.gray)
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 1.5
        let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
        attachment.name = "calendrier-heure-courte"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    func testCaptures() throws {
        let ids = [nil, "nat-ocean", "prime-carte-noire", "jeu-hud", "brut-jaune", "luxe-guilloche"]
        let sizes: [(WidgetFamily, CGSize)] = [(.systemSmall, CGSize(width: 155, height: 155)), (.systemMedium, CGSize(width: 329, height: 155)),
                                               (.systemLarge, CGSize(width: 329, height: 345))]
        for kind in [WidgetKind.calendar, .weekView, .timetable] {
            for (family, size) in sizes where WidgetDesign(kind: kind).families.contains(family) {
                var pictures: [UIImage] = []
                for id in ids {
                    var design = WidgetDesign(kind: kind)
                    if let id { design = try XCTUnwrap(StyleCatalog.look(id), id).applied(to: design) }
                    // Le dernier style en 12 h.
                    let data = payload(events, uses24: id != ids.last)
                    let widget = WidgetCanvas(design: design, family: family, date: at(16, 8), payload: data, isPremium: true, isInteractive: false)
                        .frame(width: size.width, height: size.height).clipped()
                    let renderer = ImageRenderer(content: widget)
                    renderer.scale = 2
                    pictures.append(try XCTUnwrap(renderer.uiImage))
                }
                let sheet = VStack(spacing: 8) {
                    ForEach(0..<2, id: \.self) { line in
                        HStack(spacing: 8) {
                            ForEach(0..<3, id: \.self) { column in
                                Image(uiImage: pictures[line * 3 + column]).resizable().frame(width: size.width, height: size.height)
                            }
                        }
                    }
                }
                .padding(8).background(Color.gray)
                let renderer = ImageRenderer(content: sheet)
                renderer.scale = 1.5
                let attachment = XCTAttachment(image: try XCTUnwrap(renderer.uiImage))
                attachment.name = "calendrier-\(kind.rawValue)-\(family)"
                attachment.lifetime = .keepAlways
                add(attachment)
            }
        }
    }
}

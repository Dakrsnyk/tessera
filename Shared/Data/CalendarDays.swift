import CryptoKit
import Foundation

/// The events of the Apple calendar in the calendar widgets (« Calendrier », « Ma semaine », « Horaire »,
/// PDG 2026-12-31). Read only, never saved: they are merged at the moment of drawing.
extension EventSnapshot {
    /// Shown as « Journée »: an all-day event, or a timed one that lasts a full day or more.
    var fillsDays: Bool { isAllDay || end.timeIntervalSince(start) >= 86_400 }

    /// Whether some of it falls on that day (an event that ends at midnight is not on the next day).
    func touches(_ day: Date) -> Bool {
        let from = DateMath.startOfDay(day)
        guard start < DateMath.nextMidnight(after: day) else { return false }
        return end > from || (start == end && start >= from)
    }
}

enum CalendarDays {
    /// What the calendar widgets read: the month and the week of `now`, and at least the nine days to come.
    static func range(around now: Date) -> (start: Date, end: Date) {
        let month = DateMath.calendar.dateInterval(of: .month, for: now)
        let today = DateMath.startOfDay(now)
        let week = DateMath.week(containing: now).first ?? today
        let later = DateMath.calendar.date(byAdding: .day, value: 9, to: today) ?? now.addingTimeInterval(9 * 86_400)
        return (min(month?.start ?? today, week), max(month?.end ?? later, later))
    }

    /// The colors to mark under each day of the month (by start of day): one for each calendar, three at most.
    static func marks(_ events: [EventSnapshot], month date: Date) -> [Date: [String]] {
        guard let month = DateMath.calendar.dateInterval(of: .month, for: date) else { return [:] }
        var marks: [Date: [String]] = [:]
        for event in events where event.start < month.end && event.end >= month.start {
            var day = DateMath.startOfDay(max(event.start, month.start))
            while day < month.end, event.touches(day) {
                var colors = marks[day] ?? []
                if colors.count < 3, !colors.contains(event.colorHex) { colors.append(event.colorHex) }
                marks[day] = colors
                day = DateMath.nextMidnight(after: day)
            }
        }
        return marks
    }

    /// The events not over yet, today's first, those of the whole day before the others of the same day.
    static func next(_ events: [EventSnapshot], at now: Date, before limit: Date? = nil) -> [EventSnapshot] {
        let today = DateMath.startOfDay(now)
        func key(_ event: EventSnapshot) -> (Date, Int, Date) {
            (max(today, DateMath.startOfDay(event.start)), event.fillsDays ? 0 : 1, event.start)
        }
        return events.filter { $0.end > now && $0.start < (limit ?? .distantFuture) }.sorted { key($0) < key($1) }
    }

    /// « 14:00 » today, « jeu. 14:00 » this week, « 24 sept. 14:00 » later; « Aujourd'hui » or « jeu. » for a whole day;
    /// « En cours » for an event started before today.
    static func when(_ event: EventSnapshot, at now: Date, uses24Hour: Bool) -> String {
        let isToday = event.start < DateMath.nextMidnight(after: now)
        let day = Fmt.format(event.start, template: DateMath.daysBetween(now, event.start) < 7 ? "EEE" : "dMMM")
        if event.fillsDays { return isToday ? tr("Aujourd'hui") : day }
        if event.start < DateMath.startOfDay(now) { return tr("En cours") }
        let time = Fmt.time(event.start, uses24Hour: uses24Hour)
        return isToday ? time : "\(day) \(time)"
    }

    /// The events of the whole day on `day`, by title.
    static func wholeDay(_ events: [EventSnapshot], on day: Date) -> [EventSnapshot] {
        events.filter { $0.fillsDays && $0.touches(day) }.sorted { $0.title < $1.title }
    }

    /// The schedule of Ardane completed with the timed events of the Apple calendar, from this week to a week
    /// ahead. An event already entered in Ardane (same name, same start) is not doubled. `withNights`: the end of an
    /// evening, after midnight (until 6:00); left out of the week's grid, which would open at 0:00 for it.
    static func merged(_ state: StudentState, _ events: [EventSnapshot], at now: Date, withNights: Bool = true) -> StudentState {
        let today = DateMath.startOfDay(now)
        let first = DateMath.week(containing: now).first ?? today
        let days = (0..<16).compactMap { DateMath.calendar.date(byAdding: .day, value: $0, to: first) }
        var merged = state
        for day in days {
            let found = events.filter { !$0.fillsDays && $0.touches(day) }
            guard !found.isEmpty else { continue }
            let own = StudentMath.occurrences(state, on: day).map { ($0.slot.startMinute, folded(state.title(of: $0.slot))) }
            let midnight = DateMath.nextMidnight(after: day)
            for event in found {
                let from = event.start < day ? 0 : DateMath.minuteOfDay(event.start)
                let to = event.end >= midnight ? 24 * 60 : DateMath.minuteOfDay(event.end)
                if !withNights, event.start < day, to <= 6 * 60 { continue }
                if own.contains(where: { $0.0 == from && $0.1 == folded(event.title) }) { continue }
                var slot = ClassSlot(courseID: nil, weekday: FitnessMath.isoWeekday(day), startMinute: from, endMinute: max(from, to),
                                     room: place(event.location), kind: .appointment, title: event.title, date: day)
                slot.id = stableID("\(event.id)|\(event.start.timeIntervalSince1970)|\(DateMath.dayKey(day))")
                slot.colorHex = event.colorHex
                merged.slots.append(slot)
            }
        }
        return merged
    }

    /// The first line of a place: an address chosen in Calendar carries its street on the next lines.
    private static func place(_ location: String?) -> String {
        location?.split(whereSeparator: \.isNewline).first.map(String.init)?.trimmed ?? ""
    }

    private static func folded(_ title: String) -> String {
        title.trimmed.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// The same id at each drawing (an entry of the schedule is identified by a UUID, an event by a text).
    private static func stableID(_ text: String) -> UUID {
        let bytes = Array(SHA256.hash(data: Data(text.utf8)).prefix(16))
        return bytes.withUnsafeBytes { NSUUID(uuidBytes: $0.bindMemory(to: UInt8.self).baseAddress) as UUID }
    }
}

extension WidgetPayload {
    /// What « Horaire » shows: the entries of Ardane, and the events of the Apple calendar once it is linked.
    func schedule(at date: Date, withNights: Bool = true) -> StudentState {
        guard let calendar, !calendar.isEmpty else { return domains.student }
        return CalendarDays.merged(domains.student, calendar, at: date, withNights: withNights)
    }
}

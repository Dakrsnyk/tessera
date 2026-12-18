import Foundation

struct Course: Codable, Hashable, Identifiable {
    var id = UUID()
    var name: String
    var colorHex: String = "D6409F"
    var teacher: String = ""
    /// Credits (or coefficient) used to weight the overall average.
    var credits: Double = 3

    enum CodingKeys: String, CodingKey { case id, name, colorHex, teacher, credits }
}

extension Course {
    /// Tolerant decoding: a missing field takes its default (the encoded format is unchanged).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID())
        name = c.value(.name, "")
        colorHex = c.value(.colorHex, "D6409F")
        teacher = c.value(.teacher, "")
        credits = c.value(.credits, 3)
    }
}

/// How two course names are compared to know they are the same course: without case, accents, extra
/// spaces or punctuation (« Intro. à la bio » = « intro a la bio »). One rule for a course added by hand
/// and a course read from a timetable (photo, PDF), so a class is never listed twice.
enum CourseMatch {
    static func key(_ name: String) -> String {
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil).lowercased()
        let spaced = String(folded.unicodeScalars.map { CharacterSet.alphanumerics.contains($0) ? Character($0) : " " })
        return spaced.split(whereSeparator: { $0 == " " }).joined(separator: " ")
    }
}

extension StudentState {
    /// The course with the same name (see `CourseMatch`), if there is one.
    func course(matching name: String) -> Course? {
        let key = CourseMatch.key(name)
        guard !key.isEmpty else { return nil }
        return courses.first { CourseMatch.key($0.name) == key }
    }

    /// The course of that name: the one already there (it keeps its fields, only its empty ones are filled in),
    /// or a new one. Returns its id.
    @discardableResult
    mutating func ensureCourse(named name: String, teacher: String = "", colorHex: String? = nil) -> UUID {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanTeacher = teacher.trimmingCharacters(in: .whitespacesAndNewlines)
        if let found = course(matching: cleanName), let index = courses.firstIndex(where: { $0.id == found.id }) {
            if courses[index].teacher.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, !cleanTeacher.isEmpty {
                courses[index].teacher = cleanTeacher
            }
            return found.id
        }
        var created = Course(name: cleanName, teacher: cleanTeacher)
        if let colorHex, !colorHex.isEmpty { created.colorHex = colorHex }
        courses.append(created)
        return created.id
    }
}

/// What an entry of the week's schedule is: chosen by the person when adding it.
enum ScheduleKind: String, Codable, CaseIterable, Identifiable {
    case course, work, appointment, other
    var id: String { rawValue }

    var title: String {
        switch self {
        case .course: tr("Cours")
        case .work: tr("Travail")
        case .appointment: tr("Rendez-vous")
        case .other: tr("Autre événement")
        }
    }

    var symbol: String {
        switch self {
        case .course: "graduationcap.fill"
        case .work: "briefcase.fill"
        case .appointment: "person.2.fill"
        case .other: "star.fill"
        }
    }

    var colorHex: String {
        switch self {
        case .course: "D6409F"
        case .work: "3366FF"
        case .appointment: "F2A33A"
        case .other: "7FA33A"
        }
    }
}

/// An entry of the Planning schedule: a class (with its course) or another event (work, an
/// appointment…), every week or once on a date. Times are minutes after midnight.
struct ClassSlot: Codable, Hashable, Identifiable {
    var id = UUID()
    var courseID: UUID?
    /// ISO weekday, 1 = lundi … 7 = dimanche.
    var weekday: Int
    /// Other ISO weekdays of a weekly entry (« tous les lundis et mercredis »): `weekday` plus these. Empty = one day.
    var extraWeekdays: [Int] = []
    var startMinute: Int
    var endMinute: Int
    /// The place (a classroom for a class).
    var room: String = ""
    var kind: ScheduleKind = .course
    /// The name of an event that isn't a class (a class shows its course's name).
    var title: String = ""
    /// The day of an event that happens once; nil for an entry that comes back every week.
    var date: Date?
    /// The days (« yyyy-MM-dd ») a weekly entry doesn't take place: a class cancelled once.
    var skippedDays: [String] = []
    /// A color chosen for this entry (« RRGGBB »); nil = the color of its course or of its kind.
    var colorHex: String?
    /// What changes on one day of a weekly entry (« yyyy-MM-dd » → exception): « Examen » this Monday only.
    var overrides: [String: ClassOverride] = [:]
    /// Never saved: the title of the exception applied by `resolved(on:)`, shown instead of the course's name.
    var titleOverride: String = ""
    /// The first and last days (« yyyy-MM-dd ») of a weekly entry: a term, a semester. nil = no limit on that
    /// side (always, as before 2026-12-18: data saved earlier reads exactly as it did).
    var periodStart: String?
    var periodEnd: String?

    enum CodingKeys: String, CodingKey { case id, courseID, weekday, extraWeekdays, startMinute, endMinute, room, kind, title, date, skippedDays, colorHex, overrides, periodStart, periodEnd }

    init(courseID: UUID?, weekday: Int, startMinute: Int, endMinute: Int, room: String = "", kind: ScheduleKind = .course, title: String = "", date: Date? = nil) {
        self.courseID = courseID
        self.weekday = weekday
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.room = room
        self.kind = kind
        self.title = title
        self.date = date
    }

    /// Classes saved before the other kinds of events existed read as classes.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        courseID = try c.decodeIfPresent(UUID.self, forKey: .courseID)
        weekday = try c.decode(Int.self, forKey: .weekday)
        extraWeekdays = WeekdayRepeat.normalized((try? c.decodeIfPresent([Int].self, forKey: .extraWeekdays)) ?? [])
        startMinute = try c.decode(Int.self, forKey: .startMinute)
        endMinute = try c.decode(Int.self, forKey: .endMinute)
        room = try c.decodeIfPresent(String.self, forKey: .room) ?? ""
        kind = (try? c.decodeIfPresent(ScheduleKind.self, forKey: .kind)) ?? .course
        title = try c.decodeIfPresent(String.self, forKey: .title) ?? ""
        date = try c.decodeIfPresent(Date.self, forKey: .date)
        skippedDays = try c.decodeIfPresent([String].self, forKey: .skippedDays) ?? []
        colorHex = (try? c.decodeIfPresent(String.self, forKey: .colorHex)) ?? nil
        overrides = (try? c.decodeIfPresent([String: ClassOverride].self, forKey: .overrides)) ?? [:]
        periodStart = ClassSlot.validDayKey((try? c.decodeIfPresent(String.self, forKey: .periodStart)) ?? nil)
        periodEnd = ClassSlot.validDayKey((try? c.decodeIfPresent(String.self, forKey: .periodEnd)) ?? nil)
    }

    /// A day key that really is a date, or nil.
    private static func validDayKey(_ key: String?) -> String? {
        guard let key, DateMath.date(fromKey: key) != nil else { return nil }
        return key
    }

    /// Whether the entry falls on the day: on its date when it happens once, on its weekday otherwise
    /// (a day it was cancelled included), inside its period when it has one.
    func falls(on day: Date) -> Bool {
        if let date { return DateMath.isSameDay(date, day) }
        return isInPeriod(day) && WeekdayRepeat.occurs(on: day, weekdays: weekdays)
    }

    /// Whether the day is inside the period of a weekly entry (always true without a period). Day keys
    /// « yyyy-MM-dd » compare in calendar order.
    func isInPeriod(_ day: Date) -> Bool {
        let key = DateMath.dayKey(day)
        if let periodStart, key < periodStart { return false }
        if let periodEnd, key > periodEnd { return false }
        return true
    }

    /// The period as read: « Toujours », « Du 6 janv. au 24 avr. », « À partir du 6 janv. », « Jusqu'au 24 avr. ».
    var periodText: String {
        let start = periodStart.flatMap(DateMath.date(fromKey:))
        let end = periodEnd.flatMap(DateMath.date(fromKey:))
        switch (start, end) {
        case let (start?, end?): return tr("Du \(Fmt.shortDay(start)) au \(Fmt.shortDay(end))")
        case let (start?, nil): return tr("À partir du \(Fmt.shortDay(start))")
        case let (nil, end?): return tr("Jusqu'au \(Fmt.shortDay(end))")
        default: return tr("Toujours")
        }
    }

    /// Every ISO weekday of a weekly entry, Monday first: `weekday` and the days added to it.
    var weekdays: [Int] { WeekdayRepeat.normalized([weekday] + extraWeekdays) }

    /// The day or days of a weekly entry, as read: « Lundi », or « Tous les lundis et mercredis ».
    var weekdaysText: String {
        let days = weekdays
        return days.count > 1 ? WeekdayRepeat.summary(days) : WeekdayRepeat.name(of: weekday)
    }

    /// Whether a weekly entry is cancelled on that day.
    func isCancelled(on day: Date) -> Bool {
        date == nil && skippedDays.contains(DateMath.dayKey(day))
    }

    /// THE function every display uses: the entry as it really is on that day. nil when it doesn't fall
    /// on it or is cancelled that day; otherwise a copy with the day's exception applied (title, times,
    /// place, color). The other days and the stored entry are untouched.
    func resolved(on day: Date) -> ClassSlot? {
        guard falls(on: day), !isCancelled(on: day) else { return nil }
        return applyingOverride(on: day)
    }

    /// Same as `resolved(on:)` but a cancelled day still gives its entry (to show it crossed out).
    func applyingOverride(on day: Date) -> ClassSlot? {
        guard falls(on: day) else { return nil }
        var result = self
        guard date == nil, let exception = overrides[DateMath.dayKey(day)] else { return result }
        if let newTitle = exception.title?.trimmed, !newTitle.isEmpty {
            result.title = newTitle
            result.titleOverride = newTitle
        }
        let start = exception.startMinute ?? startMinute
        let end = exception.endMinute ?? endMinute
        if start >= 0, end <= 24 * 60, end > start {
            result.startMinute = start
            result.endMinute = end
        }
        if let room = exception.room { result.room = room }
        if let hex = exception.colorHex, !hex.isEmpty { result.colorHex = hex }
        return result
    }

    /// The exception that turns `self` into `edited` on one day (only what differs); nil when nothing differs.
    func override(making edited: ClassSlot) -> ClassOverride? {
        var exception = ClassOverride()
        let newTitle = edited.title.trimmed
        if newTitle != title.trimmed, !(kind == .course && newTitle.isEmpty) { exception.title = newTitle }
        if edited.startMinute != startMinute { exception.startMinute = edited.startMinute }
        if edited.endMinute != endMinute { exception.endMinute = edited.endMinute }
        if edited.room != room { exception.room = edited.room }
        if edited.colorHex != colorHex { exception.colorHex = edited.colorHex }
        return exception.isEmpty ? nil : exception
    }
}

/// What changes on one day of a weekly entry. A field left nil stays as the series has it.
struct ClassOverride: Codable, Hashable {
    var title: String?
    var startMinute: Int?
    var endMinute: Int?
    var room: String?
    var colorHex: String?

    enum CodingKeys: String, CodingKey { case title, startMinute, endMinute, room, colorHex }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? nil
        startMinute = (try? c.decodeIfPresent(Int.self, forKey: .startMinute)) ?? nil
        endMinute = (try? c.decodeIfPresent(Int.self, forKey: .endMinute)) ?? nil
        room = (try? c.decodeIfPresent(String.self, forKey: .room)) ?? nil
        colorHex = (try? c.decodeIfPresent(String.self, forKey: .colorHex)) ?? nil
    }

    var isEmpty: Bool { title == nil && startMinute == nil && endMinute == nil && room == nil && colorHex == nil }
}

struct Exam: Codable, Hashable, Identifiable {
    var id = UUID()
    var courseID: UUID?
    var title: String
    var date: Date
    var room: String = ""
    /// Minutes of revision the student aims at before the exam (nil: no goal set). Added 2026-11-17, optional.
    var studyGoalMinutes: Int?

    enum CodingKeys: String, CodingKey { case id, courseID, title, date, room, studyGoalMinutes }
}

extension Exam {
    /// Tolerant decoding: a missing field takes its default (the encoded format is unchanged).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID())
        courseID = c.optional(.courseID)
        title = c.value(.title, "")
        date = c.value(.date, Date())
        room = c.value(.room, "")
        studyGoalMinutes = c.optional(.studyGoalMinutes)
    }
}

struct Assignment: Codable, Hashable, Identifiable {
    var id = UUID()
    var courseID: UUID?
    var title: String
    var due: Date
    var isDone = false

    enum CodingKeys: String, CodingKey { case id, courseID, title, due, isDone }
}

extension Assignment {
    /// Tolerant decoding: a missing field takes its default (the encoded format is unchanged).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID())
        courseID = c.optional(.courseID)
        title = c.value(.title, "")
        due = c.value(.due, Date())
        isDone = c.value(.isDone, false)
    }
}

struct Grade: Codable, Hashable, Identifiable {
    var id = UUID()
    var courseID: UUID?
    var title: String
    var score: Double
    var maxScore: Double = 100
    /// Weight of this evaluation within its course (percent of the final grade).
    var weight: Double = 10

    var ratio: Double { maxScore > 0 ? score / maxScore : 0 }

    enum CodingKeys: String, CodingKey { case id, courseID, title, score, maxScore, weight }
}

extension Grade {
    /// Tolerant decoding: a missing field takes its default (the encoded format is unchanged).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID())
        courseID = c.optional(.courseID)
        title = c.value(.title, "")
        score = c.value(.score, 0)
        maxScore = c.value(.maxScore, 100)
        weight = c.value(.weight, 10)
    }
}

/// A flashcard reviewed with a Leitner schedule: a known card moves up a box and comes back later.
struct Flashcard: Codable, Hashable, Identifiable {
    var id = UUID()
    var deck: String = tr("Général")
    var front: String
    var back: String
    var box: Int = 1
    var due = Date()

    enum CodingKeys: String, CodingKey { case id, deck, front, back, box, due }
}

extension Flashcard {
    /// Tolerant decoding: a missing field takes its default (the encoded format is unchanged).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = c.value(.id, UUID())
        deck = c.value(.deck, tr("Général"))
        front = c.value(.front, "")
        back = c.value(.back, "")
        box = c.value(.box, 1)
        due = c.value(.due, Date())
    }
}

struct StudySession: Codable, Hashable {
    var date: Date
    var minutes: Int
    var courseID: UUID?

    enum CodingKeys: String, CodingKey { case date, minutes, courseID }
}

extension StudySession {
    /// Tolerant decoding: a missing field takes its default (the encoded format is unchanged).
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        date = c.value(.date, Date())
        minutes = c.value(.minutes, 0)
        courseID = c.optional(.courseID)
    }
}

struct StudentState: Codable, Hashable {
    var courses: [Course] = []
    var slots: [ClassSlot] = []
    var exams: [Exam] = []
    var assignments: [Assignment] = []
    var grades: [Grade] = []
    var cards: [Flashcard] = []
    var sessions: [StudySession] = []
    var semesterStart: Date?
    var semesterEnd: Date?
    var weeklyStudyGoalHours: Double = 10
    /// Whether the flashcard widget currently shows the answer.
    var isCardRevealed = false
    /// A study timer under way (kept when the app closes).
    var timerStart: Date?
    var timerCourseID: UUID?

    enum CodingKeys: String, CodingKey {
        case courses, slots, exams, assignments, grades, cards, sessions, semesterStart, semesterEnd, weeklyStudyGoalHours, isCardRevealed, timerStart, timerCourseID
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        courses = c.value(.courses, [])
        slots = c.value(.slots, [])
        exams = c.value(.exams, [])
        assignments = c.value(.assignments, [])
        grades = c.value(.grades, [])
        cards = c.value(.cards, [])
        sessions = c.value(.sessions, [])
        semesterStart = c.optional(.semesterStart)
        semesterEnd = c.optional(.semesterEnd)
        weeklyStudyGoalHours = c.value(.weeklyStudyGoalHours, 10)
        isCardRevealed = c.value(.isCardRevealed, false)
        timerStart = c.optional(.timerStart)
        timerCourseID = c.optional(.timerCourseID)
    }

    /// What a schedule entry is called: its course for a class, its own name for another event.
    func title(of slot: ClassSlot) -> String {
        if !slot.titleOverride.isEmpty { return slot.titleOverride }
        if slot.kind == .course { return course(slot.courseID)?.name ?? tr("Cours") }
        return slot.title.trimmed.isEmpty ? slot.kind.title : slot.title
    }

    /// Its color: the course's for a class, the kind's for another event.
    func colorHex(of slot: ClassSlot) -> String {
        let hex: String
        if let chosen = slot.colorHex, !chosen.isEmpty {
            hex = chosen
        } else {
            hex = slot.kind == .course ? (course(slot.courseID)?.colorHex ?? ScheduleKind.course.colorHex) : slot.kind.colorHex
        }
        #if DEBUG
        if let swapped = Self.adCourseColors?[hex.uppercased()] { return swapped }
        #endif
        return hex
    }

    #if DEBUG
    /// Ad captures only (`-screenshotCourseColors forest`, export `courses=forest`): the demo courses drawn in other
    /// colors, so the schedule matches the Home Screen it lands on (the Planning ad, in the greens of « Forêt »).
    /// Only how they are drawn: the saved courses keep their colors.
    static var adCourseColors: [String: String]?

    /// The demo courses' colors (SampleData: math, biology, history, English) and what they become.
    static func adCourseColors(named name: String) -> [String: String]? {
        switch name {
        case "forest": ["3366FF": "3F7A3A", "D6409F": "6E9A2E", "F2A33A": "8A8F3A", "1E9E75": "2F6B55"]
        case "forestSage": ["3366FF": "2E6B47", "D6409F": "7FA33A", "F2A33A": "4F8A3C", "1E9E75": "5B8C74"]
        // One palette per widget style (2026-11-10: the courses in the tones of the style they are shown in; never a
        // near-white block, the text on a block is white).
        case "ink": ["3366FF": "1C1C1E", "D6409F": "48484A", "F2A33A": "6E6E73", "1E9E75": "8E8E93"]
        case "mono": ["3366FF": "6E6E73", "D6409F": "8E8E93", "F2A33A": "48484A", "1E9E75": "5C5C61"]
        case "peach": ["3366FF": "E0957B", "D6409F": "C97B84", "F2A33A": "D4A373", "1E9E75": "A98467"]
        case "rose": ["3366FF": "D6608C", "D6409F": "B565A7", "F2A33A": "E88BA8", "1E9E75": "9D6BC9"]
        case "indigo": ["3366FF": "4F46E5", "D6409F": "6366F1", "F2A33A": "818CF8", "1E9E75": "3730A3"]
        case "steel": ["3366FF": "4A6FA5", "D6409F": "6C8EBF", "F2A33A": "5578A8", "1E9E75": "7F9CC6"]
        // The « planning » Home Screen in other color harmonies (HomeSetupCatalog.planningHarmonies).
        case "ocean": ["3366FF": "2F6FA8", "D6409F": "3FA7C4", "F2A33A": "2E8C8C", "1E9E75": "4F86C6"]
        case "sand": ["3366FF": "B5652F", "D6409F": "D08A4E", "F2A33A": "A9744F", "1E9E75": "C9955E"]
        // Harmonious schedules (PDG, 2026-12-13: the course colors of the schedule must be cohesive): four distinct hues at
        // the same muted saturation and lightness, white text readable on each.
        case "harmonie": ["3366FF": "3E6A8A", "D6409F": "8A5A84", "F2A33A": "C0714A", "1E9E75": "5E8C6A"]
        case "harmonieDouce": ["3366FF": "5B7DB1", "D6409F": "A8739A", "F2A33A": "C99257", "1E9E75": "6E9E86"]
        default: nil
        }
    }
    #endif

    func course(_ id: UUID?) -> Course? {
        guard let id else { return nil }
        return courses.first { $0.id == id }
    }

    mutating func toggleAssignment(_ id: UUID) {
        guard let index = assignments.firstIndex(where: { $0.id == id }) else { return }
        assignments[index].isDone.toggle()
    }

    /// Grades the card due now; a known card is pushed back 1, 2, 4, 8 or 16 days.
    mutating func gradeDueCard(known: Bool, at date: Date = Date()) {
        guard let card = StudentMath.dueCard(self, at: date), let index = cards.firstIndex(where: { $0.id == card.id }) else { return }
        let box = known ? min(5, cards[index].box + 1) : 1
        cards[index].box = box
        let days = known ? [1, 2, 4, 8, 16][box - 1] : 0
        let next = DateMath.calendar.date(byAdding: .day, value: days, to: date) ?? date
        cards[index].due = known ? DateMath.startOfDay(next) : date.addingTimeInterval(10 * 60)
        isCardRevealed = false
    }

    mutating func logStudy(minutes: Int, courseID: UUID?, at date: Date = Date()) {
        sessions.append(StudySession(date: date, minutes: minutes, courseID: courseID))
        let cutoff = date.addingTimeInterval(-200 * 86_400)
        sessions.removeAll { $0.date < cutoff }
    }

    mutating func startTimer(courseID: UUID?, at date: Date = Date()) {
        timerStart = date
        timerCourseID = courseID
    }

    /// Stops the timer and logs the time studied (a minute at least, four hours at most). Returns
    /// the minutes logged, 0 when too short to count.
    @discardableResult
    mutating func stopTimer(at date: Date = Date()) -> Int {
        defer {
            timerStart = nil
            timerCourseID = nil
        }
        guard let start = timerStart else { return 0 }
        let minutes = min(240, Int(date.timeIntervalSince(start) / 60))
        guard minutes >= 1 else { return 0 }
        logStudy(minutes: minutes, courseID: timerCourseID, at: date)
        return minutes
    }

    /// Removes a course with its place in the timetable; its grades, exams and homework stay, without a course.
    mutating func deleteCourse(_ id: UUID) {
        courses.removeAll { $0.id == id }
        slots.removeAll { $0.courseID == id }
        for index in grades.indices where grades[index].courseID == id { grades[index].courseID = nil }
        for index in exams.indices where exams[index].courseID == id { exams[index].courseID = nil }
        for index in assignments.indices where assignments[index].courseID == id { assignments[index].courseID = nil }
        for index in sessions.indices where sessions[index].courseID == id { sessions[index].courseID = nil }
    }

    /// Cancels a weekly entry on one day only, or brings it back that day.
    mutating func setCancelled(_ cancelled: Bool, slot id: UUID, on day: Date) {
        guard let index = slots.firstIndex(where: { $0.id == id }) else { return }
        let key = DateMath.dayKey(day)
        slots[index].skippedDays.removeAll { $0 == key }
        if cancelled { slots[index].skippedDays.append(key) }
    }

    /// Deletes one occurrence of a weekly entry (its other days stay); a one-off event is removed.
    mutating func deleteOccurrence(slot id: UUID, on day: Date) {
        guard let index = slots.firstIndex(where: { $0.id == id }) else { return }
        guard slots[index].date == nil else { slots.remove(at: index); return }
        let key = DateMath.dayKey(day)
        slots[index].overrides[key] = nil
        if !slots[index].skippedDays.contains(key) { slots[index].skippedDays.append(key) }
    }

    /// Deletes the whole series (or the one-off event).
    mutating func deleteSeries(slot id: UUID) {
        slots.removeAll { $0.id == id }
    }

    /// Sets (or clears, with nil) the exception of one day of a weekly entry.
    mutating func setOverride(_ exception: ClassOverride?, slot id: UUID, on day: Date) {
        guard let index = slots.firstIndex(where: { $0.id == id }), slots[index].date == nil else { return }
        let key = DateMath.dayKey(day)
        if let exception, !exception.isEmpty { slots[index].overrides[key] = exception } else { slots[index].overrides[key] = nil }
    }
}

enum StudentMath {
    struct ClassOccurrence: Hashable {
        /// The entry as it is that day (exception applied): what every display reads.
        let slot: ClassSlot
        let start: Date
        let end: Date
        /// The stored entry (without the day's exception): what an editor opens.
        let base: ClassSlot

        init(slot: ClassSlot, start: Date, end: Date, base: ClassSlot? = nil) {
            self.slot = slot
            self.start = start
            self.end = end
            self.base = base ?? slot
        }

        /// A weekly entry that doesn't take place this time.
        var isCancelled: Bool { base.skippedDays.contains(DateMath.dayKey(start)) }
    }

    /// What the day holds: the weekly entries of its weekday and the events of its date. A weekly
    /// entry cancelled that day is left out, unless asked for (to show it crossed out and bring it back).
    static func occurrences(_ state: StudentState, on day: Date, includingCancelled: Bool = false) -> [ClassOccurrence] {
        // Wall-clock times of that day: 9:00 stays 9:00 on the days the clocks change.
        state.slots.compactMap { base -> ClassOccurrence? in
            guard let slot = base.applyingOverride(on: day) else { return nil }
            return ClassOccurrence(
                slot: slot,
                start: DateMath.date(on: day, minute: slot.startMinute),
                end: DateMath.date(on: day, minute: slot.endMinute),
                base: base
            )
        }
        .filter { includingCancelled || !$0.isCancelled }
        .sorted { $0.start < $1.start }
    }

    /// The class in progress or the next one, looking up to a week ahead (classes only, not the
    /// other events of the schedule).
    static func nextClass(_ state: StudentState, at date: Date) -> ClassOccurrence? {
        for offset in 0..<8 {
            guard let day = DateMath.calendar.date(byAdding: .day, value: offset, to: date) else { continue }
            if let next = occurrences(state, on: day).first(where: { $0.end > date && $0.slot.kind == .course }) { return next }
        }
        return nil
    }

    /// The event in progress or the next one of ANY kind (class, work, appointment, other), looking up to a week ahead.
    static func nextEvent(_ state: StudentState, at date: Date) -> ClassOccurrence? {
        for offset in 0..<8 {
            guard let day = DateMath.calendar.date(byAdding: .day, value: offset, to: date) else { continue }
            if let next = occurrences(state, on: day).first(where: { $0.end > date && $0.end > $0.start }) { return next }
        }
        return nil
    }

    static func nextExam(_ state: StudentState, at date: Date) -> Exam? {
        state.exams.filter { $0.date > date }.min { $0.date < $1.date }
    }

    static func openAssignments(_ state: StudentState) -> [Assignment] {
        state.assignments.filter { !$0.isDone }.sorted { $0.due < $1.due }
    }

    /// Weighted average of a course in percent, or nil without grades.
    static func courseAverage(_ state: StudentState, course: UUID?) -> Double? {
        let grades = state.grades.filter { $0.courseID == course }
        let weight = grades.reduce(0) { $0 + $1.weight }
        guard weight > 0 else { return nil }
        return grades.reduce(0) { $0 + $1.ratio * $1.weight } / weight * 100
    }

    /// Average across courses, weighted by credits.
    static func overallAverage(_ state: StudentState) -> Double? {
        var total = 0.0
        var credits = 0.0
        for course in state.courses {
            guard let average = courseAverage(state, course: course.id) else { continue }
            total += average * course.credits
            credits += course.credits
        }
        if credits == 0, let loose = courseAverage(state, course: nil) { return loose }
        return credits > 0 ? total / credits : nil
    }

    static func semesterProgress(_ state: StudentState, at date: Date) -> Double? {
        guard let start = state.semesterStart, let end = state.semesterEnd, end > start else { return nil }
        return min(1, max(0, date.timeIntervalSince(start) / end.timeIntervalSince(start)))
    }

    static func studyMinutes(_ state: StudentState, weekOf date: Date) -> Double {
        guard let week = DateMath.calendar.dateInterval(of: .weekOfYear, for: date) else { return 0 }
        return Double(state.sessions.filter { week.contains($0.date) }.reduce(0) { $0 + $1.minutes })
    }

    static func studyByDay(_ state: StudentState, weekOf date: Date) -> [Double] {
        DateMath.week(containing: date).map { day in
            Double(state.sessions.filter { DateMath.isSameDay($0.date, day) }.reduce(0) { $0 + $1.minutes })
        }
    }

    static func dueCard(_ state: StudentState, at date: Date) -> Flashcard? {
        state.cards.filter { $0.due <= date }.min { $0.due < $1.due }
    }

    static func dueCount(_ state: StudentState, at date: Date) -> Int {
        state.cards.filter { $0.due <= date }.count
    }

    // MARK: Mini-app

    static func upcomingExams(_ state: StudentState, at date: Date) -> [Exam] {
        state.exams.filter { $0.date > date }.sorted { $0.date < $1.date }
    }

    static func pastExams(_ state: StudentState, at date: Date) -> [Exam] {
        state.exams.filter { $0.date <= date }.sorted { $0.date > $1.date }
    }

    /// Homework still to do, split into late, due within seven days and later.
    struct AssignmentGroups: Hashable {
        var late: [Assignment] = []
        var thisWeek: [Assignment] = []
        var later: [Assignment] = []
        var isEmpty: Bool { late.isEmpty && thisWeek.isEmpty && later.isEmpty }
    }

    static func assignmentGroups(_ state: StudentState, at date: Date) -> AssignmentGroups {
        var groups = AssignmentGroups()
        let week = date.addingTimeInterval(7 * 86_400)
        for assignment in openAssignments(state) {
            if assignment.due < date { groups.late.append(assignment) } else if assignment.due <= week { groups.thisWeek.append(assignment) } else { groups.later.append(assignment) }
        }
        return groups
    }

    /// Minutes studied in a period, all courses together.
    static func studyMinutes(_ state: StudentState, from start: Date, to end: Date) -> Int {
        state.sessions.filter { $0.date >= start && $0.date < end }.reduce(0) { $0 + $1.minutes }
    }

    /// Minutes studied in a period for one course (nil: time logged without a course).
    static func studyMinutes(_ state: StudentState, course: UUID?, from start: Date, to end: Date) -> Int {
        state.sessions.filter { $0.courseID == course && $0.date >= start && $0.date < end }.reduce(0) { $0 + $1.minutes }
    }

    struct StudyWeek: Hashable, Identifiable {
        let start: Date
        let minutes: Int
        var id: Date { start }
    }

    /// Minutes studied each week, oldest first, the current week last.
    static func studyByWeek(_ state: StudentState, weeks: Int, at date: Date) -> [StudyWeek] {
        let monday = DateMath.week(containing: date).first ?? DateMath.startOfDay(date)
        return (0..<weeks).reversed().compactMap { back in
            guard let start = DateMath.calendar.date(byAdding: .day, value: -7 * back, to: monday),
                  let end = DateMath.calendar.date(byAdding: .day, value: 7, to: start) else { return nil }
            return StudyWeek(start: start, minutes: studyMinutes(state, from: start, to: end))
        }
    }

    /// Minutes of class a week for a course, from the timetable.
    static func weeklyClassMinutes(_ state: StudentState, course: UUID) -> Int {
        // A slot repeated on several days (« lundi et mercredi ») counts once per day.
        state.slots.filter { $0.courseID == course && $0.date == nil }.reduce(0) {
            $0 + max(0, $1.endMinute - $1.startMinute) * $1.weekdays.count
        }
    }

    /// Share of the course's grade already evaluated (sum of the weights, up to 100 %).
    static func evaluatedWeight(_ state: StudentState, course: UUID?) -> Double {
        min(100, state.grades.filter { $0.courseID == course }.reduce(0) { $0 + $1.weight })
    }

    /// The average (in percent) needed on what is left of a course to finish at `target` percent.
    /// Nil when nothing is left to evaluate; the value can be above 100 (then out of reach) or below 0.
    static func neededAverage(_ state: StudentState, course: UUID?, target: Double) -> Double? {
        let grades = state.grades.filter { $0.courseID == course }
        let done = grades.reduce(0) { $0 + $1.weight }
        let left = 100 - done
        guard left > 0.5 else { return nil }
        let earned = grades.reduce(0) { $0 + $1.ratio * $1.weight * 100 }
        return (target * 100 - earned) / left
    }

    struct Deck: Hashable, Identifiable {
        let name: String
        let total: Int
        let due: Int
        var id: String { name }
    }

    /// The decks of flashcards, with the cards to review now.
    static func decks(_ state: StudentState, at date: Date) -> [Deck] {
        let names = Array(Set(state.cards.map(\.deck))).sorted { $0.localizedCompare($1) == .orderedAscending }
        return names.map { name in
            let cards = state.cards.filter { $0.deck == name }
            return Deck(name: name, total: cards.count, due: cards.filter { $0.due <= date }.count)
        }
    }
}

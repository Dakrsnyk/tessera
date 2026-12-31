import Foundation

enum StudentTiles {
    static let hint = tr("Ajoute tes cours dans Ardane, espace Études.")

    static func make(_ context: RenderContext) -> Tile {
        let state = context.payload.domains.student
        switch context.design.kind {
        case .nextClass: return nextClass(state, context: context)
        case .nextExam: return nextExam(state, context: context)
        case .assignments: return assignments(state, now: context.date, large: context.isLarge)
        case .gradeAverage: return average(state)
        case .semesterProgress: return semester(state, now: context.date, large: context.isLarge)
        case .flashcard: return flashcard(state, now: context.date)
        case .studyHours: return studyHours(state, now: context.date, large: context.isLarge)
        case .timetable: return timetable(context.payload.schedule(at: context.date), context: context)
        default: return TileFactory.placeholder(context.design.kind)
        }
    }

    /// The large widget: the whole week's schedule (classes, work, appointments, other events).
    static func weekSchedule(_ state: StudentState, context: RenderContext) -> Tile {
        let now = context.date
        // This week: the weekly entries (not those cancelled) and the events dated this week.
        let entries = DateMath.week(containing: now).flatMap { StudentMath.occurrences(state, on: $0) }
        let first = (entries.map(\.slot.startMinute).min() ?? 8 * 60) / 60 * 60
        let last = max(first + 60, ((entries.map(\.slot.endMinute).max() ?? 18 * 60) + 59) / 60 * 60)
        let span = Double(last - first)
        let week = DateMath.week(containing: now)
        // The events of the whole day (Apple calendar): a band under the dates.
        let calendar = context.payload.calendar ?? []
        let whole = week.enumerated().flatMap { pair -> [ScheduleBlock] in
            CalendarDays.wholeDay(calendar, on: pair.element).map { event in
                ScheduleBlock(day: pair.offset, start: 0, end: 0, colorHex: event.colorHex, title: event.title, time: tr("Journée"), isWholeDay: true)
            }
        }
        let count = entries.count + Set(whole.map { "\($0.title)|\($0.colorHex)" }).count
        var tile = Tile(title: tr("Horaire de la semaine"), symbol: "calendar.day.timeline.left")
        tile.value = Fmt.number(count)
        tile.unit = count > 1 ? tr("éléments") : tr("élément")
        let uses24 = context.settings.uses24HourClock
        func hour(_ minutes: Int) -> String {
            let hours = uses24 ? minutes / 60 : (minutes / 60 + 11) % 12 + 1
            return String(format: "%d:%02d", hours, minutes % 60)
        }
        // The week's dates (the hours are down the side of the grid).
        if let monday = week.first, let sunday = week.last {
            tile.caption = "\(Fmt.shortDay(monday)) – \(Fmt.shortDay(sunday))"
        }
        let timed = entries.map { entry in
            ScheduleBlock(day: FitnessMath.isoWeekday(entry.start) - 1,
                          start: Double(entry.slot.startMinute - first) / span,
                          end: Double(entry.slot.endMinute - first) / span,
                          colorHex: state.colorHex(of: entry.slot),
                          title: state.title(of: entry.slot),
                          time: hour(entry.slot.startMinute),
                          room: entry.slot.room.trimmed.nonEmpty)
        }
        tile.visual = .schedule(ScheduleBlock.placed(whole + timed), today: FitnessMath.isoWeekday(now) - 1,
           dates: week.map { DateMath.calendar.component(.day, from: $0) }, firstMinute: first, lastMinute: last)
        tile.inline = tr("Horaire de la semaine")
        return tile
    }

    static func courseName(_ state: StudentState, _ id: UUID?) -> String {
        state.course(id)?.name ?? tr("Cours")
    }

    static func nextClass(_ state: StudentState, context: RenderContext) -> Tile {
        let now = context.date
        guard let next = StudentMath.nextEvent(state, at: now) else {
            return .empty(tr("Prochain cours"), symbol: "book.closed", message: hint)
        }
        // The title of that day (an exception such as « Examen » included).
        let courseTitle = state.title(of: next.slot)
        let ongoing = next.start <= now
        let isClass = next.slot.kind == .course
        var tile = Tile(title: isClass ? (ongoing ? tr("Cours actuel") : tr("Prochain cours")) : (ongoing ? tr("Événement en cours") : tr("Prochain événement")), symbol: isClass ? "book.closed" : "calendar")
        var detail: [String] = []
        if !next.slot.room.isEmpty { detail.append(tr("Salle \(next.slot.room)")) }
        if ongoing {
            // The course in progress is the headline; when it ends is the caption.
            tile.value = courseTitle
            tile.caption = tr("En cours · fin à \(TF.time(next.end, context))")
        } else {
            tile.value = TF.time(next.start, context)
            tile.caption = courseTitle
            detail.append(TF.relativeTime(next.start, from: now))
        }
        tile.detail = detail.isEmpty ? nil : detail.joined(separator: " · ")
        if ongoing {
            tile.visual = .timer(next.start, next.end)
        }
        let later = StudentMath.occurrences(state, on: next.start).filter { $0.start > next.start }
        tile.rows = later.prefix(context.isLarge ? 6 : 3).map { item in
            TileRow(id: item.slot.id.uuidString, title: state.title(of: item.slot), value: TF.time(item.start, context), detail: item.slot.room.isEmpty ? nil : tr("Salle \(item.slot.room)"), colorHex: state.colorHex(of: item.slot))
        }
        tile.inline = ongoing ? tr("\(courseTitle) en cours") : tr("\(courseTitle) à \(TF.time(next.start, context))")
        tile.shortValue = TF.time(next.start, context)
        return tile
    }

    static func nextExam(_ state: StudentState, context: RenderContext) -> Tile {
        let now = context.date
        guard let exam = StudentMath.nextExam(state, at: now) else {
            return .empty(tr("Prochain examen"), symbol: "pencil.and.list.clipboard", message: tr("Ajoute tes examens dans Ardane, espace Études."))
        }
        let days = DateMath.daysBetween(now, exam.date)
        var tile = Tile(title: tr("Prochain examen"), symbol: "pencil.and.list.clipboard")
        tile.value = days == 0 ? tr("Aujourd'hui") : Fmt.number(days)
        tile.unit = days == 0 ? nil : TF.days(days)
        tile.caption = exam.title
        tile.detail = tr("\(Fmt.shortDay(exam.date)) à \(TF.time(exam.date, context))") + (exam.room.isEmpty ? "" : " · \(exam.room)")
        let later = state.exams.filter { $0.date > exam.date }.sorted { $0.date < $1.date }
        tile.rows = later.prefix(context.isLarge ? 6 : 3).map { item in
            TileRow(id: item.id.uuidString, title: item.title, value: Fmt.shortDay(item.date), colorHex: state.course(item.courseID)?.colorHex)
        }
        tile.gauge = max(0, 1 - Double(days) / 30)
        tile.shortValue = days == 0 ? tr("Auj.") : tr("J-\(days)")
        tile.inline = days == 0 ? tr("\(exam.title) aujourd'hui") : tr("\(exam.title) dans \(days) j")
        return tile
    }

    static func assignments(_ state: StudentState, now: Date, large: Bool = false) -> Tile {
        let open = StudentMath.openAssignments(state)
        guard !state.assignments.isEmpty else {
            return .empty(tr("Devoirs"), symbol: "doc.text", message: tr("Ajoute tes travaux à rendre dans Ardane, espace Études."))
        }
        var tile = Tile(title: tr("Devoirs"), symbol: "doc.text")
        tile.value = Fmt.number(open.count)
        tile.unit = open.count > 1 ? tr("à rendre") : tr("à rendre")
        if let first = open.first {
            tile.caption = "\(first.title) · \(TF.relativeDay(first.due, from: now))"
        } else {
            tile.caption = tr("Tout est rendu")
        }
        tile.rows = open.prefix(large ? 8 : 5).map { item in
            TileRow(
                id: item.id.uuidString, title: item.title,
                value: TF.shortRelativeDay(item.due, from: now),
                colorHex: state.course(item.courseID)?.colorHex,
                isDone: false, action: .toggleAssignment(item.id.uuidString),
                isHighlighted: DateMath.daysBetween(now, item.due) <= 1
            )
        }
        tile.compactRows = true
        tile.shortValue = Fmt.number(open.count)
        tile.inline = Fmt.plural(open.count, tr("devoir à rendre"), tr("devoirs à rendre"))
        return tile
    }

    static func average(_ state: StudentState) -> Tile {
        guard let overall = StudentMath.overallAverage(state) else {
            return .empty(tr("Moyenne"), symbol: "graduationcap", message: tr("Ajoute tes notes dans Ardane, espace Études."))
        }
        var tile = Tile(title: tr("Moyenne"), symbol: "graduationcap")
        tile.value = TF.decimal(overall, 1)
        tile.unit = "%"
        tile.caption = tr("moyenne générale pondérée")
        tile.rows = state.courses.compactMap { course -> TileRow? in
            guard let average = StudentMath.courseAverage(state, course: course.id) else { return nil }
            return TileRow(id: course.id.uuidString, title: course.name, value: "\(TF.decimal(average, 1)) %", colorHex: course.colorHex, progress: average / 100)
        }
        tile.visual = .ring(overall / 100)
        tile.gauge = overall / 100
        tile.inline = tr("Moyenne \(TF.decimal(overall, 1)) %")
        return tile
    }

    static func semester(_ state: StudentState, now: Date, large: Bool = false) -> Tile {
        guard let progress = StudentMath.semesterProgress(state, at: now), let end = state.semesterEnd else {
            return .empty(tr("Session"), symbol: "calendar.badge.clock", message: tr("Indique les dates de ta session dans Ardane, espace Études."))
        }
        let left = max(0, DateMath.daysBetween(now, end))
        var tile = Tile(title: tr("Session"), symbol: "calendar.badge.clock")
        tile.value = Fmt.percent(progress)
        tile.caption = tr("\(left) \(TF.days(left)) restants")
        if large, let start = state.semesterStart {
            tile.detail = tr("Du \(Fmt.format(start, template: "dMMM")) au \(Fmt.format(end, template: "dMMM"))")
        } else {
            tile.detail = tr("Fin le \(Fmt.format(end, template: "dMMMM"))")
        }
        tile.visual = .bar(progress)
        tile.gauge = progress
        tile.shortValue = Fmt.percent(progress)
        tile.inline = tr("Session \(Fmt.percent(progress)) · \(left) j")
        return tile
    }

    static func flashcard(_ state: StudentState, now: Date) -> Tile {
        guard !state.cards.isEmpty else {
            return .empty(tr("Fiches"), symbol: "rectangle.on.rectangle.angled", message: tr("Crée tes fiches de révision dans Ardane, espace Études."))
        }
        guard let card = StudentMath.dueCard(state, at: now) else {
            var tile = Tile(title: tr("Fiches"), symbol: "checkmark.seal")
            tile.value = tr("À jour")
            tile.caption = tr("Aucune fiche à réviser pour l'instant")
            if let next = state.cards.map(\.due).min() {
                tile.detail = tr("Prochaine révision \(TF.relativeTime(next, from: now))")
            }
            return tile
        }
        let due = StudentMath.dueCount(state, at: now)
        var tile = Tile(title: card.deck, symbol: "rectangle.on.rectangle.angled")
        tile.value = card.front
        if state.isCardRevealed {
            tile.caption = card.back
            tile.buttons = [
                TileButton(title: tr("À revoir"), symbol: "arrow.counterclockwise", action: .gradeCard(false)),
                TileButton(title: tr("Je savais"), symbol: "checkmark", action: .gradeCard(true), isProminent: true),
            ]
        } else {
            tile.caption = tr("Touche « Réponse » pour vérifier")
            tile.buttons = [TileButton(title: tr("Réponse"), symbol: "eye", action: .revealCard, isProminent: true)]
        }
        tile.detail = Fmt.plural(due, tr("fiche à réviser"), tr("fiches à réviser"))
        tile.inline = tr("\(due) fiches à réviser")
        return tile
    }

    static func studyHours(_ state: StudentState, now: Date, large: Bool = false) -> Tile {
        let minutes = StudentMath.studyMinutes(state, weekOf: now)
        let goal = max(0.5, state.weeklyStudyGoalHours)
        var tile = Tile(title: tr("Heures d'étude"), symbol: "clock.badge.checkmark")
        tile.value = Fmt.minutes(minutes)
        tile.caption = tr("sur \(Fmt.hours(goal)) cette semaine")
        // No bars while nothing was studied this week: an empty chart says nothing.
        let byDay = StudentMath.studyByDay(state, weekOf: now)
        if byDay.contains(where: { $0 > 0 }) {
            tile.visual = .bars(byDay, labels: TF.weekdayLetters(), highlight: TF.todayIndex(now))
        }
        tile.gauge = min(1, minutes / 60 / goal)
        tile.detail = tr("\(Fmt.percent(min(9.99, minutes / 60 / goal))) de l'objectif")
        if large {
            tile.rows = [
                TileRow(id: "goal", title: tr("Objectif"), value: Fmt.hours(goal), symbol: "target"),
                TileRow(id: "left", title: tr("Reste"), value: Fmt.hours(max(0, goal - minutes / 60)), symbol: "hourglass"),
            ]
        }
        tile.inline = tr("Étude \(Fmt.minutes(minutes))")
        return tile
    }

    /// The Lock Screen: « Horaire Lundi », then the event in progress or the next one with its hours.
    static func lockGlance(_ state: StudentState, context: RenderContext) -> Tile {
        let glance = ScheduleGlance.compute(state, now: context.date)
        let title = tr("Horaire \(glance.dayName)")
        let symbol = "list.bullet.rectangle.portrait"
        guard let event = glance.event else {
            if let whole = CalendarDays.wholeDay(context.payload.calendar ?? [], on: context.date).first {
                var tile = Tile(title: title, symbol: symbol)
                tile.value = whole.title
                tile.caption = tr("Toute la journée")
                tile.inline = whole.title
                return tile
            }
            return .empty(title, symbol: symbol, message: glance.phase == .finished ? tr("Terminé pour aujourd'hui") : tr("Rien de prévu aujourd'hui"))
        }
        let name = state.title(of: event.slot)
        let hours = "\(Fmt.time(event.start, uses24Hour: context.settings.uses24HourClock)) – \(Fmt.time(event.end, uses24Hour: context.settings.uses24HourClock))"
        let line: String
        switch glance.phase {
        case .current: line = tr("En cours : \(name)")
        case .tomorrow: line = tr("Demain : \(name)")
        default: line = tr("Prochain : \(name)")
        }
        var tile = Tile(title: title, symbol: symbol)
        tile.value = line
        tile.caption = hours
        tile.shortValue = Fmt.time(event.start, uses24Hour: context.settings.uses24HourClock)
        tile.inline = "\(line) \(hours)"
        return tile
    }

    static func timetable(_ state: StudentState, context: RenderContext) -> Tile {
        if context.family.isAccessory { return lockGlance(state, context: context) }
        let now = context.date
        let calendar = context.payload.calendar ?? []
        func wholeDay(_ day: Date) -> [EventSnapshot] { CalendarDays.wholeDay(calendar, on: day) }
        if context.family == .systemLarge {
            // With the Apple calendar, a week with nothing in it gives way to the next day that has something.
            let grid = calendar.isEmpty ? state : context.payload.schedule(at: now, withNights: false)
            let isFilled = DateMath.week(containing: now).contains { !StudentMath.occurrences(grid, on: $0).isEmpty || !wholeDay($0).isEmpty }
            if isFilled || (calendar.isEmpty && !state.slots.isEmpty) { return weekSchedule(grid, context: context) }
        }
        var day = now
        var classes = StudentMath.occurrences(state, on: now)
        if classes.allSatisfy({ $0.end < now }), !classes.isEmpty || wholeDay(now).isEmpty {
            for offset in 1..<8 {
                guard let next = DateMath.calendar.date(byAdding: .day, value: offset, to: now) else { continue }
                let found = StudentMath.occurrences(state, on: next)
                if !found.isEmpty || !wholeDay(next).isEmpty { classes = found; day = next; break }
            }
        }
        let whole = wholeDay(day)
        guard !classes.isEmpty || !whole.isEmpty else {
            // With the calendar linked there is nothing left to fill in: the days ahead are free.
            let message = context.payload.calendar == nil ? hint : tr("Rien de prévu cette semaine.")
            return .empty(tr("Horaire"), symbol: "list.bullet.rectangle.portrait", message: message)
        }
        let isToday = DateMath.isSameDay(day, now)
        var tile = Tile(title: isToday ? tr("Horaire du jour") : tr("Horaire · \(Fmt.weekday(day))"), symbol: "list.bullet.rectangle.portrait")
        let count = classes.count + whole.count
        tile.value = Fmt.number(count)
        tile.unit = count > 1 ? tr("éléments") : tr("élément")
        if let first = classes.first, let last = classes.map(\.end).max() {
            tile.caption = "\(TF.time(first.start, context)) – \(TF.time(last, context))"
        } else {
            tile.caption = tr("Toute la journée")
        }
        let wholeRows = whole.enumerated().map { pair in
            TileRow(id: "day\(pair.offset)", title: pair.element.title, value: tr("Journée"), colorHex: pair.element.colorHex)
        }
        let timedRows: [TileRow] = classes.map { item in
            TileRow(
                id: item.slot.id.uuidString,
                title: state.title(of: item.slot),
                value: TF.time(item.start, context),
                detail: item.slot.room.isEmpty ? nil : (item.slot.kind == .course ? tr("Salle \(item.slot.room)") : item.slot.room),
                colorHex: state.colorHex(of: item.slot),
                isDone: nil,
                isHighlighted: isToday && item.start <= now && item.end > now
            )
        }
        // One event of the whole day first; several birthdays never push the classes out of a small widget.
        tile.rows = Array(wholeRows.prefix(1)) + timedRows + Array(wholeRows.dropFirst())
        tile.compactRows = true
        return tile
    }
}

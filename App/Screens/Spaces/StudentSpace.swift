import SwiftUI

struct StudentSpaceSections: View {
    @Environment(\.appStyle) private var style
    @Environment(AppModel.self) private var model
    @Environment(SpaceSheets.self) private var sheets: SpaceSheets?

    private let weekdayNames = [tr("Lundi"), tr("Mardi"), tr("Mercredi"), tr("Jeudi"), tr("Vendredi"), tr("Samedi"), tr("Dimanche")]

    var body: some View {
        let now = Date()
        let state = model.student
        Section {
            ForEach(state.courses) { course in
                Button {
                    sheets?.open { CourseEditor(course: course) }
                } label: {
                    HStack {
                        Circle().fill(style.cristal.category(course.colorHex)).frame(width: 10, height: 10)
                        Text(course.name).foregroundStyle(Color.primary)
                        Spacer()
                        if let average = StudentMath.courseAverage(state, course: course.id) {
                            Text("\(TF.decimal(average, 1)) %").foregroundStyle(Color.secondary).monospacedDigit()
                        }
                    }
                }
            }
            .onDelete { offsets in
                // With its time slots, grades, exams and homework, as Études deletes a course.
                let ids = offsets.map { state.courses[$0].id }
                model.update(\.student) { student in ids.forEach { student.deleteCourse($0) } }
            }
            Button { sheets?.open { CourseEditor(course: Course(name: "")) } } label: { Label(tr("Nouveau cours"), systemImage: "plus") }
        } header: {
            Text(tr("Cours"))
        }

        Section(tr("Horaire")) {
            ForEach(state.slots.sorted { ($0.weekday, $0.startMinute) < ($1.weekday, $1.startMinute) }) { slot in
                Button {
                    sheets?.open { SlotEditor(slot: slot) }
                } label: {
                    HStack {
                        Circle().fill(style.cristal.category(state.colorHex(of: slot))).frame(width: 8, height: 8)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(state.title(of: slot)).foregroundStyle(Color.primary)
                            Text("\(slot.date.map(Fmt.longDay) ?? slot.weekdaysText) · \(minuteText(slot.startMinute))–\(minuteText(slot.endMinute))\(slot.room.isEmpty ? "" : " · \(slot.room)")")
                                .font(.caption)
                                .foregroundStyle(Color.secondary)
                        }
                    }
                }
            }
            .onDelete { offsets in
                let sorted = state.slots.sorted { ($0.weekday, $0.startMinute) < ($1.weekday, $1.startMinute) }
                let ids = offsets.map { sorted[$0].id }
                model.update(\.student) { $0.slots.removeAll { ids.contains($0.id) } }
            }
            Button {
                sheets?.open { SlotEditor(slot: ClassSlot(courseID: state.courses.first?.id, weekday: FitnessMath.isoWeekday(now), startMinute: 8 * 60 + 30, endMinute: 10 * 60 + 20)) }
            } label: {
                Label(tr("Ajouter un cours à l'horaire"), systemImage: "plus")
            }
            .disabled(state.courses.isEmpty)
        }

        Section(tr("Examens")) {
            ForEach(state.exams.sorted { $0.date < $1.date }) { exam in
                Button { sheets?.open { ExamEditor(exam: exam) } } label: {
                    ValueRow(title: exam.title, value: exam.date < now ? tr("passé") : tr("J-\(DateMath.daysBetween(now, exam.date))"), symbol: "pencil.and.list.clipboard", colorHex: state.course(exam.courseID)?.colorHex)
                }
                .tint(.primary)
            }
            .onDelete { offsets in
                let sorted = state.exams.sorted { $0.date < $1.date }
                let ids = offsets.map { sorted[$0].id }
                model.update(\.student) { $0.exams.removeAll { ids.contains($0.id) } }
            }
            Button { sheets?.open { ExamEditor(exam: Exam(courseID: state.courses.first?.id, title: "", date: now.addingTimeInterval(7 * 86_400))) } } label: { Label(tr("Nouvel examen"), systemImage: "plus") }
        }

        Section(tr("Devoirs")) {
            ForEach(state.assignments.sorted { $0.due < $1.due }) { item in
                HStack {
                    CheckCircleButton(isDone: item.isDone, label: item.title, doneColor: .accentColor, todoColor: .accentColor, font: .body) {
                        model.update(\.student) { $0.toggleAssignment(item.id) }
                    }
                    .buttonStyle(.pressable)
                    Button { sheets?.open { AssignmentEditor(assignment: item) } } label: {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(item.title).strikethrough(item.isDone).foregroundStyle(item.isDone ? .secondary : .primary)
                            Text(TF.relativeDay(item.due, from: now).capitalizedFirst).font(.caption).foregroundStyle(Color.secondary)
                        }
                    }
                    .buttonStyle(.pressable)
                }
            }
            .onDelete { offsets in
                let sorted = state.assignments.sorted { $0.due < $1.due }
                let ids = offsets.map { sorted[$0].id }
                model.update(\.student) { $0.assignments.removeAll { ids.contains($0.id) } }
            }
            Button { sheets?.open { AssignmentEditor(assignment: Assignment(courseID: state.courses.first?.id, title: "", due: now.addingTimeInterval(3 * 86_400))) } } label: { Label(tr("Nouveau devoir"), systemImage: "plus") }
        }

        Section {
            if let overall = StudentMath.overallAverage(state) {
                ValueRow(title: tr("Moyenne générale"), value: "\(TF.decimal(overall, 1)) %", symbol: "graduationcap")
            }
            ForEach(state.grades) { grade in
                Button { sheets?.open { GradeEditor(grade: grade) } } label: {
                    ValueRow(title: "\(StudentTiles.courseName(state, grade.courseID)) · \(grade.title)", value: "\(TF.decimal(grade.score, 1))/\(TF.decimal(grade.maxScore, 0)) (\(TF.int(grade.weight)) %)")
                }
                .tint(.primary)
            }
            .onDelete { offsets in model.update(\.student) { $0.grades.remove(atOffsets: offsets) } }
            Button { sheets?.open { GradeEditor(grade: Grade(courseID: state.courses.first?.id, title: "", score: 0)) } } label: { Label(tr("Nouvelle note"), systemImage: "plus") }
                .disabled(state.courses.isEmpty)
        } header: {
            Text(tr("Notes"))
        } footer: {
            Text(tr("La moyenne de chaque cours est pondérée par le poids des évaluations, la moyenne générale par les crédits."))
        }

        Section {
            ValueRow(title: tr("À réviser maintenant"), value: "\(StudentMath.dueCount(state, at: now))", symbol: "rectangle.on.rectangle.angled")
            ForEach(state.cards) { card in
                Button { sheets?.open { CardEditor(card: card) } } label: {
                    ValueRow(title: card.front, value: tr("boîte \(card.box)"))
                }
                .tint(.primary)
            }
            .onDelete { offsets in model.update(\.student) { $0.cards.remove(atOffsets: offsets) } }
            Button { sheets?.open { CardEditor(card: Flashcard(front: "", back: "")) } } label: { Label(tr("Nouvelle fiche"), systemImage: "plus") }
        } header: {
            Text(tr("Fiches de révision"))
        } footer: {
            Text(tr("Répétition espacée : une fiche sue revient dans 1, 2, 4, 8 puis 16 jours. Révise-les depuis le widget."))
        }

        Section(tr("Temps d'étude")) {
            ValueRow(title: tr("Cette semaine"), value: tr("\(Fmt.minutes(StudentMath.studyMinutes(state, weekOf: now))) sur \(Fmt.hours(state.weeklyStudyGoalHours))"), symbol: "clock")
            HStack {
                ForEach([25, 45, 60], id: \.self) { minutes in
                    Button(tr("+\(minutes) min")) {
                        Haptics.tap()
                        model.update(\.student) { $0.logStudy(minutes: minutes, courseID: nil) }
                    }
                    .buttonStyle(.bordered)
                }
            }
            Stepper(value: Binding(get: { state.weeklyStudyGoalHours }, set: { hours in model.setStudyGoal(hours) }), in: 1...60) {
                ValueRow(title: tr("Objectif"), value: tr("\(Fmt.hours(state.weeklyStudyGoalHours)) / semaine"))
            }
        }

        Section(tr("Session")) {
            DatePicker(tr("Début"), selection: Binding(get: { state.semesterStart ?? now }, set: { date in model.update(\.student) { $0.semesterStart = date } }), displayedComponents: .date)
                .environment(\.locale, Fmt.locale)
            DatePicker(tr("Fin"), selection: Binding(get: { state.semesterEnd ?? now.addingTimeInterval(100 * 86_400) }, set: { date in model.update(\.student) { $0.semesterEnd = date } }), displayedComponents: .date)
                .environment(\.locale, Fmt.locale)
        }
    }

    private func minuteText(_ minutes: Int) -> String {
        String(format: "%d:%02d", minutes / 60, minutes % 60)
    }
}

struct CourseEditor: View {
    @Environment(AppModel.self) private var model
    @State var course: Course

    var body: some View {
        SheetForm(title: tr("Cours"), canSave: !course.name.trimmed.isEmpty, onSave: save) {
            TextField(tr("Nom du cours"), text: $course.name)
            TextField(tr("Enseignant (facultatif)"), text: $course.teacher)
            NumberRow(title: tr("Crédits"), value: $course.credits)
            ColorChoiceRow(hex: $course.colorHex)
            if let existing = duplicate {
                Text(tr("« \(existing.name) » existe déjà : le cours est complété, pas ajouté une seconde fois."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("course-duplicate-note")
            }
        }
    }

    /// An existing course with the same name, when this one is new: saving completes it instead of adding another.
    private var duplicate: Course? {
        guard !model.student.courses.contains(where: { $0.id == course.id }) else { return nil }
        return model.student.course(matching: course.name)
    }

    private func save() {
        var saved = course
        saved.name = saved.name.trimmed
        model.update(\.student) { state in
            if let index = state.courses.firstIndex(where: { $0.id == saved.id }) {
                state.courses[index] = saved
            } else if state.course(matching: saved.name) != nil {
                // Same name as a course already there (added by hand or read from a timetable): one course only.
                state.ensureCourse(named: saved.name, teacher: saved.teacher, colorHex: saved.colorHex)
            } else {
                state.courses.append(saved)
            }
        }
    }
}

struct CoursePicker: View {
    @Binding var selection: UUID?
    let courses: [Course]

    var body: some View {
        Picker(tr("Cours"), selection: $selection) {
            Text(tr("Aucun")).tag(UUID?.none)
            ForEach(courses) { Text($0.name).tag(Optional($0.id)) }
        }
    }
}

struct SlotEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var slot: ClassSlot
    /// The day it was opened from: a weekly entry can be cancelled that day only.
    var day: Date?
    @State private var confirmsDelete = false
    @State private var asksScope = false
    /// The entry as stored (without the day's exception), and as it read when opened (that day's exception applied).
    private let base: ClassSlot
    private let opening: ClassSlot

    init(slot: ClassSlot, day: Date? = nil) {
        base = slot
        let effective = day.flatMap { slot.applyingOverride(on: $0) } ?? slot
        opening = effective
        _slot = State(initialValue: effective)
        self.day = day
    }

    /// Already saved (opened to change it), rather than being made.
    private var isSaved: Bool { model.student.slots.contains { $0.id == slot.id } }

    /// An occurrence of a saved weekly series, opened from its day: it can change or go alone.
    private var isOccurrence: Bool {
        guard isSaved, base.date == nil, slot.date == nil, let day else { return false }
        return base.falls(on: day)
    }

    /// Only what an exception can hold changed (title, times, place, color), not the type, the course or the day.
    private var changesOnlyThisKind: Bool {
        guard isOccurrence, slot.kind == opening.kind, slot.courseID == opening.courseID, slot.weekday == opening.weekday, slot.extraWeekdays == opening.extraWeekdays,
              slot.periodStart == opening.periodStart, slot.periodEnd == opening.periodEnd else { return false }
        return slot.title != opening.title || slot.startMinute != opening.startMinute || slot.endMinute != opening.endMinute
            || slot.room != opening.room || slot.colorHex != opening.colorHex
    }

    private var defaultColorHex: String {
        slot.kind == .course ? (model.student.course(slot.courseID)?.colorHex ?? ScheduleKind.course.colorHex) : slot.kind.colorHex
    }

    /// What else happens at that time, that day (the schedule and the calendar), shown as a warning: two
    /// things at once stay possible, side by side in the calendar.
    private var conflicts: [AgendaItem] {
        guard let date = slot.date ?? day else { return [] }
        let events = CalendarService.events(from: DateMath.startOfDay(date), to: DateMath.nextMidnight(after: date))
        return PlanningCalendar.conflicts(slot, on: date, model: model, events: events)
    }

    var body: some View {
        SheetForm(title: isSaved ? tr("Événement") : tr("Nouvel événement"), canSave: slot.endMinute > slot.startMinute, dismissesOnSave: !changesOnlyThisKind, closesWithBackArrow: isSaved, onSave: save) {
            // The kind of entry, chosen by the person: a class, work, an appointment or another event.
            Picker(tr("Type"), selection: $slot.kind) {
                ForEach(ScheduleKind.allCases) { kind in
                    Label(kind.title, systemImage: kind.symbol).tag(kind)
                }
            }
            if slot.kind == .course {
                CoursePicker(selection: $slot.courseID, courses: model.student.courses)
            } else {
                TextField(tr("Nom de l'événement"), text: $slot.title)
            }
            // One day of a series can carry its own title (« Examen » instead of the course's name).
            if slot.kind == .course, isOccurrence {
                TextField(tr("Titre de cette occurrence (facultatif)"), text: $slot.title)
                    .accessibilityIdentifier("slot-occurrence-title")
            }
            Picker(tr("Quand"), selection: isOnce) {
                Text(tr("Chaque semaine")).tag(false)
                Text(tr("Une seule fois")).tag(true)
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("slot-repeat")
            if slot.date != nil {
                DatePicker(tr("Date"), selection: date, displayedComponents: .date)
                    .environment(\.locale, Fmt.locale)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Text(tr("Répéter"))
                    WeekdayPills(days: repeatDays)
                }
                // From which day to which day it comes back (a term); « Toujours » without one.
                PeriodRow(start: $slot.periodStart, end: $slot.periodEnd, anchor: day ?? Date())
            }
            MinuteTimePicker(title: tr("Début"), minutes: Binding(get: { slot.startMinute }, set: { start in
                // The duration stays when the start moves.
                let length = max(15, slot.endMinute - slot.startMinute)
                slot.startMinute = start
                slot.endMinute = min(24 * 60, start + length)
            }))
            MinuteTimePicker(title: tr("Fin"), minutes: $slot.endMinute)
            durationChips
            TextField(slot.kind == .course ? tr("Salle (facultatif)") : tr("Lieu (facultatif)"), text: $slot.room)
            SlotColorRow(hex: $slot.colorHex, defaultHex: defaultColorHex)
            if !conflicts.isEmpty {
                let list = conflicts.map { item in item.title + " (" + item.timeText + ")" }.joined(separator: ", ")
                Label {
                    Text(tr("En même temps que \(list)."))
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                }
                .font(.footnote)
                .accessibilityIdentifier("slot-conflict")
            }
            // A weekly entry opened from one day: that day only, it doesn't take place.
            if slot.date == nil, let day, slot.falls(on: day) {
                Toggle(tr("Annulé le \(Fmt.longDay(day))"), isOn: cancelled(on: day))
                    .accessibilityIdentifier("slot-cancel-once")
            }
            if isSaved {
                Button(role: .destructive) {
                    confirmsDelete = true
                } label: {
                    Label(isOccurrence ? tr("Supprimer") : (slot.date == nil ? tr("Supprimer (toutes les semaines)") : tr("Supprimer l'événement")), systemImage: "trash")
                }
                .accessibilityIdentifier("slot-delete")
            }
        }
        .confirmationDialog(tr("Supprimer cet événement ?"), isPresented: $confirmsDelete, titleVisibility: .visible) {
            if isOccurrence, let day {
                Button(tr("Supprimer uniquement cette occurrence"), role: .destructive) {
                    let id = slot.id
                    model.update(\.student) { $0.deleteOccurrence(slot: id, on: day) }
                    dismiss()
                }
                .accessibilityIdentifier("slot-delete-occurrence")
            }
            Button(isOccurrence ? tr("Supprimer toute la série") : tr("Supprimer"), role: .destructive) {
                let id = slot.id
                model.update(\.student) { $0.deleteSeries(slot: id) }
                dismiss()
            }
            .accessibilityIdentifier("slot-delete-series")
        }
        .confirmationDialog(tr("Modifier la série ?"), isPresented: $asksScope, titleVisibility: .visible) {
            Button(tr("Cette occurrence seulement")) {
                store(occurrenceOnly: true)
                dismiss()
            }
            .accessibilityIdentifier("slot-scope-occurrence")
            Button(tr("Toute la série")) {
                store(occurrenceOnly: false)
                dismiss()
            }
            .accessibilityIdentifier("slot-scope-series")
        }
    }

    /// The usual lengths, from the start.
    private var durationChips: some View {
        HStack(spacing: 6) {
            ForEach([30, 60, 90, 120], id: \.self) { minutes in
                let isOn = slot.endMinute - slot.startMinute == minutes
                Button {
                    slot.endMinute = min(24 * 60, slot.startMinute + minutes)
                } label: {
                    Text(minutes < 60 ? tr("\(minutes) min") : (minutes % 60 == 0 ? tr("\(minutes / 60) h") : tr("\(minutes / 60) h \(minutes % 60)")))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isOn ? Color.white : Color.primary)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(isOn ? Color.accentColor : Color.secondary.opacity(0.14), in: Capsule())
                }
                .buttonStyle(.borderless)
            }
        }
        .accessibilityIdentifier("slot-durations")
    }

    private var isOnce: Binding<Bool> {
        Binding(get: { slot.date != nil }, set: { once in
            if once {
                slot.date = DateMath.startOfDay(day ?? Date())
            } else {
                if let date = slot.date { slot.weekday = FitnessMath.isoWeekday(date) }
                slot.date = nil
            }
        })
    }

    /// The days of a weekly entry as the pills show them; none on = the entry's own day stays (and no extra one).
    private var repeatDays: Binding<[Int]> {
        Binding(get: { WeekdayRepeat.normalized([slot.weekday] + slot.extraWeekdays) }, set: { days in
            let list = WeekdayRepeat.normalized(days)
            guard let first = list.first else { slot.extraWeekdays = []; return }
            // The day it was on stays its main day when still chosen.
            let main = list.contains(slot.weekday) ? slot.weekday : first
            slot.weekday = main
            slot.extraWeekdays = list.filter { $0 != main }
        })
    }

    private var date: Binding<Date> {
        Binding(get: { slot.date ?? day ?? Date() }, set: { slot.date = DateMath.startOfDay($0) })
    }

    private func cancelled(on day: Date) -> Binding<Bool> {
        let key = DateMath.dayKey(day)
        return Binding(get: { slot.skippedDays.contains(key) }, set: { cancelled in
            slot.skippedDays.removeAll { $0 == key }
            if cancelled { slot.skippedDays.append(key) }
        })
    }

    private func save() {
        // A change that one day can carry: ask whether it is that day only or the whole series.
        if changesOnlyThisKind {
            asksScope = true
            return
        }
        store(occurrenceOnly: false)
    }

    /// Writes the entry: either the day's exception alone (the series stays as it was), or the series.
    private func store(occurrenceOnly: Bool) {
        var saved = base
        saved.titleOverride = ""
        saved.skippedDays = slot.skippedDays
        if occurrenceOnly, let day {
            let key = DateMath.dayKey(day)
            saved.overrides[key] = base.override(making: slot)
        } else {
            // Only what was changed goes to the series: another day's exception or this day's stay out of it.
            saved.kind = slot.kind
            saved.courseID = slot.courseID
            saved.weekday = slot.weekday
            saved.extraWeekdays = slot.date == nil ? slot.extraWeekdays : []
            saved.periodStart = slot.date == nil ? slot.periodStart : nil
            saved.periodEnd = slot.date == nil ? slot.periodEnd : nil
            saved.date = slot.date
            if slot.title != opening.title { saved.title = slot.title }
            if slot.startMinute != opening.startMinute { saved.startMinute = slot.startMinute }
            if slot.endMinute != opening.endMinute { saved.endMinute = slot.endMinute }
            if slot.room != opening.room { saved.room = slot.room }
            if slot.colorHex != opening.colorHex { saved.colorHex = slot.colorHex }
            // An event that happens once: its weekday follows its date, and it has no week to skip.
            if let date = saved.date {
                saved.weekday = FitnessMath.isoWeekday(date)
                saved.skippedDays = []
                saved.overrides = [:]
            }
        }
        model.update(\.student) { state in
            if let index = state.slots.firstIndex(where: { $0.id == saved.id }) { state.slots[index] = saved } else { state.slots.append(saved) }
        }
    }
}

/// The color of an entry: the usual one (its course's or its type's), a few colors, or any color.
private struct SlotColorRow: View {
    @Binding var hex: String?
    let defaultHex: String

    private let palette = ["E5484D", "F2A33A", "F5D90A", "7FA33A", "30A46C", "12A594", "3366FF", "6E56CF", "D6409F", "8B8D98"]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(tr("Couleur")).font(.subheadline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    swatch(defaultHex, isOn: hex == nil, label: tr("Couleur habituelle")) { hex = nil }
                        .overlay {
                            if hex != nil { Image(systemName: "arrow.uturn.backward").font(.caption2.weight(.bold)).foregroundStyle(.white) }
                        }
                    ForEach(palette, id: \.self) { value in
                        swatch(value, isOn: hex?.uppercased() == value, label: tr("Couleur")) { hex = value }
                    }
                    ColorPicker(tr("Autre couleur"), selection: Binding(
                        get: { Color(hex: hex ?? defaultHex) },
                        set: { hex = $0.hexString }
                    ), supportsOpacity: false)
                    .labelsHidden()
                    .frame(minWidth: 44, minHeight: 44)
                }
            }
        }
        .accessibilityIdentifier("slot-color")
    }

    private func swatch(_ value: String, isOn: Bool, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Circle()
                .fill(Color(hex: value))
                .frame(width: 28, height: 28)
                .overlay {
                    if isOn { Image(systemName: "checkmark").font(.caption.weight(.bold)).foregroundStyle(.white) }
                }
                .overlay { Circle().strokeBorder(Color.primary.opacity(isOn ? 0.6 : 0.12), lineWidth: isOn ? 2 : 1) }
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

struct ExamEditor: View {
    @Environment(AppModel.self) private var model
    @State var exam: Exam

    var body: some View {
        SheetForm(title: tr("Examen"), canSave: !exam.title.trimmed.isEmpty, onSave: save) {
            TextField(tr("Titre (intra, final…)"), text: $exam.title)
            CoursePicker(selection: $exam.courseID, courses: model.student.courses)
            DatePicker(tr("Date et heure"), selection: $exam.date).environment(\.locale, Fmt.locale)
            TextField(tr("Salle (facultatif)"), text: $exam.room)
            // Hours of revision aimed at before the exam (« 4 h 25 sur 8 h » on the page of the course).
            Toggle(tr("Objectif de révision"), isOn: Binding(get: { exam.studyGoalMinutes != nil },
                                                             set: { exam.studyGoalMinutes = $0 ? (exam.studyGoalMinutes ?? 8 * 60) : nil }))
            if exam.studyGoalMinutes != nil {
                Stepper(value: Binding(get: { exam.studyGoalMinutes ?? 8 * 60 }, set: { exam.studyGoalMinutes = $0 }), in: 60...3_000, step: 60) {
                    Text(Fmt.minutes(Double(exam.studyGoalMinutes ?? 0))).monospacedDigit()
                }
                .accessibilityIdentifier("exam-goal")
            }
        }
    }

    private func save() {
        var saved = exam
        saved.title = saved.title.trimmed
        model.update(\.student) { state in
            if let index = state.exams.firstIndex(where: { $0.id == saved.id }) { state.exams[index] = saved } else { state.exams.append(saved) }
        }
    }
}

struct AssignmentEditor: View {
    @Environment(AppModel.self) private var model
    @State var assignment: Assignment

    var body: some View {
        SheetForm(title: tr("Devoir"), canSave: !assignment.title.trimmed.isEmpty, onSave: save) {
            TextField(tr("Titre"), text: $assignment.title)
            CoursePicker(selection: $assignment.courseID, courses: model.student.courses)
            DatePicker(tr("À rendre le"), selection: $assignment.due).environment(\.locale, Fmt.locale)
            Toggle(tr("Rendu"), isOn: $assignment.isDone)
        }
    }

    private func save() {
        var saved = assignment
        saved.title = saved.title.trimmed
        model.update(\.student) { state in
            if let index = state.assignments.firstIndex(where: { $0.id == saved.id }) { state.assignments[index] = saved } else { state.assignments.append(saved) }
        }
    }
}

struct GradeEditor: View {
    @Environment(AppModel.self) private var model
    @State var grade: Grade

    var body: some View {
        SheetForm(title: tr("Note", context: "grade"), canSave: !grade.title.trimmed.isEmpty && grade.maxScore > 0, onSave: save) {
            CoursePicker(selection: $grade.courseID, courses: model.student.courses)
            TextField(tr("Évaluation (quiz, examen…)"), text: $grade.title)
            NumberRow(title: tr("Note obtenue"), value: $grade.score)
            NumberRow(title: tr("Sur"), value: $grade.maxScore)
            NumberRow(title: tr("Poids dans le cours"), value: $grade.weight, unit: "%")
        }
    }

    private func save() {
        var saved = grade
        saved.title = saved.title.trimmed
        model.update(\.student) { state in
            if let index = state.grades.firstIndex(where: { $0.id == saved.id }) { state.grades[index] = saved } else { state.grades.append(saved) }
        }
    }
}

struct CardEditor: View {
    @Environment(AppModel.self) private var model
    @State var card: Flashcard

    var body: some View {
        SheetForm(title: tr("Fiche"), canSave: !card.front.trimmed.isEmpty && !card.back.trimmed.isEmpty, onSave: save) {
            TextField(tr("Paquet (biologie, anglais…)"), text: $card.deck)
            TextField(tr("Question ou mot"), text: $card.front, axis: .vertical)
            TextField(tr("Réponse"), text: $card.back, axis: .vertical)
        }
    }

    private func save() {
        var saved = card
        saved.front = saved.front.trimmed
        saved.back = saved.back.trimmed
        model.update(\.student) { state in
            if let index = state.cards.firstIndex(where: { $0.id == saved.id }) { state.cards[index] = saved } else { state.cards.append(saved) }
        }
    }
}

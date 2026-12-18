import SwiftUI

/// The period of a weekly entry (demande du PDG du 2026-12-15) : a row « Période » that reads « Toujours » or
/// « Du … au … », and opens a calendar where the first touch picks the start, the second the end, and every day
/// between is highlighted in blue.
struct PeriodRow: View {
    @Binding var start: String?
    @Binding var end: String?
    /// The day the calendar opens on when no period is set yet.
    var anchor: Date = Date()
    @State private var picking = false

    var body: some View {
        Button {
            picking = true
        } label: {
            HStack {
                Text(tr("Période"))
                    .foregroundStyle(Color.primary)
                Spacer()
                Text(text)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.trailing)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("slot-period")
        .sheet(isPresented: $picking) {
            PeriodPickerSheet(start: $start, end: $end, anchor: anchor)
        }
    }

    private var text: String {
        var probe = ClassSlot(courseID: nil, weekday: 1, startMinute: 0, endMinute: 60)
        probe.periodStart = start
        probe.periodEnd = end
        return probe.periodText
    }
}

/// The calendar of the period, in a sheet: « Toujours » clears it, « OK » keeps it.
struct PeriodPickerSheet: View {
    @Binding var start: String?
    @Binding var end: String?
    let anchor: Date
    @Environment(\.dismiss) private var dismiss
    @State private var draftStart: Date?
    @State private var draftEnd: Date?
    @State private var month: Date

    init(start: Binding<String?>, end: Binding<String?>, anchor: Date) {
        _start = start
        _end = end
        self.anchor = anchor
        let first = start.wrappedValue.flatMap(DateMath.date(fromKey:))
        _draftStart = State(initialValue: first)
        _draftEnd = State(initialValue: end.wrappedValue.flatMap(DateMath.date(fromKey:)))
        _month = State(initialValue: PeriodCalendarMath.firstOfMonth(first ?? anchor))
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 10) {
                        bound(tr("Début"), draftStart)
                        bound(tr("Fin"), draftEnd)
                    }
                    Text(hint)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    PeriodMonthGrid(month: $month, start: draftStart, end: draftEnd, onTap: tap)
                    Button {
                        draftStart = nil
                        draftEnd = nil
                    } label: {
                        Label(tr("Toujours (sans date de début ni de fin)"), systemImage: "infinity")
                            .font(.subheadline.weight(.semibold))
                    }
                    .accessibilityIdentifier("period-always")
                }
                .padding(20)
            }
            .navigationTitle(tr("Période"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Annuler")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("OK")) {
                        start = draftStart.map(DateMath.dayKey)
                        end = draftEnd.map(DateMath.dayKey)
                        dismiss()
                    }
                    .accessibilityIdentifier("period-done")
                }
            }
        }
        .presentationDetents([.large])
    }

    private var hint: String {
        if draftStart == nil { return tr("Touche le premier jour, puis le dernier.") }
        if draftEnd == nil { return tr("Touche maintenant le dernier jour (ou garde « sans fin »).") }
        return tr("Toute la période est surlignée en bleu. Touche un autre jour pour recommencer.")
    }

    private func bound(_ title: String, _ date: Date?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(date.map(Fmt.shortDay) ?? (title == tr("Fin") ? tr("Sans fin") : tr("Dès maintenant")))
                .font(.subheadline.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Color.secondary.opacity(0.10), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func tap(_ day: Date) {
        let picked = PeriodCalendarMath.pick(day, start: draftStart, end: draftEnd)
        draftStart = picked.start
        draftEnd = picked.end
    }
}

/// The rules of the calendar, without view (tested).
enum PeriodCalendarMath {
    /// First touch: the start. Second touch on or after it: the end. A touch before the start, or once both are
    /// set: a new start.
    static func pick(_ day: Date, start: Date?, end: Date?) -> (start: Date?, end: Date?) {
        let day = DateMath.startOfDay(day)
        guard let start, end == nil else { return (day, nil) }
        return day < start ? (day, nil) : (start, day)
    }

    static func firstOfMonth(_ date: Date) -> Date {
        let cal = DateMath.calendar
        return cal.date(from: cal.dateComponents([.year, .month], from: date)) ?? DateMath.startOfDay(date)
    }

    /// The days of the month's grid, the first week padded with nil so that each column is one weekday.
    static func grid(of month: Date) -> [Date?] {
        let cal = DateMath.calendar
        let first = firstOfMonth(month)
        let count = cal.range(of: .day, in: .month, for: first)?.count ?? 30
        let lead = (cal.component(.weekday, from: first) - cal.firstWeekday + 7) % 7
        let days = (0..<count).compactMap { cal.date(byAdding: .day, value: $0, to: first) }
        return Array(repeating: nil, count: lead) + days.map { Optional($0) }
    }
}

/// One month: chevrons, weekday letters, days. The start and end are full blue circles, the days between a light
/// blue band.
private struct PeriodMonthGrid: View {
    @Binding var month: Date
    let start: Date?
    let end: Date?
    let onTap: (Date) -> Void

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                    .accessibilityLabel(Text(tr("Mois précédent")))
                Spacer()
                Text(Fmt.format(month, template: "MMMMy").capitalizedFirst)
                    .font(.headline)
                Spacer()
                Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                    .accessibilityLabel(Text(tr("Mois suivant")))
            }
            LazyVGrid(columns: columns, spacing: 0) {
                ForEach(WeekdayRepeat.ordered(), id: \.self) { weekday in
                    Text(WeekdayRepeat.initial(of: weekday))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(height: 24)
                }
                ForEach(Array(PeriodCalendarMath.grid(of: month).enumerated()), id: \.offset) { _, day in
                    if let day { cell(day) } else { Color.clear.frame(height: 44) }
                }
            }
        }
    }

    private func cell(_ day: Date) -> some View {
        let isStart = start.map { DateMath.isSameDay($0, day) } ?? false
        let isEnd = end.map { DateMath.isSameDay($0, day) } ?? false
        let inside: Bool = {
            guard let start, let end else { return false }
            return day > start && day < end
        }()
        let band = (start != nil && end != nil) && (inside || (isStart && !isEnd) || (isEnd && !isStart))
        return Button { onTap(day) } label: {
            ZStack {
                if band {
                    Rectangle()
                        .fill(Color.blue.opacity(0.18))
                        .padding(.leading, isStart ? 22 : 0)
                        .padding(.trailing, isEnd ? 22 : 0)
                        .frame(height: 36)
                }
                if isStart || isEnd {
                    Circle().fill(Color.blue).frame(width: 36, height: 36)
                }
                Text("\(DateMath.calendar.component(.day, from: day))")
                    .font(.subheadline.weight(isStart || isEnd ? .bold : .regular))
                    .foregroundStyle(isStart || isEnd ? Color.white : (DateMath.isSameDay(day, Date()) ? Color.blue : Color.primary))
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(Fmt.longDay(day)))
        .accessibilityAddTraits(isStart || isEnd || inside ? .isSelected : [])
    }

    private func shift(_ months: Int) {
        month = DateMath.calendar.date(byAdding: .month, value: months, to: month) ?? month
    }
}

import SwiftUI

struct HabitsView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: Habit?
    @State private var paywall: PaywallContext?
    /// The day the habits are checked for: a habit forgotten yesterday can still be checked.
    @State private var day = Date()

    var body: some View {
        let habits = model.content.habits
        List {
            if !habits.isEmpty {
                Section {
                    DaySwitcher(day: $day, colorHex: Palette.freeAccents[0].hex)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
            }
            if habits.isEmpty {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(tr("Aucune habitude pour l'instant"))
                            .font(.headline)
                        Text(tr("Crée une habitude, puis valide-la chaque jour d'une touche sur ton widget."))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                }
            } else {
                Section {
                    ForEach(habits) { habit in
                        HabitRow(habit: habit, day: day) {
                            Haptics.tap()
                            model.updateContent { $0.toggleHabit(habit.id, on: day) }
                        } onEdit: {
                            editing = habit
                        }
                    }
                    .onDelete { offsets in
                        let ids = offsets.map { habits[$0].id }
                        ids.forEach(NotificationScheduler.cancelHabitReminder)
                        model.updateContent { content in content.habits.removeAll { ids.contains($0.id) } }
                    }
                    .onMove { source, destination in
                        model.updateContent { $0.habits.move(fromOffsets: source, toOffset: destination) }
                    }
                } footer: {
                    if !model.isPremium {
                        Text(tr("\(min(habits.count, AppModel.freeHabitLimit)) sur \(AppModel.freeHabitLimit) habitudes en version gratuite."))
                    }
                }
            }

            Section {
                Button {
                    if model.canAddHabit {
                        editing = Habit(name: "", symbol: HabitEditor.symbols[0], colorHex: Palette.freeAccents[0].hex)
                    } else {
                        paywall = .habitLimit
                    }
                } label: {
                    Label(tr("Ajouter une habitude"), systemImage: "plus.circle.fill")
                }
            }
        }
        .styledList()
        .navigationTitle(tr("Mes habitudes"))
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if habits.count > 1 { EditButton() }
            }
        }
        .sheet(item: $editing) { habit in
            HabitEditor(habit: habit, isNew: !habits.contains { $0.id == habit.id })
        }
        .sheet(item: $paywall) { PaywallView(context: $0) }
    }
}

/// A habit as a card: a header band (the check of the day shown, its icon and name, its streak, its regularity
/// over 30 days) over the grid of its last weeks, a square per day, full in its color when done.
/// Shared by « Gérer mes habitudes » (its name edits it) and the Habits page (its name opens its detail).
struct HabitRow: View {
    let habit: Habit
    var day = Date()
    var opensDetail = false
    let onToggle: () -> Void
    var onEdit: () -> Void = {}
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(\.appStyle) private var style

    var body: some View {
        let color = style.cristal.category(habit.colorHex)
        let done = habit.isDone(on: day)
        let streak = habit.streak()
        let rate = HabitHeatmap.rate(of: habit)
        let weeks = HabitHeatmap.weeks(for: habit, columns: sizeClass == .regular ? 52 : 26)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 2) {
                Button(action: onToggle) {
                    ZStack {
                        Circle().fill(done ? style.cristal.strong(habit.colorHex) : color.opacity(0.14))
                        Circle().strokeBorder(color.opacity(done ? 0 : 0.7), lineWidth: 1.5)
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .heavy))
                            .foregroundStyle(done ? style.onAccent : color.opacity(0.5))
                    }
                    .frame(width: 30, height: 30)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.pressable)
                .accessibilityLabel(Text(done ? tr("Marquer \(habit.name) comme non fait") : tr("Valider \(habit.name)")))

                Group {
                    if opensDetail {
                        NavigationLink { HabitDetailView(habitID: habit.id) } label: { title(color: color, streak: streak, rate: rate) }
                    } else {
                        Button(action: onEdit) { title(color: color, streak: streak, rate: rate) }
                    }
                }
                .buttonStyle(.pressable)
            }
            .padding(.leading, 2)
            .padding(.trailing, 12)
            .background(style.cristal.wellColor, in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            HabitHeatmapGrid(columns: weeks, doneColor: color, emptyColor: color.opacity(0.16))
        }
        .padding(.vertical, 4)
    }

    private func title(color: Color, streak: Int, rate: Double?) -> some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: habit.symbol)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(color)
                        .accessibilityHidden(true)
                    Text(habit.name).foregroundStyle(.primary)
                }
                Text(streak > 0 ? tr("Série de \(Fmt.plural(streak, tr("jour"), tr("jours")))") : tr("Pas encore de série"))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            if let rate {
                Text(Fmt.percent(rate))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
                    .accessibilityLabel(Text("\(tr("Régularité")) : \(Fmt.percent(rate))"))
            }
        }
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

struct HabitEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appStyle) private var style
    @State private var habit: Habit
    @State private var hasReminder: Bool
    @State private var reminderTime: Date
    @State private var notificationsDenied = false
    @State private var showsNotificationExplainer = false
    @State private var paywall: PaywallContext?
    /// « Supprimer l'habitude » asks first: its history and its streak go with it.
    @State private var confirmsDelete = false
    let isNew: Bool

    static let symbols = [
        "figure.run", "figure.walk", "dumbbell.fill", "figure.yoga", "brain.head.profile", "book.fill",
        "pencil", "drop.fill", "leaf.fill", "bed.double.fill", "fork.knife", "cup.and.saucer.fill",
        "music.note", "paintbrush.fill", "globe", "heart.fill", "sun.max.fill", "moon.fill",
        "phone.down.fill", "dollarsign.circle.fill",
    ]

    init(habit: Habit, isNew: Bool) {
        _habit = State(initialValue: habit)
        _hasReminder = State(initialValue: habit.reminderHour != nil)
        _reminderTime = State(initialValue: habit.reminderDate
            ?? DateMath.calendar.date(bySettingHour: 20, minute: 0, second: 0, of: Date()) ?? Date())
        self.isNew = isNew
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(tr("Nom")) {
                    TextField(tr("Méditer, lire, courir…"), text: $habit.name)
                }
                Section(tr("Icône")) {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 12) {
                        ForEach(Self.symbols, id: \.self) { symbol in
                            Button {
                                habit.symbol = symbol
                            } label: {
                                Image(systemName: symbol)
                                    .font(.system(size: 18, weight: .semibold))
                                    .foregroundStyle(habit.symbol == symbol ? style.onAccent : style.cristal.strong(habit.colorHex))
                                    .frame(width: 46, height: 46)
                                    .background(Circle().fill(habit.symbol == symbol ? style.cristal.strong(habit.colorHex) : style.cristal.category(habit.colorHex).opacity(0.13)))
                            }
                            .buttonStyle(.pressable)
                            .accessibilityLabel(tr("Icône \((Self.symbols.firstIndex(of: symbol) ?? 0) + 1)"))
                            .accessibilityAddTraits(habit.symbol == symbol ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 6)
                }
                Section(tr("Couleur")) {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 4)], spacing: 4) {
                        ForEach(Palette.freeAccents) { swatch in
                            ColorDot(hex: swatch.hex, isSelected: habit.colorHex == swatch.hex, size: 26) {
                                habit.colorHex = swatch.hex
                            }
                            .accessibilityLabel(Text(swatch.name))
                        }
                    }
                }
                Section {
                    Toggle(tr("Rappel quotidien"), isOn: $hasReminder)
                    if hasReminder {
                        DatePicker(tr("Heure"), selection: $reminderTime, displayedComponents: .hourAndMinute)
                            .environment(\.locale, Fmt.locale)
                    }
                } footer: {
                    if notificationsDenied {
                        Text(tr("Les notifications sont désactivées pour Ardane dans Réglages."))
                    }
                }
                if !isNew {
                    Section {
                        Button(tr("Supprimer l'habitude"), role: .destructive) {
                            confirmsDelete = true
                        }
                    }
                }
            }
            .styledList()
            .navigationTitle(isNew ? tr("Nouvelle habitude") : tr("Habitude"))
            .navigationBarTitleDisplayMode(.inline)
            .confirmationDialog(tr("Supprimer l'habitude ?"), isPresented: $confirmsDelete, titleVisibility: .visible) {
                Button(tr("Supprimer"), role: .destructive) {
                    NotificationScheduler.cancelHabitReminder(habit.id)
                    model.updateContent { content in content.habits.removeAll { $0.id == habit.id } }
                    dismiss()
                }
            } message: {
                Text(tr("Son historique et sa série seront effacés."))
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if isNew {
                        Button(tr("Annuler")) { dismiss() }
                    } else {
                        BackArrowButton { dismiss() }
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Enregistrer"), action: save)
                        .disabled(habit.name.trimmed.isEmpty)
                }
            }
            .onChange(of: hasReminder) { _, enabled in
                guard enabled else { return }
                Task {
                    // Explanation first (once), then the system prompt; a refusal leaves the habit without reminder.
                    if let state = await AppPermission.notifications.requestOrExplain(isPresented: $showsNotificationExplainer, request: requestNotifications) {
                        applyNotificationState(state)
                    }
                }
            }
            .permissionSheet(.notifications, isPresented: $showsNotificationExplainer, request: requestNotifications, onDismiss: applyNotificationState)
            .sheet(item: $paywall) { PaywallView(context: $0) }
        }
    }

    private func requestNotifications() async {
        _ = await NotificationScheduler.requestAuthorization()
    }

    private func applyNotificationState(_ state: PermissionState) {
        notificationsDenied = state == .denied
        if state != .granted { hasReminder = false }
    }

    private func save() {
        var saved = habit
        saved.name = saved.name.trimmed
        if hasReminder {
            let parts = DateMath.calendar.dateComponents([.hour, .minute], from: reminderTime)
            saved.reminderHour = parts.hour
            saved.reminderMinute = parts.minute
        } else {
            saved.reminderHour = nil
            saved.reminderMinute = nil
        }
        if model.content.habits.contains(where: { $0.id == saved.id }) {
            // An existing habit stays editable, whatever the plan.
            model.updateContent { content in
                if let index = content.habits.firstIndex(where: { $0.id == saved.id }) {
                    // The editor doesn't edit the days done: a day checked since it opened is kept.
                    var edited = saved
                    edited.completedDays = content.habits[index].completedDays
                    content.habits[index] = edited
                }
            }
        } else if !model.addHabit(saved) {
            // At the free limit: nothing is added, the paywall opens (the form stays open, the text kept).
            paywall = .habitLimit
            return
        }
        NotificationScheduler.syncHabitReminder(saved)
        dismiss()
    }
}

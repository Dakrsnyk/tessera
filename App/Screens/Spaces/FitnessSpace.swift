import SwiftUI

struct FitnessSpaceSections: View {
    @Environment(AppModel.self) private var model
    @Environment(SpaceSheets.self) private var sheets: SpaceSheets?

    var body: some View {
        let now = Date()
        let state = model.fitness
        let active = state.active.flatMap { $0.isFinished ? nil : $0 }
        Section {
            if let active, let exercise = active.currentExercise {
                VStack(alignment: .leading, spacing: 8) {
                    Text(active.routineName).font(.caption.weight(.semibold)).foregroundStyle(Color.secondary)
                    Text(exercise.name).font(.title3.weight(.semibold))
                    Text(tr("Série \(active.setIndex + 1)/\(exercise.sets) · \(FitnessTiles.setText(exercise, system: model.settings.unitSystem))"))
                        .foregroundStyle(Color.secondary)
                    if let rest = active.restEndsAt, rest > now {
                        HStack {
                            Image(systemName: "timer")
                            Text(tr("Repos : "))
                            Text(timerInterval: now...rest, countsDown: true).monospacedDigit()
                        }
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color(hex: "E5484D"))
                    }
                    ProgressView(value: Double(active.sets.count), total: Double(max(1, active.totalSets)))
                        .accessibilityLabel(tr("Progression"))
                        .accessibilityValue(tr("\(active.sets.count)/\(active.totalSets) séries"))
                        .tint(Color(hex: "E5484D"))
                }
                .padding(.vertical, 4)
                Button {
                    var accepted = false
                    model.update(\.fitness) { accepted = $0.completeNextSet(at: Date()) }
                    if accepted { Haptics.tap() }
                } label: {
                    Label(tr("Série faite"), systemImage: "checkmark.circle.fill").font(.headline)
                }
                Button(tr("Terminer la séance"), role: .destructive) {
                    model.update(\.fitness) { $0.finishActive(at: Date()) }
                }
            } else if let routine = state.routine(for: now) {
                ValueRow(title: routine.name, value: state.isScheduled(now) ? tr("Prévue aujourd'hui") : tr("Prochaine séance"), symbol: "figure.strengthtraining.traditional")
                Button {
                    model.update(\.fitness) { $0.startSession(routine, at: Date()) }
                } label: {
                    Label(tr("Commencer la séance"), systemImage: "play.fill").font(.headline)
                }
            } else {
                HintRow(text: tr("Crée ta première séance : ses exercices, séries, charges et temps de repos. Le widget Prochaine série la suit ensuite depuis l'écran d'accueil."))
            }
        } header: {
            Text(tr("Séance"))
        }

        Section(tr("Mes séances")) {
            ForEach(state.routines) { routine in
                Button {
                    sheets?.open { RoutineEditor(routine: routine) }
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(routine.name).foregroundStyle(Color.primary)
                        Text("\(Fmt.plural(routine.exercises.count, tr("exercice"), tr("exercices"))) · \(weekdays(routine.weekdays))")
                            .font(.caption)
                            .foregroundStyle(Color.secondary)
                    }
                }
            }
            .onDelete { offsets in
                model.update(\.fitness) { $0.routines.remove(atOffsets: offsets) }
            }
            Button {
                sheets?.open { RoutineEditor(routine: Routine(name: "", exercises: [ExerciseTemplate(name: "", sets: 3, reps: 10, weight: 0)])) }
            } label: {
                Label(tr("Nouvelle séance"), systemImage: "plus")
            }
        }

        Section {
            Stepper(value: Binding(get: { state.weeklyGoal }, set: { goal in model.setWeeklyWorkouts(goal) }), in: 1...7) {
                ValueRow(title: tr("Objectif"), value: tr("\(state.weeklyGoal) séances / semaine"))
            }
            // The weight lives in « Mes informations »: changing it here changes it everywhere.
            OptionalNumberRow(title: tr("Poids"), value: Binding<Double?>(get: { model.profile.weightKg }, set: { model.setWeight($0) }).weight(in: model.settings.unitSystem), unit: model.settings.unitSystem.weightUnit)
            ValueRow(title: tr("Cette semaine"), value: tr("\(FitnessMath.workouts(inWeekOf: now, state)) séances"), symbol: "flame.fill")
            ValueRow(title: tr("Volume"), value: Units.loadText(kilograms: FitnessMath.weeklyVolume(state, weekOf: now).reduce(0, +), in: model.settings.unitSystem, digits: 0), symbol: "scalemass")
            if let best = FitnessMath.records(state).first {
                // The records are part of the progress: Premium (kept, shown again with Premium).
                if model.isPremium {
                    ValueRow(title: tr("Meilleur record"), value: "\(best.exercise) · \(Units.loadText(kilograms: best.weight, in: model.settings.unitSystem, digits: 0))", symbol: "trophy.fill")
                } else {
                    Button {
                        sheets?.open { PaywallView(context: .fitnessProgress) }
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: "trophy.fill")
                                .foregroundStyle(Color.accentColor)
                                .frame(width: 22)
                            Text(tr("Meilleur record")).foregroundStyle(Color.primary)
                            Spacer()
                            PremiumBadge()
                        }
                    }
                }
            }
        } header: {
            Text(tr("Suivi"))
        } footer: {
            Text(tr("Le poids sert à estimer les calories brûlées. Estimation indicative."))
        }
    }

    private func weekdays(_ days: [Int]) -> String {
        guard !days.isEmpty else { return tr("à la demande") }
        let names = ["lun.", "mar.", "mer.", "jeu.", "ven.", "sam.", "dim."]
        return days.compactMap { names[safe: $0 - 1] }.joined(separator: ", ")
    }
}

/// A session of the program: its name and days, then the two ways to add an exercise (from the library,
/// Premium; written by the person, free), then its exercises with their sets, reps, load and rest.
struct RoutineEditor: View {
    @Environment(AppModel.self) private var model
    @State var routine: Routine
    @State private var picking = false
    @State private var info: ExerciseInfo?
    @State private var paywall: PaywallContext?
    /// The exercise held to be moved, how far the finger went since the last swap, and what was already swapped.
    @State private var heldID: UUID?
    @State private var swapped: CGFloat = 0
    @State private var heights: [UUID: CGFloat] = [:]

    var body: some View {
        ScrollViewReader { proxy in
            form
                .miniAppTour(.fitness, onlyStep: 1)
                .onPreferenceChange(ExerciseHeightsKey.self) { heights = $0 }
                // An exercise added from the top of the form: shown where it lands, at the end.
                .onChange(of: routine.exercises.count) { old, new in
                    guard new > old, let added = routine.exercises.last?.id else { return }
                    withAnimation { proxy.scrollTo(added, anchor: .top) }
                }
        }
        .sheet(isPresented: $picking) {
            NavigationStack {
                ExerciseLibraryPage { picked in
                    routine.exercises.removeAll { $0.name.trimmed.isEmpty }
                    routine.exercises.append(ExerciseTemplate(name: picked.name, sets: 3, reps: 10, weight: 0, exerciseID: picked.id))
                    picking = false
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(tr("Fermer")) { picking = false }
                    }
                }
            }
        }
        .sheet(item: $info) { ExerciseInfoSheet(exercise: $0) }
        .sheet(item: $paywall) { PaywallView(context: $0) }
    }

    private var form: some View {
        SheetForm(title: routine.name.isEmpty ? tr("Nouvelle séance") : routine.name, canSave: !routine.name.trimmed.isEmpty, onSave: save) {
            Section {
                TextField(tr("Nom (haut du corps, jambes…)"), text: $routine.name)
                    .accessibilityIdentifier("routine-name")
                WeekdayPicker(selection: $routine.weekdays)
            } footer: {
                Text(tr("Les jours choisis décident de la séance proposée chaque jour."))
            }
            // Right under the name and the days, to be seen from the start.
            Section {
                Button {
                    if model.isPremium { picking = true } else { paywall = .exerciseLibrary }
                } label: {
                    HStack {
                        Label(tr("Choisir dans la bibliothèque"), systemImage: "books.vertical")
                        if !model.isPremium {
                            Spacer()
                            PremiumBadge()
                        }
                    }
                }
                .accessibilityIdentifier("routine-library")
                .tourAnchor(.fitness, 1)
                Button {
                    routine.exercises.append(ExerciseTemplate(name: "", sets: 3, reps: 10, weight: 0))
                } label: {
                    Label(tr("Ajouter un exercice"), systemImage: "plus")
                }
                .accessibilityIdentifier("routine-add-exercise")
            }
            ForEach($routine.exercises) { $exercise in
                let lifted = heldID == exercise.id
                Section {
                    Group {
                    HStack {
                        TextField(tr("Exercice"), text: $exercise.name)
                            .accessibilityIdentifier("exercise-name")
                        if let known = exercise.info {
                            // The exercise sheet is Premium; the exercise itself keeps working.
                            let isOpen = model.canOpenExercise(known.id)
                            Button {
                                if isOpen { info = known } else { paywall = .exerciseLibrary }
                            } label: {
                                if isOpen {
                                    Image(systemName: "info.circle")
                                } else {
                                    PremiumBadge(compact: true)
                                }
                            }
                            .buttonStyle(.borderless)
                            .accessibilityLabel(Text(tr("Fiche de l'exercice")))
                        }
                    }
                    // A name typed by hand: the exercise of the library it is understood as (its statistics and demonstration).
                    if exercise.exerciseID == nil, exercise.name.trimmed.count >= 2, let known = exercise.info {
                        Label(tr("Reconnu : \(known.name)"), systemImage: "checkmark.seal")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    // Suggestions from the library while the name is typed by hand, for everyone (CEO, 2026-11-24): the
                    // exercise can be picked without Premium; only its sheet is Premium (the badge above).
                    if exercise.exerciseID == nil, exercise.name.trimmed.count >= 2,
                       !ExerciseLibrary.search(exercise.name).prefix(3).contains(where: { $0.name == exercise.name.trimmed }) {
                        ForEach(ExerciseLibrary.search(exercise.name).prefix(3)) { suggestion in
                            Button {
                                exercise.name = suggestion.name
                                exercise.exerciseID = suggestion.id
                            } label: {
                                Label(suggestion.name, systemImage: "sparkle.magnifyingglass")
                                    .font(.subheadline)
                            }
                        }
                    }
                    Picker(tr("Type"), selection: Binding(get: { exercise.isCardio }, set: { isCardio in
                        exercise.cardioFlag = isCardio
                        if isCardio { exercise.sets = 1; exercise.reps = 0; exercise.weight = 0 } else if exercise.reps == 0 { exercise.reps = 10 }
                    })) {
                        Text(tr("Musculation")).tag(false)
                        Text(tr("Cardio")).tag(true)
                    }
                    .pickerStyle(.segmented)
                    if exercise.isCardio {
                        CardioFields(entry: $exercise.cardioPlan, kind: exercise.cardioKind)
                    } else {
                    Stepper(tr("Séries : \(exercise.sets)"), value: $exercise.sets, in: 1...12)
                    Stepper(tr("Répétitions : \(exercise.reps)"), value: $exercise.reps, in: 1...50)
                    NumberRow(title: tr("Charge"), value: $exercise.weight.weight(in: model.settings.unitSystem), unit: model.settings.unitSystem.weightUnit)
                    }
                    Stepper(tr("Repos : \(exercise.restSeconds) s"), value: $exercise.restSeconds, in: 15...600, step: 15)
                    TextField(tr("Tempo (ex. 3-1-1-0)"), text: $exercise.tempo)
                    TextField(tr("Notes", context: "text"), text: $exercise.notes)
                    }
                    .exerciseHeight(exercise.id)
                    // The held exercise is lifted as one block (PDG, 2026-11-22): its whole card takes the accent
                    // tint, and the section moves as a whole each time it passes a neighbour (no row left behind).
                    .listRowBackground(Rectangle().fill(lifted ? AnyShapeStyle(Color.accentColor.opacity(0.18)) : AnyShapeStyle(AppFill.cardFill)))
                } header: {
                    reorderHeader(for: exercise.id)
                }
                .id(exercise.id)
            }
            if routine.exercises.count > 1 {
                Section {
                    Button(tr("Retirer le dernier exercice"), role: .destructive) {
                        routine.exercises.removeLast()
                    }
                }
            }
        }
    }

    /// Above an exercise: its number, to hold then move up or down (like a card of Mon Quotidien), and in the
    /// top right corner two arrows that move it one place up or down (PDG, 2026-11-22). VoiceOver gets « Monter » and
    /// « Descendre ». The fields below stay editable by a simple touch.
    private func reorderHeader(for id: UUID) -> some View {
        let index = routine.exercises.firstIndex { $0.id == id } ?? 0
        let position = index + 1
        return HStack(spacing: 8) {
            Text(tr("Exercice \(position)"))
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .contentShape(Rectangle())
                .overlay { DailyHoldToMove(onMove: { hold(id, $0) }, onDrop: drop) }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(tr("Déplacer l'exercice")))
                .accessibilityValue(Text("\(position)"))
                .accessibilityAction(named: Text(tr("Monter"))) { shift(id, by: -1) }
                .accessibilityAction(named: Text(tr("Descendre"))) { shift(id, by: 1) }
            moveArrow("arrow.up", label: tr("Monter"), enabled: index > 0) { shift(id, by: -1) }
            moveArrow("arrow.down", label: tr("Descendre"), enabled: index + 1 < routine.exercises.count) { shift(id, by: 1) }
        }
        .font(.footnote.weight(.semibold))
        .textCase(nil)
    }

    private func moveArrow(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.footnote.weight(.bold))
                .foregroundStyle(enabled ? Color.accentColor : Color.secondary.opacity(0.4))
                .frame(width: 36, height: 36)
                .background(Color.accentColor.opacity(enabled ? 0.14 : 0.06), in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.borderless)
        .disabled(!enabled)
        .accessibilityLabel(Text(label))
    }

    private func height(of id: UUID) -> CGFloat { (heights[id] ?? 260) + 40 }

    /// The finger moves: the exercise swaps with its neighbour once it has passed half of it, live.
    private func hold(_ id: UUID, _ drag: DailyCardDrag) {
        if heldID != id {
            heldID = id
            swapped = 0
            Haptics.tap()
        }
        var dy = drag.translation.height - swapped
        while let index = routine.exercises.firstIndex(where: { $0.id == id }) {
            let target: Int
            if dy > 0, index + 1 < routine.exercises.count { target = index + 1 }
            else if dy < 0, index > 0 { target = index - 1 }
            else { break }
            let step = height(of: routine.exercises[target].id)
            guard abs(dy) > step / 2 else { break }
            let sign: CGFloat = dy > 0 ? 1 : -1
            withAnimation(.snappy) {
                routine.exercises = ExerciseReorder.move(routine.exercises, from: index, to: target)
            }
            swapped += sign * step
            dy -= sign * step
            Haptics.tap()
        }
    }

    private func drop() {
        withAnimation(.snappy) {
            heldID = nil
        }
        swapped = 0
    }

    private func shift(_ id: UUID, by delta: Int) {
        guard let index = routine.exercises.firstIndex(where: { $0.id == id }) else { return }
        let target = index + delta
        guard routine.exercises.indices.contains(target) else { return }
        withAnimation { routine.exercises = ExerciseReorder.move(routine.exercises, from: index, to: target) }
    }

    private func save() {
        var saved = routine
        saved.name = saved.name.trimmed
        saved.exercises = saved.exercises.filter { !$0.name.trimmed.isEmpty }
        model.update(\.fitness) { state in
            if let index = state.routines.firstIndex(where: { $0.id == saved.id }) {
                state.routines[index] = saved
            } else {
                state.routines.append(saved)
            }
        }
    }
}

import SwiftUI

/// The workout as it happens: the exercise and set now, what to lift (changeable before the set),
/// the rest, what was done, and the exercise sheet one tap away without leaving the session.
/// Free: running any session and logging its sets, adding an exercise the person writes. Premium: the
/// library (sheets, picking from it) and what was lifted last time on an exercise.
struct FitnessSessionPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var reps = 10
    @State private var weight: Double = 0
    /// What the cardio set shown holds (duration, distance…), when the exercise is cardio.
    @State private var cardio = CardioEntry()
    @State private var info: ExerciseInfo?
    @State private var editingSet: SetLog?
    @State private var picking = false
    /// An exercise the person writes (or one of « Mes exercices »), added to the session.
    @State private var writing = false
    @State private var paywall: PaywallContext?
    @State private var confirmFinish = false
    /// « Annuler la séance » once sets were logged: asked first, they would be lost.
    @State private var confirmCancel = false
    /// The explanation before the notification prompt (the rest alert), shown once when a first rest starts.
    @State private var asksNotifications = false
    /// Whether notifications are allowed: without them, the end of a rest is silent once the screen is locked.
    @State private var restAlertState: PermissionState?
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.appStyle) private var style
    private var palette: CristalPalette { CristalPalette.of(style.id) }

    private var accentHex: String { MiniApp.fitness.colorHex }

    var body: some View {
        let state = model.fitness
        Group {
            if let session = state.active, !session.isFinished, !session.isIdle(at: Date()), let exercise = session.currentExercise {
                live(session: session, exercise: exercise, state: state)
            } else {
                chooser(state: state)
            }
        }
        .navigationTitle(tr("Séance"))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $info) { exercise in
            ExerciseInfoSheet(exercise: exercise)
        }
        .sheet(item: $editingSet) { set in
            SetEditor(set: set)
        }
        .sheet(isPresented: $picking, onDismiss: dropEmptySession) {
            NavigationStack {
                ExerciseLibraryPage { picked in
                    let template = FitnessMath.sessionTemplate(for: picked, model.fitness)
                    model.update(\.fitness) { state in
                        state.active?.append(template)
                        state.noteUsed(picked.id)
                    }
                    picking = false
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(tr("Fermer")) { picking = false }
                    }
                }
            }
        }
        .sheet(isPresented: $writing, onDismiss: dropEmptySession) {
            SessionExerciseForm { template in
                model.update(\.fitness) { $0.active?.append(template) }
            }
        }
        .sheet(item: $paywall) { PaywallView(context: $0) }
        .permissionSheet(.notifications, isPresented: $asksNotifications, request: requestNotifications) { _ in
            // Allowed now: the alert of the rest under way is set right away.
            let fitness = model.fitness
            Task { await WorkoutLiveActivity.sync(fitness) }
            Task { await refreshRestAlertState() }
        }
        .task { await refreshRestAlertState() }
        // Back from the Settings, where notifications may have been allowed.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await refreshRestAlertState() } }
        }
    }

    /// « Séance libre » closed without choosing an exercise: the empty session goes away instead of staying « en cours ».
    private func dropEmptySession() {
        guard let active = model.fitness.active, active.exercises.isEmpty, !active.hasSteps else { return }
        model.update(\.fitness) { $0.cancelActive() }
    }

    private func requestNotifications() async {
        _ = await NotificationScheduler.requestAuthorization()
    }

    /// Once ever, when a rest starts and notifications were never asked: the explanation, then the system prompt.
    /// Whatever the answer (« Plus tard » included), it is not offered again at the next sets: the reminders of the
    /// settings stay the way to turn notifications on. Already allowed or refused: nothing (a refusal is respected,
    /// the rest then ends without an alert).
    private func offerRestAlert() {
        #if DEBUG
        // Captures of the test build (`-screenshotScreen`): no sheet over the session in the ads and the videos.
        if UserDefaults.standard.string(forKey: "screenshotScreen") != nil { return }
        #endif
        guard !RestAlertOffer.wasMade() else { return }
        Task {
            let state = await AppPermission.notifications.currentState()
            guard RestAlertOffer.shouldOffer(state: state, alreadyOffered: RestAlertOffer.wasMade()) else { return }
            RestAlertOffer.markMade()
            _ = await AppPermission.notifications.requestOrExplain(isPresented: $asksNotifications, request: requestNotifications)
        }
    }

    /// The library: picking from it is Premium.
    private func openLibrary() {
        if model.isPremium { picking = true } else { paywall = .exerciseLibrary }
    }

    /// The ⓘ of a library exercise: its sheet with Premium, else the small Premium badge and the paywall.
    @ViewBuilder
    private func infoLabel(_ exercise: ExerciseInfo, font: Font) -> some View {
        if model.canOpenExercise(exercise.id) {
            Image(systemName: "info.circle")
                .font(font)
                .foregroundStyle(palette.fitnessText)
        } else {
            PremiumBadge(compact: true)
        }
    }

    private func openInfo(_ exercise: ExerciseInfo) {
        if model.canOpenExercise(exercise.id) { info = exercise } else { paywall = .exerciseLibrary }
    }

    // MARK: Live

    private func live(session: WorkoutSession, exercise: ExerciseTemplate, state: FitnessState) -> some View {
        let now = Date()
        let expectedPosition = state.position
        // What was lifted last time is the exercise's data: Premium.
        let last: FitnessMath.ExerciseSession? = exercise.info.flatMap { known in
            guard model.canOpenExercise(known.id) else { return nil }
            return FitnessMath.history(of: known, state).last(where: { past in !DateMath.isSameDay(past.date, now) })
        }
        return MiniAppScroll {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.routineName).font(.headline)
                    HStack(spacing: 4) {
                        Image(systemName: "timer")
                        Text(session.start, style: .timer).monospacedDigit()
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                Spacer()
                Text(tr("\(session.sets.count)/\(session.totalSets) séries"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            ProgressView(value: Double(session.sets.count), total: Double(max(1, session.totalSets)))
                .accessibilityLabel(tr("Progression"))
                .accessibilityValue(tr("\(session.sets.count)/\(session.totalSets) séries"))
                .tint(palette.fitnessText)

            // The exercise now.
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tr("Série \(session.setIndex + 1) sur \(exercise.plannedSets)"))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(palette.fitnessText)
                        Text(exercise.name).font(.title2.weight(.bold))
                        if exercise.isCardio {
                            if let before = last?.sets.last?.cardio {
                                Text(tr("La dernière fois : \(before.summary(in: model.settings.unitSystem))"))
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        } else if let last, let best = last.best {
                            Text(tr("La dernière fois : \(Units.loadText(kilograms: best.weight, in: model.settings.unitSystem)) × \(best.reps)"))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if let exerciseInfo = exercise.info {
                        Button {
                            openInfo(exerciseInfo)
                        } label: {
                            infoLabel(exerciseInfo, font: .title2)
                                .frame(width: 44, height: 44)
                        }
                        .accessibilityLabel(Text(tr("Fiche de l'exercice")))
                        .accessibilityIdentifier("session-info")
                    }
                }
                if exercise.isCardio {
                    cardioAdjusters(kind: exercise.cardioKind)
                } else {
                HStack(spacing: 12) {
                    adjuster(title: tr("Répétitions"), value: "\(reps)") {
                        reps = max(1, reps - 1)
                    } plus: {
                        reps = min(100, reps + 1)
                    }
                    adjuster(title: tr("Charge"), value: weight > 0 ? Units.loadText(kilograms: weight, in: model.settings.unitSystem) : tr("Corps")) {
                        weight = Units.steppedLoad(kilograms: weight, direction: -1, in: model.settings.unitSystem)
                    } plus: {
                        weight = Units.steppedLoad(kilograms: weight, direction: 1, in: model.settings.unitSystem)
                    }
                }
                }
                if let rest = session.restEndsAt {
                    // Redrawn every second: at zero the countdown gives way to « Prêt » instead of staying at 0:00.
                    // At the end: the « ding » and two vibrations (`RestChime`), or the notification screen locked.
                    TimelineView(.periodic(from: now, by: 1)) { context in
                        restRow(until: rest, at: context.date)
                    }
                    if let restAlertState, restAlertState != .granted {
                        restAlertHint
                    }
                } else if let paused = session.restPausedRemaining {
                    HStack {
                        Label(tr("Repos en pause · \(Duration.seconds(paused).formatted(.time(pattern: .minuteSecond)))"), systemImage: "pause.circle")
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(palette.fitnessText)
                        Spacer()
                        Button(tr("Reprendre")) {
                            model.update(\.fitness) { $0.resumeRest(at: Date()) }
                        }
                        .font(.subheadline.weight(.semibold))
                        Button(tr("Passer le repos")) {
                            model.update(\.fitness) { $0.skipRest() }
                        }
                        .font(.subheadline.weight(.semibold))
                    }
                    .padding(12)
                    .background(palette.tintColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                MiniActionButton(title: tr("Série faite"), symbol: "checkmark.circle.fill", colorHex: accentHex) {
                    completeSet()
                }
                .accessibilityIdentifier("session-set-done")
                // The set shown is passed: not done, not counted; the session moves to the next one.
                Button {
                    var accepted = false
                    model.update(\.fitness) { accepted = $0.skipSet(at: Date()) }
                    if accepted { Haptics.tap() }
                } label: {
                    Label(tr("Passer la série"), systemImage: "forward.fill")
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("session-skip-set")
                if session.hasSteps {
                    // A « Série faite » or « Passer » touched by mistake (here, on the Lock Screen or a widget).
                    Button {
                        var accepted = false
                        model.update(\.fitness) { accepted = $0.undoLastSet(at: Date()) }
                        if accepted { Haptics.tap() }
                    } label: {
                        Label(tr("Annuler la dernière série"), systemImage: "arrow.uturn.backward")
                    }
                    .font(.subheadline)
                    .frame(maxWidth: .infinity)
                    .accessibilityIdentifier("session-undo-set")
                }
                // Drawn for this position: a second tap on the same drawing is ignored (it would pass two exercises).
                Button(tr("Passer cet exercice")) {
                    var accepted = false
                    model.update(\.fitness) { accepted = $0.skipExercise(at: Date(), expecting: expectedPosition) }
                    if accepted { Haptics.tap() }
                }
                .accessibilityIdentifier("session-skip-exercise")
                .font(.subheadline)
                .frame(maxWidth: .infinity)
            }
            .card()

            // The whole session.
            VStack(alignment: .leading, spacing: 10) {
                MiniSectionTitle(title: tr("La séance"))
                MiniRowsCard {
                    ForEach(Array(session.exercises.enumerated()), id: \.element.id) { index, item in
                        exerciseRow(item, index: index, session: session)
                        if index < session.exercises.count - 1 { MiniDivider() }
                    }
                }
                Button {
                    openLibrary()
                } label: {
                    HStack(spacing: 8) {
                        Label(tr("Choisir dans la bibliothèque"), systemImage: "books.vertical").font(.subheadline.weight(.semibold))
                        if !model.isPremium { PremiumBadge() }
                    }
                }
                .accessibilityIdentifier("session-library")
                Button {
                    writing = true
                } label: {
                    Label(tr("Ajouter un exercice"), systemImage: "plus.circle.fill").font(.subheadline.weight(.semibold))
                }
                .accessibilityIdentifier("session-add")
            }

            Button(role: .destructive) {
                confirmFinish = true
            } label: {
                Text(tr("Terminer la séance")).frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier("session-finish")
            .confirmationDialog(tr("Terminer la séance ?"), isPresented: $confirmFinish, titleVisibility: .visible) {
                Button(tr("Terminer et enregistrer")) {
                    model.update(\.fitness) { $0.finishActive(at: Date()) }
                    Haptics.success()
                    dismiss()
                }
            } message: {
                Text(tr("Les séries faites sont enregistrées dans l'historique."))
            }

            // Started by mistake: the session goes away and counts for nothing.
            Button(role: .destructive) {
                if session.sets.isEmpty { cancelSession() } else { confirmCancel = true }
            } label: {
                Label(tr("Annuler la séance"), systemImage: "xmark")
                    .font(.subheadline)
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .accessibilityIdentifier("session-cancel")
            .confirmationDialog(tr("Annuler la séance ? Elle ne sera pas comptée."), isPresented: $confirmCancel, titleVisibility: .visible) {
                Button(tr("Annuler la séance"), role: .destructive) { cancelSession() }
            }
        }
        .tint(palette.fitnessText)
        .onAppear { load(exercise) }
        .onChange(of: "\(session.exerciseIndex)-\(session.setIndex)") { _, _ in
            if let current = model.fitness.active?.currentExercise { load(current) }
        }
    }

    /// The rest between two sets: the countdown, then « Prêt » once it is over (the alert is `RestNotifier`).
    @ViewBuilder
    private func restRow(until rest: Date, at date: Date) -> some View {
        let running = rest > date
        HStack {
            Label {
                if running {
                    Text(timerInterval: date...rest, countsDown: true).monospacedDigit()
                } else {
                    Text(tr("Prêt"))
                }
            } icon: {
                Image(systemName: running ? "hourglass" : "checkmark.circle")
            }
            .font(.title3.weight(.semibold))
            .foregroundStyle(palette.fitnessText)
            Spacer()
            if running {
                Button {
                    model.update(\.fitness) { $0.pauseRest(at: Date()) }
                } label: {
                    Image(systemName: "pause.fill")
                }
                .accessibilityLabel(Text(tr("Mettre le repos en pause")))
                Button {
                    model.update(\.fitness) { $0.adjustRest(by: -15, at: Date()) }
                } label: {
                    Text(verbatim: "− 15 s")
                }
                .font(.subheadline.weight(.semibold))
                .accessibilityLabel(Text(tr("Raccourcir le repos de 15 secondes")))
                Button {
                    model.update(\.fitness) { $0.adjustRest(by: 15, at: Date()) }
                } label: {
                    Text(verbatim: "+ 15 s")
                }
                .font(.subheadline.weight(.semibold))
                .accessibilityLabel(Text(tr("Allonger le repos de 15 secondes")))
                Button(tr("Passer le repos")) {
                    model.update(\.fitness) { $0.skipRest() }
                }
                .font(.subheadline.weight(.semibold))
            }
        }
        .padding(12)
        .background(palette.tintColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    /// Reads again whether notifications are allowed (for `restAlertHint`). The end of the rest itself rings through
    /// `RestChime` with the app open, through `RestNotifier`'s notification once locked or in the background.
    private func refreshRestAlertState() async {
        restAlertState = await AppPermission.notifications.currentState()
    }

    /// Notifications not allowed: the rest ends silently once the screen is locked. « Autoriser » explains and asks
    /// (or, refused before, offers the Settings).
    private var restAlertHint: some View {
        HStack(spacing: 10) {
            Image(systemName: "bell.slash")
                .foregroundStyle(.secondary)
            Text(tr("Écran verrouillé, la fin du repos ne sonne qu'avec les notifications."))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button(tr("Autoriser")) {
                Task {
                    _ = await AppPermission.notifications.requestOrExplain(isPresented: $asksNotifications, request: requestNotifications)
                    await refreshRestAlertState()
                }
            }
            .font(.footnote.weight(.semibold))
        }
        .padding(.horizontal, 4)
        .accessibilityIdentifier("session-rest-alert-hint")
    }

    /// Drops the session in progress: never in the history, nor in the week, streak or records.
    private func cancelSession() {
        Haptics.tap()
        model.update(\.fitness) { $0.cancelActive() }
        dismiss()
    }

    private func load(_ exercise: ExerciseTemplate) {
        reps = exercise.reps
        weight = exercise.weight
        cardio = exercise.cardioPlan
    }

    /// Duration and distance (and by machine the incline, floors, level) of a cardio set, with the pace worked out.
    private func cardioAdjusters(kind: CardioKind?) -> some View {
        let system = model.settings.unitSystem
        let distanceStep = system == .imperial ? 0.1 * CardioEntry.kmPerMile : 0.1
        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                adjuster(title: tr("Durée"), value: tr("\(Int(safely: cardio.minutes)) min")) {
                    cardio.minutes = max(0, cardio.minutes - 1)
                } plus: {
                    cardio.minutes = min(600, cardio.minutes + 1)
                }
                adjuster(title: tr("Distance"), value: CardioEntry.distanceText(km: cardio.km, in: system)) {
                    cardio.km = max(0, ((cardio.km - distanceStep) * 100).rounded() / 100)
                } plus: {
                    cardio.km = min(1000, ((cardio.km + distanceStep) * 100).rounded() / 100)
                }
            }
            if let kind, kind.usesIncline || kind.usesFloors || kind.usesLevel {
                HStack(spacing: 12) {
                    if kind.usesIncline {
                        adjuster(title: tr("Inclinaison"), value: "\(CardioEntry.num(cardio.incline)) %") {
                            cardio.incline = max(0, cardio.incline - 0.5)
                        } plus: {
                            cardio.incline = min(40, cardio.incline + 0.5)
                        }
                    }
                    if kind.usesFloors {
                        adjuster(title: tr("Étages"), value: "\(cardio.floors)") {
                            cardio.floors = max(0, cardio.floors - 1)
                        } plus: {
                            cardio.floors = min(1000, cardio.floors + 1)
                        }
                    }
                    if kind.usesLevel {
                        adjuster(title: tr("Niveau"), value: "\(cardio.level)") {
                            cardio.level = max(0, cardio.level - 1)
                        } plus: {
                            cardio.level = min(50, cardio.level + 1)
                        }
                    }
                }
            }
            if let pace = cardio.paceText(in: system) {
                Text(tr("Allure : \(pace)"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
    }

    private func completeSet() {
        let doneReps = reps
        let doneWeight = weight
        let doneCardio = cardio
        var accepted = false
        model.update(\.fitness) { state in
            guard var session = state.active, let current = session.currentExercise else { return }
            _ = session.completeSet(at: Date(), reps: doneReps, weight: doneWeight, cardio: current.isCardio ? doneCardio : nil)
            accepted = true
            // What was really lifted becomes the plan for the next sets of this exercise.
            if session.setIndex > 0, session.exercises.indices.contains(session.exerciseIndex) {
                if current.isCardio {
                    session.exercises[session.exerciseIndex].cardioPlan = doneCardio
                } else {
                    session.exercises[session.exerciseIndex].reps = doneReps
                    session.exercises[session.exerciseIndex].weight = doneWeight
                }
            }
            state.active = session
            if let id = session.sets.last?.exerciseID { state.noteUsed(id) }
            if session.isFinished { state.finishActive(at: Date()) }
        }
        // Light and once, for a set really logged.
        if accepted { Haptics.tap() }
        if accepted, model.fitness.active?.restEndsAt != nil { offerRestAlert() }
    }

    private func adjuster(title: String, value: String, minus: @escaping () -> Void, plus: @escaping () -> Void) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            HStack(spacing: 4) {
                Button(action: minus) {
                    Image(systemName: "minus").font(.headline).tapTarget()
                }
                .accessibilityLabel(tr("Diminuer : \(title)"))
                Text(value)
                    .font(.headline)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                Button(action: plus) {
                    Image(systemName: "plus").font(.headline).tapTarget()
                }
                .accessibilityLabel(tr("Augmenter : \(title)"))
            }
            .foregroundStyle(palette.fitnessText)
        }
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(palette.wellColor, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func exerciseRow(_ item: ExerciseTemplate, index: Int, session: WorkoutSession) -> some View {
        let done = session.sets.filter { $0.exercise == item.name && (item.exerciseID == nil || $0.exerciseID == nil || $0.exerciseID == item.exerciseID) }
        let passed = session.skipped.filter { $0.exerciseIndex == index }.count
        let isCurrent = index == session.exerciseIndex
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Image(systemName: index < session.exerciseIndex ? "checkmark.circle.fill" : (isCurrent ? "play.circle.fill" : "circle"))
                    .foregroundStyle(index <= session.exerciseIndex ? palette.fitnessText : .secondary)
                Text(item.name).font(.subheadline.weight(isCurrent ? .semibold : .regular))
                Spacer()
                Text(FitnessPlan.setText(item, system: model.settings.unitSystem)).font(.caption).foregroundStyle(.secondary).monospacedDigit()
                if let exerciseInfo = item.info {
                    Button {
                        openInfo(exerciseInfo)
                    } label: {
                        infoLabel(exerciseInfo, font: .body)
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(Text(tr("Fiche de \(item.name)")))
                }
            }
            if !done.isEmpty || passed > 0 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(done) { set in
                            Button {
                                editingSet = set
                            } label: {
                                Text(set.cardio?.summary(in: model.settings.unitSystem) ?? (set.weight > 0 ? "\(Units.loadNumber(kilograms: set.weight, in: model.settings.unitSystem)) × \(set.reps)" : tr("\(set.reps) reps")))
                                    .font(.caption.weight(.semibold))
                                    .monospacedDigit()
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(palette.fitness.opacity(0.12), in: Capsule())
                            }
                            .buttonStyle(.pressable)
                        }
                        // The sets passed: shown apart, neither done nor left to do.
                        ForEach(0..<passed, id: \.self) { _ in
                            Label(tr("Passée"), systemImage: "forward.fill")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .overlay(Capsule().strokeBorder(Color.secondary.opacity(0.4), style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
                        }
                    }
                }
            }
        }
        .padding(.vertical, 10)
    }

    // MARK: No session

    private func chooser(state: FitnessState) -> some View {
        MiniAppScroll {
            if state.justFinishedSession(at: Date()) != nil {
                // The last « Série faite » or « Passer » finished the session by mistake: it comes back in progress.
                Button {
                    var accepted = false
                    model.update(\.fitness) { accepted = $0.undoLastSet(at: Date()) }
                    if accepted { Haptics.tap() }
                } label: {
                    Label(tr("Annuler la dernière série"), systemImage: "arrow.uturn.backward")
                        .font(.subheadline.weight(.semibold))
                }
                .accessibilityIdentifier("session-undo-finish")
            }
            Text(tr("Choisis la séance à faire."))
                .font(.headline)
            if state.routines.isEmpty {
                Text(tr("Aucune séance dans ton programme : crée-en une dans Programme."))
                    .foregroundStyle(.secondary)
            }
            MiniRowsCard {
                ForEach(Array(state.routines.enumerated()), id: \.element.id) { index, routine in
                    Button {
                        Haptics.success()
                        model.update(\.fitness) { $0.startSession(routine, at: Date()) }
                    } label: {
                        MiniRow(symbol: "play.fill", colorHex: accentHex, title: routine.name,
                                detail: tr("\(Fmt.plural(routine.exercises.count, tr("exercice"), tr("exercices"))) · environ \(FitnessPlan.minutes(routine)) min"))
                    }
                    .buttonStyle(.pressable)
                    if index < state.routines.count - 1 { MiniDivider() }
                }
                if !state.routines.isEmpty { MiniDivider() }
                Button {
                    model.update(\.fitness) { state in
                        state.startSession(Routine(name: tr("Séance libre"), exercises: []), at: Date())
                    }
                    // From the library with Premium, else written by the person.
                    if model.isPremium { picking = true } else { writing = true }
                } label: {
                    MiniRow(symbol: "sparkles", colorHex: accentHex, title: tr("Séance libre"), detail: tr("Ajoute les exercices au fur et à mesure"))
                }
                .buttonStyle(.pressable)
            }
        }
    }
}

/// An exercise written by the person, or one of « Mes exercices », added to the session in progress
/// with its sets, reps, load and rest (free, without the library).
struct SessionExerciseForm: View {
    let onAdd: (ExerciseTemplate) -> Void
    @Environment(AppModel.self) private var model
    @State private var name = ""
    @State private var sets = 3
    @State private var reps = 10
    @State private var weight: Double = 0
    @State private var rest = 90
    /// « Musculation » or « Cardio »: nil follows what the name says (tapis, vélo…), a tap on the picker fixes it.
    @State private var cardioChoice: Bool?
    @State private var cardioPlan = CardioEntry(minutes: 20)

    private var isCardio: Bool {
        cardioChoice ?? (CardioKind.detect(name: name, exerciseID: recognized?.id) != nil)
    }

    var body: some View {
        let mine = model.fitness.customExercises
        SheetForm(title: tr("Ajouter un exercice"), canSave: !name.trimmed.isEmpty, onSave: save) {
            Section {
                TextField(tr("Exercice"), text: $name)
                    .accessibilityIdentifier("session-exercise-name")
                // The exercise of the library a typed name is understood as (its statistics and demonstration).
                if let known = recognized {
                    Label(tr("Reconnu : \(known.name)"), systemImage: "checkmark.seal")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("session-exercise-recognized")
                }
                // The exercises of the library that match what is typed, to pick one (free: the exercise is linked,
                // with its statistics; its sheet stays Premium). Hidden once the name is one of them.
                ForEach(suggestions) { suggestion in
                    Button {
                        name = suggestion.name
                    } label: {
                        Label(suggestion.name, systemImage: "sparkle.magnifyingglass")
                            .font(.subheadline)
                    }
                    .accessibilityIdentifier("session-exercise-suggestion")
                }
            }
            if !mine.isEmpty {
                Section(tr("Mes exercices")) {
                    ForEach(mine) { custom in
                        Button {
                            choose(custom)
                        } label: {
                            HStack {
                                Text(custom.name).foregroundStyle(Color.primary)
                                Spacer()
                                if custom.name == name.trimmed {
                                    Image(systemName: "checkmark")
                                }
                            }
                        }
                    }
                }
            }
            Section {
                Picker(tr("Type"), selection: Binding(get: { isCardio }, set: { cardioChoice = $0 })) {
                    Text(tr("Musculation")).tag(false)
                    Text(tr("Cardio")).tag(true)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("session-exercise-type")
            }
            if isCardio {
                Section(tr("Cardio")) {
                    CardioFields(entry: $cardioPlan, kind: CardioKind.detect(name: name, exerciseID: recognized?.id))
                }
            } else {
                Section(tr("Séries")) {
                    Stepper(tr("Séries : \(sets)"), value: $sets, in: 1...12)
                    Stepper(tr("Répétitions : \(reps)"), value: $reps, in: 1...100)
                    NumberRow(title: tr("Charge"), value: $weight.weight(in: model.settings.unitSystem), unit: model.settings.unitSystem.weightUnit)
                    Stepper(tr("Repos : \(rest) s"), value: $rest, in: 15...600, step: 15)
                }
            }
        }
    }

    /// One of « Mes exercices » stays the person's own (not linked to the library, even with a close name).
    private var recognized: ExerciseInfo? {
        guard name.trimmed.count >= 2, !model.fitness.customExercises.contains(where: { $0.name == name.trimmed }) else { return nil }
        return ExerciseLibrary.match(name: name)
    }

    private var suggestions: [ExerciseInfo] {
        let typed = name.trimmed
        guard typed.count >= 2, !model.fitness.customExercises.contains(where: { $0.name == typed }) else { return [] }
        let found = Array(ExerciseLibrary.search(typed).prefix(3))
        return found.contains { $0.name == typed } ? [] : found
    }

    private func choose(_ custom: CustomExercise) {
        name = custom.name
        if custom.type == .cardio { cardioChoice = true }
        if custom.type != .strength {
            sets = 1
            reps = 1
        }
    }

    private func save() {
        if isCardio {
            // One round of duration and distance, no reps or load.
            onAdd(ExerciseTemplate(name: name.trimmed, sets: 1, reps: 0, weight: 0, restSeconds: rest, exerciseID: recognized?.id,
                                   cardioFlag: true, cardioPlan: cardioPlan))
        } else {
            onAdd(ExerciseTemplate(name: name.trimmed, sets: sets, reps: reps, weight: weight, restSeconds: rest, exerciseID: recognized?.id,
                                   cardioFlag: cardioChoice == false ? false : nil))
        }
        Haptics.success()
    }
}

/// Changes a set already done (what was really lifted), or removes it.
struct SetEditor: View {
    let set: SetLog
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var reps = 0
    @State private var weight: Double = 0
    @State private var cardio = CardioEntry()

    var body: some View {
        SheetForm(title: set.exercise, canSave: set.cardio != nil ? cardio.minutes > 0 || cardio.km > 0 : reps > 0, onSave: save) {
            Section {
                if set.cardio != nil {
                    CardioFields(entry: $cardio, kind: CardioKind.detect(name: set.exercise, exerciseID: set.exerciseID))
                } else {
                    Stepper(tr("Répétitions : \(reps)"), value: $reps, in: 1...100)
                    NumberRow(title: tr("Charge"), value: $weight.weight(in: model.settings.unitSystem), unit: model.settings.unitSystem.weightUnit)
                }
            }
            Section {
                Button(role: .destructive) {
                    let id = set.id
                    model.update(\.fitness) { state in
                        state.active?.sets.removeAll { $0.id == id }
                        for index in state.history.indices { state.history[index].sets.removeAll { $0.id == id } }
                    }
                    dismiss()
                } label: {
                    Label(tr("Supprimer cette série"), systemImage: "trash")
                }
            }
        }
        .onAppear {
            reps = set.reps
            weight = set.weight
            cardio = set.cardio ?? CardioEntry()
        }
    }

    private func save() {
        let id = set.id
        let newReps = reps
        let newWeight = weight
        let newCardio = cardio
        let isCardio = set.cardio != nil
        model.update(\.fitness) { state in
            if let index = state.active?.sets.firstIndex(where: { $0.id == id }) {
                if isCardio { state.active?.sets[index].cardio = newCardio } else {
                state.active?.sets[index].reps = newReps
                state.active?.sets[index].weight = newWeight
                }
            }
            for sessionIndex in state.history.indices {
                if let index = state.history[sessionIndex].sets.firstIndex(where: { $0.id == id }) {
                    if isCardio { state.history[sessionIndex].sets[index].cardio = newCardio } else {
                    state.history[sessionIndex].sets[index].reps = newReps
                    state.history[sessionIndex].sets[index].weight = newWeight
                    }
                }
            }
        }
    }
}

/// The alert at the end of a rest is offered by the app on its own, when a set is logged (not on a tap on a
/// reminder switch): once only, whatever the answer, so « Plus tard » is not asked again at every set.
enum RestAlertOffer {
    static let key = "restAlertOffered"

    /// Offered only while notifications were never asked and this offer was never made.
    static func shouldOffer(state: PermissionState, alreadyOffered: Bool) -> Bool {
        state == .notDetermined && !alreadyOffered
    }

    static func wasMade(defaults: UserDefaults = .standard) -> Bool {
        defaults.bool(forKey: key)
    }

    static func markMade(defaults: UserDefaults = .standard) {
        defaults.set(true, forKey: key)
    }
}

/// The fields of a cardio set or plan inside a form: duration, distance (km or mi by the app's units), and by machine
/// the incline, floors, level, then the calories; the pace is worked out from duration and distance.
struct CardioFields: View {
    @Binding var entry: CardioEntry
    let kind: CardioKind?
    @Environment(AppModel.self) private var model

    var body: some View {
        let system = model.settings.unitSystem
        Group {
            Stepper(tr("Durée : \(Int(safely: entry.minutes)) min"), value: $entry.minutes, in: 0...600, step: 1)
            NumberRow(title: tr("Distance"),
                      value: Binding(get: { (CardioEntry.distanceValue(km: entry.km, in: system) * 100).rounded() / 100 },
                                     set: { entry.km = max(0, CardioEntry.km(fromTyped: $0, in: system)) }),
                      unit: CardioEntry.distanceUnit(system))
            if kind?.usesIncline == true {
                NumberRow(title: tr("Inclinaison"), value: $entry.incline, unit: "%")
            }
            if kind?.usesFloors == true {
                Stepper(tr("Étages : \(entry.floors)"), value: $entry.floors, in: 0...1000)
            }
            if kind?.usesLevel == true {
                Stepper(tr("Niveau : \(entry.level)"), value: $entry.level, in: 0...50)
            }
            Stepper(tr("Calories : \(entry.calories) kcal"), value: $entry.calories, in: 0...5000, step: 10)
            if let pace = entry.paceText(in: system) {
                Text(tr("Allure : \(pace)")).foregroundStyle(.secondary)
            }
        }
    }
}

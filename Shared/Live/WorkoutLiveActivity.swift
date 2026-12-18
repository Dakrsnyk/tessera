import AppIntents
import Foundation
import SwiftUI
import UserNotifications
#if canImport(ActivityKit)
import ActivityKit
#endif

/// The workout in progress on the Lock Screen and in the Dynamic Island: the current exercise and
/// set, the rest counting down between sets, and buttons to validate or pass a set without
/// unlocking. It starts with the session and ends with it.
struct WorkoutActivityAttributes: Codable, Hashable {
    struct ContentState: Codable, Hashable {
        var exercise: String
        var setNumber: Int
        var sets: Int
        /// « 10 × 60 kg » (or « 10 × 132,3 lb »).
        var load: String
        var doneSets: Int
        var totalSets: Int
        var restStart: Date?
        var restEnd: Date?
        /// Seconds left of a rest on pause.
        var restPaused: Double?
        /// Where the session stands: the set buttons carry it, so a double tap counts once.
        /// Optional, like what follows: a Live Activity started by an older version still reads.
        var position: WorkoutPosition? = nil
        /// The sets passed with « Passer » (not counted in `doneSets`).
        var skippedSets: Int? = nil

        func isResting(at date: Date) -> Bool {
            guard let restEnd else { return false }
            return restEnd > date
        }

        /// The small back button: takes back the last set done or passed, or cancels a session without
        /// any (started by mistake), which then counts for nothing.
        var undoesSet: Bool { doneSets > 0 || (skippedSets ?? 0) > 0 }
        var backSymbol: String { undoesSet ? "arrow.uturn.backward" : "xmark" }
        var backTitle: String { undoesSet ? tr("Annuler la dernière série") : tr("Annuler la séance") }
    }

    var routineName: String
}

#if canImport(ActivityKit)
extension WorkoutActivityAttributes: ActivityAttributes {}
#endif

enum WorkoutLiveActivity {
    /// What the Live Activity shows for this state, or nil when no session is in progress.
    static func content(for state: FitnessState, now: Date = Date(), unitSystem: UnitSystem = .metric) -> (WorkoutActivityAttributes, WorkoutActivityAttributes.ContentState)? {
        // A session left idle (see `WorkoutSession.idleLimit`) is not in progress: no Live Activity for it.
        guard let session = state.active, !session.isFinished, !session.isIdle(at: now), let exercise = session.currentExercise else { return nil }
        let load = exercise.isCardio ? exercise.cardioPlan.summary(in: unitSystem)
            : exercise.weight > 0
            ? tr("\(exercise.reps) × \(Units.loadText(kilograms: exercise.weight, in: unitSystem))")
            : tr("\(exercise.reps) répétitions")
        var content = WorkoutActivityAttributes.ContentState(
            exercise: exercise.name,
            setNumber: session.setIndex + 1,
            sets: exercise.plannedSets,
            load: load,
            doneSets: session.sets.count,
            totalSets: session.totalSets
        )
        if let end = session.restEndsAt, end > now {
            content.restStart = min(session.sets.last?.date ?? now, now)
            content.restEnd = end
        }
        content.restPaused = session.restPausedRemaining
        content.position = state.position
        content.skippedSets = session.skipped.count
        return (WorkoutActivityAttributes(routineName: session.routineName), content)
    }

    /// Starts, updates or ends the Live Activity to match the workout. Safe to call often.
    static func sync(_ state: FitnessState, now: Date = Date()) async {
        #if canImport(ActivityKit) && os(iOS)
        let running = Activity<WorkoutActivityAttributes>.activities
        #if DEBUG
        // Captures of the test build (`-screenshotScreen`): no Live Activity, or its Dynamic Island shows on every screenshot.
        if UserDefaults.standard.string(forKey: "screenshotScreen") != nil {
            for activity in running {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            return
        }
        #endif
        guard let (attributes, content) = Self.content(for: state, now: now, unitSystem: SharedStore.shared.settings.unitSystem) else {
            RestNotifier.cancel()
            for activity in running {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
            return
        }
        // The alert at the end of the rest follows the rest: set when it runs, gone when it is passed, paused or over.
        if let restEnd = content.restEnd {
            await RestNotifier.schedule(end: restEnd, now: now)
        } else {
            RestNotifier.cancel()
        }
        // At the end of the rest the activity is drawn again: « Prêt » replaces the countdown.
        let activityContent = ActivityContent(state: content, staleDate: content.restEnd)
        if let current = running.first(where: { $0.attributes.routineName == attributes.routineName }) {
            await current.update(activityContent)
            for other in running where other.id != current.id {
                await other.end(nil, dismissalPolicy: .immediate)
            }
        } else {
            for other in running {
                await other.end(nil, dismissalPolicy: .immediate)
            }
            guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            _ = try? Activity.request(attributes: attributes, content: activityContent, pushType: nil)
        }
        #endif
    }
}

/// The local notification that ends the rest between two sets (screen locked, phone in a pocket). One fixed
/// identifier: scheduling again replaces it, and `WorkoutLiveActivity.sync` (called after every change of the
/// workout, from the app, a widget or the Lock Screen) sets or cancels it. It only uses the permission the
/// person already gave; the Fitness session screen asks for it, with the usual explanation.
enum RestNotifier {
    static let identifier = "tessera.rest.end"
    /// The end-of-rest sound, in both bundles (app and widgets: a widget's « Série faite » schedules the alert too).
    static let soundFile = "ardane-ding.wav"

    /// The rest to ring at the end of, nil when none runs (no session, session idle or over, rest paused or over).
    static func pendingEnd(_ state: FitnessState, now: Date = Date()) -> Date? {
        guard let session = state.active, !session.isFinished, !session.isIdle(at: now), session.restPausedRemaining == nil,
              let end = session.restEndsAt, end > now else { return nil }
        return end
    }

    /// Seconds before the alert, nil when the rest is already over (nothing to schedule).
    static func interval(until end: Date, now: Date = Date()) -> TimeInterval? {
        let seconds = end.timeIntervalSince(now)
        return seconds > 1 ? seconds : nil
    }

    static func schedule(end: Date, now: Date = Date()) async {
        let center = UNUserNotificationCenter.current()
        guard let seconds = interval(until: end, now: now) else {
            cancel()
            return
        }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        let content = UNMutableNotificationContent()
        content.title = tr("Repos terminé")
        content.body = tr("Prêt pour la prochaine série.")
        // The « ding » of Ardane (Shared/Sounds, built by scripts/sound/rest_ding.py); iPhone on silent, iOS vibrates
        // instead. A missing file falls back to the default sound. Not time-sensitive (that needs one more signing
        // capability): a Focus mode may hold it back.
        content.sound = UNNotificationSound(named: UNNotificationSoundName(soundFile))
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: seconds, repeats: false)
        try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
    }

    static func cancel() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [identifier])
    }
}

// MARK: - The view (shared: the Lock Screen, and the preview inside the app)

struct WorkoutActivityView: View {
    let attributes: WorkoutActivityAttributes
    let state: WorkoutActivityAttributes.ContentState
    /// False inside the app: buttons don't run and the timer shows a still value.
    var isLive = true
    var now = Date()
    /// Only for the ad kit (App/Core/AdExport.swift, live … style=): draws the activity in another app style than the saved one.
    var styleOverride: AppStyle? = nil

    /// The app style chosen in Ardane: the Lock Screen follows its colors and its font.
    private var style: AppStyle { styleOverride ?? AppStyle.stored() }
    private var accent: Color { style.accent }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Label(attributes.routineName, systemImage: "figure.strengthtraining.traditional")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(accent)
                        .lineLimit(1)
                    Text(state.exercise)
                        .font(.headline)
                        .lineLimit(1)
                    Text(tr("Série \(state.setNumber)/\(state.sets) · \(state.load)"))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                restView
            }
            ProgressView(value: Double(state.doneSets), total: Double(max(1, state.totalSets)))
                .tint(accent)
            HStack(spacing: 8) {
                backButton
                if state.restPaused != nil {
                    actionButton(tr("Reprendre"), symbol: "play.fill", prominent: false, intent: ResumeRestIntent())
                } else if state.isResting(at: now) {
                    actionButton(tr("Pause"), symbol: "pause.fill", prominent: false, intent: PauseRestIntent())
                }
                // Passes the set shown (not counted), at any time: during the rest or not.
                actionButton(tr("Passer"), symbol: "forward.fill", prominent: false, intent: SkipSetIntent(expecting: state.position))
                actionButton(tr("Série faite"), symbol: "checkmark", prominent: true, intent: CompleteSetIntent(expecting: state.position))
            }
        }
        .padding(16)
        .fontDesign(style.fontDesign)
    }

    /// The Lock Screen background: the style's screen color, or its card color at night.
    static var background: Color {
        let style = AppStyle.stored()
        return Color(light: style.screenLight, dark: style.cardDark)
    }

    @ViewBuilder private var restView: some View {
        if let paused = state.restPaused {
            VStack(alignment: .trailing, spacing: 2) {
                Text(tr("En pause"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(Duration.seconds(paused).formatted(.time(pattern: .minuteSecond)))
                    .font(.system(.title, design: .rounded).weight(.semibold).monospacedDigit())
                    .foregroundStyle(accent)
            }
        } else if let start = state.restStart, let end = state.restEnd, end > now {
            VStack(alignment: .trailing, spacing: 2) {
                Text(tr("Repos", context: "timer"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                if isLive {
                    Text(timerInterval: start...end, countsDown: true)
                        .font(.system(.title, design: .rounded).weight(.semibold).monospacedDigit())
                        .multilineTextAlignment(.trailing)
                        .frame(maxWidth: 110, alignment: .trailing)
                } else {
                    Text(Duration.seconds(max(0, end.timeIntervalSince(now))).formatted(.time(pattern: .minuteSecond)))
                        .font(.system(.title, design: .rounded).weight(.semibold).monospacedDigit())
                }
            }
        } else {
            VStack(alignment: .trailing, spacing: 2) {
                Text(tr("Repos", context: "timer"))
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(tr("Prêt"))
                    .font(.system(.title2, design: .rounded).weight(.semibold))
                    .foregroundStyle(accent)
            }
        }
    }

    /// Icon only, so « Série faite » stays the main button on a narrow Lock Screen.
    @ViewBuilder private var backButton: some View {
        let label = Image(systemName: state.backSymbol)
            .font(.subheadline.weight(.bold))
            .foregroundStyle(accent)
            .frame(width: 38, height: 38)
            .background(accent.opacity(0.18), in: Circle())
            .accessibilityLabel(Text(state.backTitle))
        if !isLive {
            label
        } else if state.undoesSet {
            Button(intent: UndoSetIntent(expecting: state.position)) { label }
                .buttonStyle(.plain)
        } else {
            Button(intent: CancelWorkoutIntent()) { label }
                .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func actionButton<I: AppIntent>(_ title: String, symbol: String, prominent: Bool, intent: I) -> some View {
        // One line: « Série faite » no longer breaks in two on a narrow Lock Screen.
        let label = Label(title, systemImage: symbol)
            .font(.subheadline.weight(.bold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundStyle(prominent ? style.onAccent : accent)
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, minHeight: 38)
            .background(prominent ? accent : accent.opacity(0.18), in: Capsule())
        if isLive {
            Button(intent: intent) { label }
                .buttonStyle(.plain)
        } else {
            label
        }
    }
}

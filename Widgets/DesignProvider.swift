import SwiftUI
import WidgetKit

struct DesignEntry: TimelineEntry {
    let date: Date
    let design: WidgetDesign
    let isSaved: Bool
    let payload: WidgetPayload
    let isPremium: Bool
}

/// One provider type serves every widget kind; the kind decides the default design and refresh rhythm.
/// Group widgets (V2) show the first widget of their group that fits the size, until a design is chosen.
struct DesignProvider: AppIntentTimelineProvider {
    let kind: WidgetKind
    var group: WidgetGroup? = nil

    private func defaultKind(for family: WidgetFamily) -> WidgetKind {
        group?.defaultKind(for: family) ?? kind
    }

    func placeholder(in context: Context) -> DesignEntry {
        let shown = defaultKind(for: context.family)
        let design = WidgetDesign.starter(for: shown)
        return DesignEntry(date: Date(), design: design, isSaved: false, payload: SamplePayload.make(for: shown), isPremium: true)
    }

    func snapshot(for configuration: DesignWidgetIntent, in context: Context) async -> DesignEntry {
        let now = Date()
        WidgetLog.logger.log("snapshot start \(kind.rawValue, privacy: .public) preview=\(context.isPreview)")
        defer { WidgetLog.logger.log("snapshot done \(kind.rawValue, privacy: .public) in \(Date().timeIntervalSince(now), format: .fixed(precision: 3))s") }
        let (design, isSaved) = resolveDesign(configuration, family: context.family)
        if context.isPreview && !isSaved {
            // The widget gallery shows each kind at its best, with example content.
            return DesignEntry(date: now, design: design, isSaved: false, payload: SamplePayload.make(for: design, now: now), isPremium: true)
        }
        // In the gallery's preview, no network wait: the data on hand is enough.
        let payload = await PayloadLoader.load(for: design, allowNetwork: !context.isPreview, now: now)
        return DesignEntry(date: now, design: design, isSaved: isSaved, payload: payload, isPremium: SharedStore.shared.premium.isPremium(at: now))
    }

    func timeline(for configuration: DesignWidgetIntent, in context: Context) async -> Timeline<DesignEntry> {
        let now = Date()
        WidgetLog.logger.log("timeline start \(kind.rawValue, privacy: .public) family=\(String(describing: context.family), privacy: .public)")
        defer { WidgetLog.logger.log("timeline done \(kind.rawValue, privacy: .public) in \(Date().timeIntervalSince(now), format: .fixed(precision: 3))s") }
        let (design, isSaved) = resolveDesign(configuration, family: context.family)
        let payload = await PayloadLoader.load(for: design, allowNetwork: true, now: now)
        let isPremium = SharedStore.shared.premium.isPremium(at: now)
        let plan = TimelinePlanner.plan(for: design, payload: payload, now: now)
        let entries = plan.dates.map {
            DesignEntry(date: $0, design: design, isSaved: isSaved, payload: payload, isPremium: isPremium)
        }
        return Timeline(entries: entries, policy: plan.policy)
    }

    private func resolveDesign(_ configuration: DesignWidgetIntent, family: WidgetFamily) -> (WidgetDesign, Bool) {
        if let id = configuration.design?.id {
            if let uuid = UUID(uuidString: id), let saved = SharedStore.shared.design(id: uuid) {
                return (saved, true)
            }
            if let starter = DesignEntity.starterKind(id) {
                return (WidgetDesign.starter(for: starter), false)
            }
        }
        return (WidgetDesign.starter(for: defaultKind(for: family)), false)
    }
}

/// Decides when each widget needs a new frame. Widgets that only change at midnight get
/// one entry; clocks get one per minute; network-backed widgets refresh on their cache interval.
enum TimelinePlanner {
    struct Plan {
        let dates: [Date]
        let policy: TimelineReloadPolicy
    }

    static func plan(for design: WidgetDesign, payload: WidgetPayload, now: Date) -> Plan {
        let midnight = DateMath.nextMidnight(after: now)
        if design.isCombo {
            // Every moment one of the widgets inside changes, and a refresh within half an hour,
            // or as often as a price widget when one of them follows prices.
            let dates = Array(Set(design.partDesigns.flatMap { plan(for: $0, payload: payload, now: now).dates })).sorted().prefix(60)
            let followsPrices = design.partDesigns.contains { LivePrices.follows($0.kind) }
            let refresh = followsPrices ? LivePrices.reloadInterval : 30 * 60
            return Plan(dates: dates.isEmpty ? [now] : Array(dates), policy: .after(min(now.addingTimeInterval(refresh), midnight.addingTimeInterval(60))))
        }
        switch design.kind {
        case .photos:
            // More than four photos take turns: a new set each hour.
            // « Un par jour »: a new photo at each midnight.
            if design.dailyPosition(on: now) != nil {
                return Plan(dates: [now, midnight], policy: .after(midnight.addingTimeInterval(60)))
            }
            guard let next = PhotoLayout.nextChange(design.options.photos, after: now) else { return Plan(dates: [now], policy: .never) }
            let dates = [now] + (0..<6).compactMap { DateMath.calendar.date(byAdding: .hour, value: $0, to: next) }
            return Plan(dates: dates, policy: .atEnd)
        case .quote:
            // « Un par jour » with imported texts: a new text at each midnight.
            if design.dailyPosition(on: now) != nil {
                return Plan(dates: [now, midnight], policy: .after(midnight.addingTimeInterval(60)))
            }
            return Plan(dates: [now], policy: .never)
        case .clock, .worldClock:
            let start = DateMath.calendar.dateInterval(of: .minute, for: now)?.start ?? now
            let dates = (0..<60).compactMap { DateMath.calendar.date(byAdding: .minute, value: $0, to: start) }
            return Plan(dates: dates, policy: .atEnd)
        case .progress:
            let step: Int = design.options.progressUnit == .day ? 5 : 60
            let dates = (0..<24).compactMap { DateMath.calendar.date(byAdding: .minute, value: $0 * step, to: now) }
            return Plan(dates: dates, policy: .atEnd)
        case .moneyFlow:
            let dates = (0..<16).compactMap { DateMath.calendar.date(byAdding: .minute, value: $0 * 15, to: now) }
            return Plan(dates: dates, policy: .atEnd)
        case .focus:
            if let end = payload.content.focus.endDate, end > now {
                return Plan(dates: [now, end], policy: .after(end.addingTimeInterval(60 * 60)))
            }
            return Plan(dates: [now], policy: .after(midnight))
        case .upNext:
            var dates = [now]
            if case let .ready(events) = payload.events {
                for event in events.prefix(6) {
                    if event.start > now { dates.append(event.start) }
                    if event.end > now { dates.append(event.end) }
                }
            }
            let unique = Array(Set(dates)).sorted().filter { $0 < midnight.addingTimeInterval(86_400) }
            return Plan(dates: unique, policy: .after(min(midnight, now.addingTimeInterval(60 * 60))))
        case .crypto:
            // When iOS puts off the reload, a second frame drawn once the price is old says when it was read.
            let old = now.addingTimeInterval(2 * LivePrices.reloadInterval + 60)
            return Plan(dates: [now, old], policy: .after(now.addingTimeInterval(LivePrices.reloadInterval)))
        case .tasks, .habits:
            return Plan(dates: [now, midnight], policy: .after(midnight.addingTimeInterval(60)))
        case .calendar:
            return calendarPlan(payload: payload, now: now, midnight: midnight)
        case .countdown, .yearDots, .note:
            return Plan(dates: [now, midnight], policy: .after(midnight.addingTimeInterval(60)))
        default:
            return planMiniApp(design: design, payload: payload, now: now, midnight: midnight)
        }
    }

    /// With the Apple calendar linked, it is read again every two hours: an event added there appears without opening Ardane.
    private static func calendarReload(_ payload: WidgetPayload, now: Date, midnight: Date) -> Date {
        let night = midnight.addingTimeInterval(60)
        return payload.calendar == nil ? night : min(night, now.addingTimeInterval(2 * 60 * 60))
    }

    /// « Calendrier » and « Ma semaine »: a frame when an event of today ends (it leaves the list), and at midnight.
    private static func calendarPlan(payload: WidgetPayload, now: Date, midnight: Date) -> Plan {
        let ends = (payload.calendar ?? []).map(\.end).filter { $0 > now && $0 < midnight }
        let dates = [now] + Array(Set(ends)).sorted().prefix(12) + [midnight]
        return Plan(dates: dates, policy: .after(calendarReload(payload, now: now, midnight: midnight)))
    }

    /// Mini-app widgets: redraw at the moments their content changes, and at least every half hour.
    private static func planMiniApp(design: WidgetDesign, payload: WidgetPayload, now: Date, midnight: Date) -> Plan {
        let halfHour = now.addingTimeInterval(30 * 60)
        func every(_ minutes: Int, count: Int) -> [Date] {
            (0..<count).compactMap { DateMath.calendar.date(byAdding: .minute, value: $0 * minutes, to: now) }
        }
        switch design.kind {
        case .localTime:
            let start = DateMath.calendar.dateInterval(of: .minute, for: now)?.start ?? now
            let dates = (0..<60).compactMap { DateMath.calendar.date(byAdding: .minute, value: $0, to: start) }
            return Plan(dates: dates, policy: .atEnd)
        case .restTimer, .nextSet, .todaysWorkout, .fitnessDashboard:
            // A frame at midnight too: if iOS puts the reload off, the new day's session shows, not yesterday's.
            var dates = [now]
            if let rest = payload.domains.fitness.active?.restEndsAt, rest > now { dates.append(rest) }
            if !dates.contains(midnight) { dates.append(midnight) }
            return Plan(dates: dates.sorted(), policy: .after(min(halfHour, midnight)))
        case .timetable:
            // One frame at each start and end of an event (and at midnight), as the day's answer changes then.
            // iOS may run a frame a little late: the system doesn't promise the exact second.
            let dates = Array(ScheduleGlance.transitions(payload.schedule(at: now), from: now).prefix(48))
            return Plan(dates: dates, policy: .after(calendarReload(payload, now: now, midnight: midnight)))
        case .weekView:
            return calendarPlan(payload: payload, now: now, midnight: midnight)
        case .deadline, .nextClass, .studentDashboard, .flight, .nextActivity, .now, .myDay, .morning:
            return Plan(dates: every(15, count: 4), policy: .after(now.addingTimeInterval(60 * 60)))
        case .portfolio, .investments, .allocation, .topMover, .watchlist, .marketOverview, .companyStock:
            // Prices: as often as iOS allows (see `LivePrices.reloadInterval`).
            return Plan(dates: [now], policy: .after(now.addingTimeInterval(LivePrices.reloadInterval)))
        case .companySnapshot, .companyRevenue, .companyCompare:
            return Plan(dates: [now], policy: .after(now.addingTimeInterval(3 * 3600)))
        case .currency:
            return Plan(dates: [now], policy: .after(now.addingTimeInterval(FXService.refreshInterval)))
        case .ageProgress, .birthday, .holiday, .moonPhase, .semesterProgress, .tripCountdown, .tripProgress, .carDeadlines:
            return Plan(dates: [now, midnight], policy: .after(midnight.addingTimeInterval(60)))
        default:
            // Always a frame at midnight (2026-11-16 audit): the figures of « today » (calories, spending) start again
            // from the new day even when iOS puts the half-hour reload off, as it often does at night.
            return Plan(dates: [now, midnight], policy: .after(min(halfHour, midnight.addingTimeInterval(60))))
        }
    }
}

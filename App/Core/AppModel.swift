import Foundation
import Observation
import SwiftUI
import WidgetKit

/// Single source of truth for the app's data. Everything is written through to the shared store,
/// then widgets are asked to refresh.
@MainActor
@Observable
final class AppModel {
    /// Widgets the free plan keeps. Photo and quote widgets don't count: they are unlimited.
    static let freeDesignLimit = 3
    static let freeHabitLimit = 3

    private(set) var designs: [WidgetDesign] = []
    private(set) var content = ContentState()
    private(set) var settings = AppSettings()
    private(set) var premium = PremiumState()

    // Mini-apps (V2). Written through to the shared store by `update(_:_:)`.
    var nutrition = NutritionState()
    var fitness = FitnessState()
    var budget = BudgetState()
    var business = BusinessState()
    var portfolio = PortfolioState()
    var following = MarketsState()
    var student = StudentState()
    var travel = TravelState()
    var car = CarState()
    var productivity = ProductivityState()
    var life = LifeState()
    /// « Mes informations »: written through `update(\.profile)` or the setters below.
    var profile = UserProfile()
    /// Looks saved by the person (« Mes styles »), newest first.
    private(set) var savedStyles: [SavedStyle] = []

    // Live data used by previews, refreshed on demand.
    private(set) var crypto: [String: CryptoResult] = [:]
    private(set) var events: EventsResult = .needsAccess
    /// The Apple calendar for the calendar widgets (nil while it isn't linked).
    private(set) var calendarDays: [EventSnapshot]?
    private(set) var prices = PriceBook()
    private(set) var quotes: [CoinQuote] = []
    private(set) var global: MarketGlobal?
    private(set) var companies: [Int: CompanyFinancials] = [:]
    private(set) var stocks: [String: StockQuote] = [:]
    private(set) var fx: FXRates?
    private(set) var insights = InsightCache()

    @ObservationIgnored private let store: SharedStore
    @ObservationIgnored private var reloadTask: Task<Void, Never>?
    @ObservationIgnored private var remindersTask: Task<Void, Never>?
    @ObservationIgnored private var workoutObserver: NSObjectProtocol?
    @ObservationIgnored private var studyObserver: NSObjectProtocol?
    @ObservationIgnored private var budgetObserver: NSObjectProtocol?

    init(store: SharedStore = .shared) {
        self.store = store
        reloadFromDisk()
        removeRetiredFeatures()
        // A set validated or a rest skipped from the Lock Screen while the app is open: the session
        // in memory follows, so the next change here doesn't write an older state over it.
        workoutObserver = NotificationCenter.default.addObserver(forName: .workoutSavedOutside, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.fitness = self.store.state(FitnessState.self)
            }
        }
        // The study timer stopped or cancelled from the Lock Screen while the app is open.
        studyObserver = NotificationCenter.default.addObserver(forName: .studySavedOutside, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.student = self.store.state(StudentState.self)
            }
        }
        // An Apple Pay expense received from Shortcuts while the app is open.
        budgetObserver = NotificationCenter.default.addObserver(forName: .budgetSavedOutside, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self else { return }
                self.budget = self.store.state(BudgetState.self)
            }
        }
    }

    /// Widgets can change tasks, habits and water while the app is in the background.
    func reloadFromDisk() {
        designs = store.designs
        content = store.content
        settings = store.settings
        premium = store.premium
        AppStyle.current = AppStyle.style(settings.appStyle, isPremium: isPremium)
        Fmt.uses24HourClock = settings.uses24HourClock
        refreshEvents()
        nutrition = store.state(NutritionState.self)
        fitness = store.state(FitnessState.self)
        budget = store.state(BudgetState.self)
        business = store.state(BusinessState.self)
        portfolio = store.state(PortfolioState.self)
        following = store.state(MarketsState.self)
        student = store.state(StudentState.self)
        travel = store.state(TravelState.self)
        car = store.state(CarState.self)
        productivity = store.state(ProductivityState.self)
        life = store.state(LifeState.self)
        profile = store.state(UserProfile.self)
        savedStyles = store.state(StyleLibrary.self).styles
        migrateProfile()
        migrateStudyGoal()
        // The habits of the first Bien-être suggestions, all in one green, take their own color (2026-11-22).
        // Once only: a color the person sets again later is theirs.
        if !UserDefaults.standard.bool(forKey: HabitSuggestions.recoloredKey) {
            var recolored = content.habits
            if HabitSuggestions.recolor(&recolored) {
                content.habits = recolored
                store.content = content
            }
            // Not while the content file can't be read yet (launch before the first unlock): `content` is then
            // empty and the habits would never be recolored.
            if !store.isUnreadable(.content) {
                UserDefaults.standard.set(true, forKey: HabitSuggestions.recoloredKey)
            }
        }
        migrateDailyLayout()
        insights = InsightCache.load()
        let cache = MarketService.cache
        quotes = portfolio.watchlist.compactMap { cache.quotes[$0] }
        global = cache.global
        stocks = cache.stocks
        fx = FXService.cached(base: settings.currencyCode)
        for ref in following.followed {
            if let cached = CompanyService.cached(ref.cik) { companies[ref.cik] = cached }
        }
        syncFinances()
    }

    /// Keeps Finances in step with « Revenus et dépenses fixes » (counted on their dates) and makes
    /// sure the category of every fixed expense exists, found from its name when none was chosen.
    func syncFinances() {
        var budget = self.budget
        for item in content.money.items where !item.isIncome && item.categoryID == nil {
            _ = budget.categoryID(forFixed: item.name)
        }
        for bill in budget.bills where bill.categoryID == nil {
            _ = budget.categoryID(forFixed: bill.name, isSubscription: bill.isSubscription)
        }
        budget.fixedFlows = content.money.items
        budget.fixedFlowsStart = content.money.startDate
        guard budget != self.budget else { return }
        self.budget = budget
        store.save(budget)
        scheduleWidgetReload()
    }

    // MARK: Mini-apps

    /// Changes one mini-app's data, saves it for the widgets and refreshes them.
    func update<T: StoredState>(_ keyPath: ReferenceWritableKeyPath<AppModel, T>, _ change: (inout T) -> Void) {
        var value = self[keyPath: keyPath]
        // Nutrition: a widget (quick add) may have written since the app last read it; the change starts from
        // the saved file, so it never writes an older state over it. A file that can't be read leaves memory as is.
        if T.self == NutritionState.self, let saved = store.read(T.self, from: T.file) { value = saved }
        let before = value
        change(&value)
        self[keyPath: keyPath] = value
        store.save(value)
        // A new bill or fixed expense: its category is found and created if needed.
        if T.self == BudgetState.self { syncFinances() }
        // Targets calculated from the body follow it (a new weight, a new aim, more workouts…).
        if T.self == UserProfile.self || T.self == FitnessState.self || T.self == LifeState.self {
            followCalculatedNutritionGoals()
        }
        // The workout on the Lock Screen follows the session (started, set done, rest, finished).
        if let fitness = value as? FitnessState {
            Task { await WorkoutLiveActivity.sync(fitness) }
            // The « ding » (or a vibration on silent) at the end of the rest, while the app is open.
            RestChime.shared.follow(fitness)
        }
        // The study timer on the Lock Screen follows the studies (started, stopped, cancelled).
        if let student = value as? StudentState {
            Task { await StudyLiveActivity.sync(student) }
        }
        // The smart reminders follow what is done (a workout begun, a meal noted, a new bill).
        if T.self == FitnessState.self || T.self == NutritionState.self || T.self == BudgetState.self
            || T.self == StudentState.self || T.self == UserProfile.self {
            syncReminders()
        }
        noteGoodMoment(from: before, to: value)
        // A word when it is deserved (a workout, a record, a meal, a study goal): two a day at most.
        Encouragements.consider(from: before, to: value, settings: settings)
        scheduleWidgetReload()
    }

    // MARK: Good moments

    /// Moments worth a rating request: RootView asks once the screen is calm (`ReviewPrompt`).
    private(set) var goodMoments = 0

    /// Something the person can be pleased with: a workout finished, a goal reached, a widget made.
    func celebrate() {
        goodMoments += 1
    }

    /// A workout recorded, the calorie goal of the day reached, a savings goal reached.
    private func noteGoodMoment<T>(from before: T, to after: T) {
        if let old = before as? FitnessState, let new = after as? FitnessState,
           let last = new.history.last, !old.history.contains(where: { $0.id == last.id }) {
            celebrate()
        }
        if let old = before as? NutritionState, let new = after as? NutritionState {
            let goal = new.goals.kcal
            let was = NutritionMath.totals(old, on: Date()).kcal
            let now = NutritionMath.totals(new, on: Date()).kcal
            func onTarget(_ kcal: Double) -> Bool { goal > 0 && abs(kcal - goal) <= goal * 0.1 }
            if now > was, onTarget(now), !onTarget(was) { celebrate() }
        }
        if let old = before as? BudgetState, let new = after as? BudgetState {
            func reached(_ state: BudgetState) -> Int { state.goals.filter { $0.target > 0 && $0.saved >= $0.target }.count }
            if reached(new) > reached(old) { celebrate() }
        }
    }

    /// Everything a widget of any kind may show, from the data in memory (used by previews).
    #if DEBUG
    /// Screenshot mode: demo market, company and travel data, so review captures don't depend on the network.
    func seedDemoCaches(_ data: DomainData) {
        prices = data.prices
        quotes = data.quotes
        global = data.global
        companies = Dictionary(data.companies.map { ($0.ref.cik, $0) }, uniquingKeysWith: { first, _ in first })
        stocks = data.stocks
        fx = data.fx
    }
    #endif

    var domains: DomainData {
        var data = DomainData()
        data.nutrition = nutrition
        data.fitness = fitness
        data.budget = budget
        data.business = business
        data.portfolio = portfolio
        data.prices = prices
        data.quotes = quotes
        data.global = global
        data.following = following
        data.companies = following.followed.compactMap { companies[$0.cik] }
        data.stocks = stocks
        data.student = student
        data.travel = travel
        data.fx = fx
        data.car = car
        data.productivity = productivity
        data.life = life
        data.insights = insights
        data.apply(profile)
        return data
    }

    /// Bumped when the Premium status can change without `premium` changing (test builds).
    var premiumRevision = 0

    var isPremium: Bool {
        _ = premiumRevision
        return premium.isPremium()
    }

    // MARK: Designs

    /// Photo and quote widgets (« Photos et citations ») are unlimited in the free plan; every other widget
    /// counts. A combined widget counts when one of its parts does (photos and quotes merged together don't).
    static func countsTowardFreeLimit(_ design: WidgetDesign) -> Bool {
        design.isCombo ? design.options.parts.contains(where: { !$0.kind.isMadeInItsMiniApp }) : !design.kind.isMadeInItsMiniApp
    }

    /// The one rule for every new widget in the free plan (Studio, Store, duplicate, merge): the widgets that
    /// count stay within the limit, or at least don't grow. Whoever already has more keeps them all, working,
    /// and can still merge them, delete them or add photos and quotes.
    static func fitsFreePlan(saved: [WidgetDesign], adding added: [WidgetDesign], removing removed: [WidgetDesign] = []) -> Bool {
        let removedIDs = Set(removed.map(\.id))
        let now = saved.filter { countsTowardFreeLimit($0) }.count
        let after = now - saved.filter { removedIDs.contains($0.id) && countsTowardFreeLimit($0) }.count
            + added.filter { countsTowardFreeLimit($0) }.count
        return after <= freeDesignLimit || after <= now
    }

    /// The saved widgets that count toward the free limit.
    var limitedDesignCount: Int { designs.filter { Self.countsTowardFreeLimit($0) }.count }

    /// Room for one more widget that counts (photo and quote widgets always have room).
    var canCreateDesign: Bool { isPremium || limitedDesignCount < Self.freeDesignLimit }

    /// Whether these new widgets can be saved, the ones replaced by them (a merge) taken off first.
    func canSave(adding added: [WidgetDesign], removing removed: [WidgetDesign] = []) -> Bool {
        isPremium || Self.fitsFreePlan(saved: designs, adding: added, removing: removed)
    }

    /// The new widgets that can be saved together, in order: in the free plan, each one that counts while
    /// there is room, and photos and quotes always. All of them with Premium.
    func fitting(_ added: [WidgetDesign]) -> [WidgetDesign] {
        var kept: [WidgetDesign] = []
        for design in added where canSave(adding: kept + [design]) {
            kept.append(design)
        }
        return kept
    }

    var recentDesigns: [WidgetDesign] {
        designs.sorted { ($0.lastUsedAt ?? $0.updatedAt) > ($1.lastUsedAt ?? $1.updatedAt) }
    }

    func design(id: UUID) -> WidgetDesign? { designs.first { $0.id == id } }

    func isSaved(_ design: WidgetDesign) -> Bool { designs.contains { $0.id == design.id } }

    func save(_ design: WidgetDesign) {
        var updated = design
        updated.updatedAt = Date()
        updated.lastUsedAt = Date()
        if updated.name.trimmed.isEmpty { updated.name = updated.kind.title }
        if let index = designs.firstIndex(where: { $0.id == updated.id }) {
            let previous = designs[index]
            designs[index] = updated
            if case .photo = previous.background, previous.background != updated.background {
                deleteImages(of: [previous], keeping: designs)
            }
        } else {
            designs.insert(updated, at: 0)
        }
        store.designs = designs
        NotificationScheduler.syncCountdownReminder(for: updated)
        scheduleWidgetReload()
    }

    /// The files of the photo store a widget holds: its photo background, its photos and the ones of its parts.
    static func imageFiles(of design: WidgetDesign) -> Set<String> {
        var files = Set(design.options.photos.map(\.file))
        if case let .photo(name) = design.background { files.insert(name) }
        for part in design.options.parts { files.formUnion(part.options.photos.map(\.file)) }
        return files
    }

    /// Deletes the photo files of removed widgets, except any file a widget that stays still refers to
    /// (widgets made together can share a photo).
    private func deleteImages(of removed: [WidgetDesign], keeping remaining: [WidgetDesign]) {
        let kept = remaining.reduce(into: Set<String>()) { $0.formUnion(Self.imageFiles(of: $1)) }
        for design in removed {
            for file in Self.imageFiles(of: design) where !kept.contains(file) { ImageStore.delete(named: file) }
        }
    }

    func delete(_ design: WidgetDesign) {
        designs.removeAll { $0.id == design.id }
        deleteImages(of: [design], keeping: designs)
        store.designs = designs
        NotificationScheduler.cancelCountdownReminder(for: design.id)
        scheduleWidgetReload()
    }

    /// Deletes several widgets at once, with a single save and a single widget refresh.
    func delete(_ designsToDelete: [WidgetDesign]) {
        let ids = Set(designsToDelete.map(\.id))
        guard !ids.isEmpty else { return }
        let removed = designs.filter { ids.contains($0.id) }
        designs.removeAll { ids.contains($0.id) }
        deleteImages(of: removed, keeping: designs)
        for design in removed { NotificationScheduler.cancelCountdownReminder(for: design.id) }
        store.designs = designs
        scheduleWidgetReload()
    }

    /// A copy with the same content and look. A variant is the same copy, meant to be restyled.
    func duplicate(_ design: WidgetDesign, asVariant: Bool = false) -> WidgetDesign? {
        guard canSave(adding: [design]) else { return nil }
        var copy = design
        copy.id = UUID()
        copy.name = asVariant ? tr("\(design.name) (variante)") : tr("\(design.name) (copie)")
        copy.createdAt = Date()
        copy.isFavorite = false
        if case let .photo(name) = design.background, let image = ImageStore.image(named: name), let newName = ImageStore.save(image) {
            copy.background = .photo(newName)
        }
        // A photo widget's copy gets its own copies of the photos (deleting one never empties the other).
        copy.options.photos = design.options.photos.map { slot in
            var copied = slot
            copied.id = UUID()
            if let image = ImageStore.image(named: slot.file), let newName = ImageStore.save(image, maxDimension: 1_200) { copied.file = newName }
            return copied
        }
        save(copy)
        return copy
    }

    /// Adds one design per widget of a pack, within the free limit. Returns how many were added.
    @discardableResult
    func install(_ pack: WidgetPack) -> Int {
        install(designs: pack.designs())
    }

    /// Saves each design as a new widget, within the free limit (photos and quotes always fit): every one
    /// that fits, in order (`fitting`). Returns how many were added.
    @discardableResult
    func install(designs: [WidgetDesign]) -> Int {
        let kept = fitting(designs)
        for design in kept { save(design) }
        return kept.count
    }

    /// A widget about to be placed: the most recently used of its size, so the Home Screen gallery previews it.
    func markUsed(_ design: WidgetDesign) {
        guard let index = designs.firstIndex(where: { $0.id == design.id }) else { return }
        designs[index].lastUsedAt = Date()
        store.designs = designs
        scheduleWidgetReload()
    }

    func toggleFavorite(_ design: WidgetDesign) {
        guard let index = designs.firstIndex(where: { $0.id == design.id }) else { return }
        designs[index].isFavorite.toggle()
        store.designs = designs
    }

    // MARK: Personal styles (« Mes styles »)

    /// Saves a widget's look under a name, to give other widgets the same identity.
    @discardableResult
    func saveStyle(named name: String, from design: WidgetDesign) -> SavedStyle {
        let trimmed = name.trimmed
        let style = SavedStyle(name: trimmed.isEmpty ? tr("Mon thème") : trimmed, design: design)
        savedStyles.insert(style, at: 0)
        store.save(StyleLibrary(styles: savedStyles))
        return style
    }

    func renameStyle(_ id: UUID, to name: String) {
        guard let index = savedStyles.firstIndex(where: { $0.id == id }), !name.trimmed.isEmpty else { return }
        savedStyles[index].name = name.trimmed
        store.save(StyleLibrary(styles: savedStyles))
    }

    func deleteStyle(_ id: UUID) {
        savedStyles.removeAll { $0.id == id }
        store.save(StyleLibrary(styles: savedStyles))
    }

    /// Whether this saved look uses Premium and the plan is free: it can't be given to widgets (the view then
    /// shows the paywall). A look that stays free applies as before.
    func needsPremium(_ style: SavedStyle) -> Bool {
        !isPremium && style.applied(to: WidgetDesign(kind: .note)).usesPremiumFeatures
    }

    /// What the sheet « Appliquer » gets: the look given, or Premium asked for (nothing changed).
    enum StyleApplication {
        case applied(Int)
        /// The widgets as they would look, to show on the paywall.
        case needsPremium([WidgetDesign])
    }

    /// Gives the look to the widgets chosen, all or none: without Premium, a look that would add a Premium
    /// feature to one of them changes nothing and asks for Premium instead (never zero widgets in silence).
    func applyOrAskPremium(_ style: SavedStyle, to ids: Set<UUID>) -> StyleApplication {
        let chosen = designs.filter { ids.contains($0.id) }
        let blocked = chosen.filter { addsPremium(style.applied(to: $0), to: $0) }
        guard blocked.isEmpty else { return .needsPremium(blocked.map { style.applied(to: $0) }) }
        return .applied(apply(style, to: ids))
    }

    /// Whether a restyled widget has a Premium feature the original didn't have, on a free plan.
    private func addsPremium(_ restyled: WidgetDesign, to original: WidgetDesign) -> Bool {
        !isPremium && !Set(restyled.premiumFeatures).isSubset(of: original.premiumFeatures)
    }

    /// Gives saved widgets a saved look, their content untouched. Returns how many changed. Without Premium, a
    /// widget never receives a look that uses it (nothing changes for it).
    @discardableResult
    func apply(_ style: SavedStyle, to ids: Set<UUID>) -> Int {
        var changed = 0
        for index in designs.indices where ids.contains(designs[index].id) {
            let restyled = style.applied(to: designs[index])
            guard restyled != designs[index] else { continue }
            // A Premium feature the widget didn't already have (its own Premium kind, say, stays what it is).
            if addsPremium(restyled, to: designs[index]) { continue }
            designs[index] = restyled
            designs[index].updatedAt = Date()
            changed += 1
        }
        if changed > 0 {
            store.designs = designs
            scheduleWidgetReload()
        }
        return changed
    }

    // MARK: Content

    func updateContent(_ change: (inout ContentState) -> Void) {
        let before = content
        let money = content.money
        change(&content)
        store.content = content
        // A habit streak milestone (7, 21, 30… days).
        Encouragements.consider(from: before, to: content, settings: settings)
        // Habits left, tasks due: the smart notifications follow what is done.
        syncReminders()
        // « Revenus et dépenses fixes » count in Finances too.
        if content.money != money { syncFinances() }
        scheduleWidgetReload()
    }

    var canAddHabit: Bool { isPremium || content.habits.count < Self.freeHabitLimit }

    /// The one way to add a habit: refused (nothing added, false) past the free limit without Premium. The
    /// views that add one open the paywall (`PaywallContext.habitLimit`) on a refusal.
    @discardableResult
    func addHabit(_ habit: Habit) -> Bool {
        guard canAddHabit else { return false }
        updateContent { $0.habits.append(habit) }
        return true
    }

    // MARK: Settings

    /// An opening of the app, for the rating request (not counted in review captures).
    func countOpen(at date: Date = Date()) {
        #if DEBUG
        if ScreenshotMode.isActive { return }
        #endif
        updateSettings { ReviewPrompt.countOpen(&$0, at: date) }
    }

    func updateSettings(_ change: (inout AppSettings) -> Void) {
        let before = settings
        change(&settings)
        // Nothing changed: nothing is written and the widgets aren't reloaded.
        guard settings != before else { return }
        store.settings = settings
        Fmt.uses24HourClock = settings.uses24HourClock
        // Before any view reads the new settings, so rebuilt screens draw with the new style.
        AppStyle.current = AppStyle.style(settings.appStyle, isPremium: isPremium)
        if before.cryptoCurrency != settings.cryptoCurrency {
            crypto = [:]
        }
        if before.remindsWorkout != settings.remindsWorkout || before.remindsMeals != settings.remindsMeals
            || before.remindsBills != settings.remindsBills || before.workoutReminderHour != settings.workoutReminderHour
            || before.mealReminderHour != settings.mealReminderHour || before.currencyCode != settings.currencyCode
            || before.smartPreferences != settings.smartPreferences || before.uses24HourClock != settings.uses24HourClock {
            syncReminders()
        }
        scheduleWidgetReload()
    }

    // MARK: Premium

    func updatePremium(_ state: PremiumState) {
        // Only the date of the last check changed (the store stamps it at every activation): nothing is written
        // and the widgets aren't reloaded for it. Nothing reads that date.
        var comparable = state
        comparable.verifiedAt = premium.verifiedAt
        guard comparable != premium else { return }
        premium = state
        store.premium = state
        AppStyle.current = AppStyle.style(settings.appStyle, isPremium: isPremium)
        scheduleWidgetReload()
    }

    // MARK: Live data

    func refreshCrypto(_ coinID: String) async {
        crypto[coinID] = await CryptoService.load(coinID: coinID, allowNetwork: true)
        // The widgets show at once the price the app just read (in the foreground, this costs no widget budget).
        scheduleWidgetReload()
    }

    /// The calendar's events of the coming week (Mon Quotidien's Planning, the « À venir » widget), and those of the
    /// calendar widgets: when they changed since the last opening, the widgets are drawn again at once.
    func refreshEvents() {
        events = CalendarService.upcoming(hours: 7 * 24, limit: 12)
        calendarDays = CalendarService.days()
        let key = "tessera.calendar.signature"
        let signature = calendarDays.map { days -> String in
            var hash: UInt64 = 5_381
            for event in days {
                let text = "\(event.title)|\(event.start.timeIntervalSince1970)|\(event.end.timeIntervalSince1970)|\(event.colorHex)|\(event.location ?? "")"
                for byte in text.utf8 { hash = hash &* 33 &+ UInt64(byte) }
            }
            return String(hash)
        } ?? ""
        guard signature != UserDefaults.standard.string(forKey: key) ?? "" else { return }
        UserDefaults.standard.set(signature, forKey: key)
        scheduleWidgetReload()
    }

    /// Data for a preview inside the app: the user's real content and the latest fetched data.
    func payload(for design: WidgetDesign) -> WidgetPayload {
        // A Premium kind of widget in a free account shows example data, never the person's own (security audit,
        // 2026-11-26): its records, volume or grid were readable in every preview, at any size, without Premium.
        if !isPremium && design.usesPremiumKind { return SamplePayload.make(for: design) }
        // A combined widget: the data of its first widget, plus what the others follow (coin, companies, markets).
        if design.isCombo, let first = design.partDesigns.first {
            var merged = payload(for: first)
            for part in design.partDesigns.dropFirst() {
                let other = payload(for: part)
                if part.kind == .crypto { merged.crypto = other.crypto }
                if part.kind == .marketOverview { merged.domains.quotes = other.domains.quotes }
                for company in other.domains.companies where !merged.domains.companies.contains(where: { $0.ref.cik == company.ref.cik }) {
                    merged.domains.companies.append(company)
                }
            }
            return merged
        }
        var payload = WidgetPayload()
        payload.settings = settings
        payload.content = content
        // crypto.json is only read for a design that shows a coin.
        if DataNeeds.needs(for: design.kind).contains(.crypto) {
            payload.crypto = crypto[design.options.coinID] ?? CryptoService.cached(design.options.coinID, currency: settings.cryptoCurrency).map { CryptoResult.ready($0) } ?? .unavailable(nil)
        }
        payload.events = events
        payload.calendar = calendarDays
        var data = domains
        if design.kind == .marketOverview {
            data.quotes = ["bitcoin", "ethereum", "solana"].compactMap { id in MarketService.cache.quotes[id] }
        }
        if [.companySnapshot, .companyRevenue, .companyStock, .companyCompare].contains(design.kind) {
            data.companies = CompanyTargets.refs(for: design, following: following).compactMap { companies[$0.cik] }
        }
        payload.domains = data
        return payload
    }

    /// Loads whatever network data a design needs for its preview.
    func prepare(_ design: WidgetDesign) async {
        if design.isCombo {
            for part in design.partDesigns { await prepare(part) }
            return
        }
        let needs = DataNeeds.needs(for: design.kind)
        if needs.contains(.crypto) { await refreshCrypto(design.options.coinID) }
        if needs.contains(.events) || needs.contains(.calendar) { refreshEvents() }
        if needs.contains(.portfolio) || needs.contains(.quotes) || needs.contains(.global) { await refreshMarkets() }
        if needs.contains(.companies) {
            for ref in CompanyTargets.refs(for: design, following: following) {
                await refreshCompany(ref)
            }
        }
        if needs.contains(.fx) { await refreshFX() }
    }

    func refreshMarkets() async {
        #if DEBUG
        // Ads (`-screenshotInvest`, ScreenshotMode): the fixed prices of the capture stay, never the live ones.
        if ScreenshotMode.isActive, UserDefaults.standard.object(forKey: "screenshotInvest") != nil { return }
        #endif
        prices = await MarketService.priceBook(for: portfolio, allowNetwork: true)
        quotes = await MarketService.coinQuotes(portfolio.watchlist, allowNetwork: true)
        global = await MarketService.global(allowNetwork: true)
        stocks = MarketService.cache.stocks
        scheduleWidgetReload()
    }

    func refreshCompany(_ ref: CompanyRef) async {
        if let financials = await CompanyService.financials(ref, allowNetwork: true) {
            companies[ref.cik] = financials
        }
    }

    func refreshFX() async {
        fx = await FXService.rates(base: settings.currencyCode, allowNetwork: true)
    }

    /// Asks the on-device model (when available) to phrase the analysis widgets.
    func refreshInsights() async {
        var payload = WidgetPayload()
        payload.settings = settings
        payload.content = content
        payload.events = events
        payload.domains = domains
        if await AIPhraser.refresh(payload: payload) {
            insights = InsightCache.load()
            scheduleWidgetReload()
        }
    }

    // MARK: Widgets

    /// Coalesces bursts of edits (typing a task, dragging a slider) into one widget reload.
    /// Plans the smart reminders again from the data in memory, once the changes settle.
    func syncReminders() {
        #if DEBUG
        if ScreenshotMode.isActive { return }
        #endif
        remindersTask?.cancel()
        remindersTask = Task {
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
            await SmartReminders.sync(smartInputs())
        }
    }

    /// Everything the notification engine reads, from the data in memory. The steps only when the motion
    /// access is allowed and the iPhone gives them (nothing asked here).
    func smartInputs() -> NotificationEngine.Inputs {
        var inputs = NotificationEngine.Inputs()
        inputs.settings = settings
        inputs.fitness = fitness
        inputs.nutrition = nutrition
        inputs.budget = budget
        inputs.content = content
        inputs.student = student
        inputs.profile = profile
        let counter = StepCounter.shared
        if counter.status == .allowed, let steps = counter.stepsToday, let goal = profile.stepGoal, goal > 0 {
            inputs.steps = NotificationEngine.Steps(today: steps, goal: goal)
        }
        return inputs
    }

    func scheduleWidgetReload() {
        reloadTask?.cancel()
        reloadTask = Task {
            try? await Task.sleep(for: .milliseconds(400))
            guard !Task.isCancelled else { return }
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: Onboarding

    func completeOnboarding() {
        updateSettings {
            $0.hasCompletedOnboarding = true
            $0.hasChosenStyle = true
            $0.hasCompletedProfileSetup = true
        }
    }

    func setStyle(_ style: AppStyleID) {
        // Only Graphite is free: the same lock as everywhere (a free person never saves a Premium color).
        guard style != settings.appStyle, isPremium || !style.isPremium else { return }
        updateSettings { $0.appStyle = style }
    }

    func setAppearance(_ mode: AppearanceMode) {
        guard mode != settings.appearance else { return }
        updateSettings { $0.appearance = mode }
    }

    /// Puts back a backup: the widgets, every mini-app and the settings, then the widgets and the
    /// reminders follow. Premium status isn't in a backup (it belongs to the App Store account).
    func restore(_ archive: DataBackup.Archive) {
        let previousHabits = content.habits.map(\.id)
        let previousLimitedDesigns = limitedDesignCount
        let previousHabitCount = content.habits.count
        DataBackup.restore(archive, store: store)
        reloadFromDisk()
        // A backup never gives more than the free plan (or than this iPhone already had): the rest is not restored.
        if !isPremium {
            let designLimit = max(Self.freeDesignLimit, previousLimitedDesigns)
            var counted = 0
            let overflow = designs.filter { design in
                guard Self.countsTowardFreeLimit(design) else { return false }
                counted += 1
                return counted > designLimit
            }
            delete(overflow)
            let habitLimit = max(Self.freeHabitLimit, previousHabitCount)
            if content.habits.count > habitLimit {
                updateContent { $0.habits = Array($0.habits.prefix(habitLimit)) }
            }
        }
        let habits = Set(content.habits.map(\.id))
        for id in previousHabits where !habits.contains(id) { NotificationScheduler.cancelHabitReminder(id) }
        for habit in content.habits { NotificationScheduler.syncHabitReminder(habit) }
        for design in designs { NotificationScheduler.syncCountdownReminder(for: design) }
        syncReminders()
        scheduleWidgetReload()
    }

    /// Erases everything the user created. Premium status is kept (it belongs to the App Store account), and so
    /// is the count of the free dish analyses (`photoScansUsed`): erasing the data never gives them back.
    func resetAllData() {
        let photoScansUsed = nutrition.photoScansUsed
        // The Stripe key lives in the keychain, outside the shared files: it goes with the data.
        SecretStore.delete(StripeSync.keychainAccount)
        // The automatic Apple Pay import (Wallet) is turned off and forgets what it read.
        WalletImport.reset()
        for design in designs {
            if case let .photo(name) = design.background { ImageStore.delete(named: name) }
            for photo in design.options.photos { ImageStore.delete(named: photo.file) }
        }
        // Every photo of the store, the ones no widget holds any more too.
        for name in ImageStore.allNames() { ImageStore.delete(named: name) }
        designs = []
        content = ContentState()
        var fresh = AppSettings()
        fresh.hasCompletedOnboarding = true
        // The look of the app is a preference, not data: it stays.
        fresh.appStyle = settings.appStyle
        fresh.appearance = settings.appearance
        fresh.unitSystem = settings.unitSystem
        fresh.currencyCode = settings.currencyCode
        fresh.uses24HourClock = settings.uses24HourClock
        fresh.hasChosenStyle = settings.hasChosenStyle
        fresh.profileName = settings.profileName
        fresh.hasCompletedProfileSetup = settings.hasCompletedProfileSetup
        fresh.hasSeenTutorial = settings.hasSeenTutorial
        settings = fresh
        store.designs = designs
        store.content = content
        store.settings = settings
        store.remove(.crypto)
        for file in [StoreFile.nutrition, .fitness, .budget, .business, .portfolio, .following, .student, .travel, .car, .productivity, .life, .markets, .companies, .fx, .insights, .styles] {
            store.remove(file)
        }
        // The copies of damaged files are the person's data too.
        store.removeRecovery()
        // « Mes styles », the steps of the days already seen, how often each mini-app was opened, the ones taken
        // off Home, the favorite setups, and the icon of the Home Screen: all of it belongs to the person.
        savedStyles = []
        UserDefaults.standard.removeObject(forKey: StepCounter.historyKey)
        for key in ["miniAppOpens", "miniAppsHidden", SetupFavorites.key] {
            UserDefaults.standard.removeObject(forKey: key)
        }
        if AppIconSwitcher.current != AppIconChoice.main {
            Task { _ = await AppIconSwitcher.apply(AppIconChoice(asset: AppIconChoice.main, title: "")) }
        }
        // What the scanner learned of the person's own plates (visual memory of validated zones) goes too.
        PersonalFoodMemoryStore.clear()
        // « Mes informations » start over too; the name stays, like the first name.
        var freshProfile = UserProfile()
        freshProfile.lastName = profile.lastName
        freshProfile.migrated = true
        profile = freshProfile
        store.save(profile)
        nutrition = NutritionState()
        if photoScansUsed > 0 {
            nutrition.photoScansUsed = photoScansUsed
            store.save(nutrition)
        }
        fitness = FitnessState()
        budget = BudgetState()
        business = BusinessState()
        portfolio = PortfolioState()
        following = MarketsState()
        student = StudentState()
        travel = TravelState()
        car = CarState()
        productivity = ProductivityState()
        life = LifeState()
        insights = InsightCache()
        crypto = [:]
        NotificationScheduler.cancelAll()
        NotificationLog().save()
        // The encouragements sent are data about the person's activity: they start over too. The review
        // log (Apple limits the prompt per year, whatever the data) and the permission explanations (the
        // system answers stay as they are in iOS) are not data and are kept on purpose.
        EncouragementLog().save()
        scheduleWidgetReload()
    }
}

// MARK: - Premium access

extension AppModel {
    /// Whether a library exercise opens, with its sheet and the person's data on it: Premium only. Its sets
    /// stay recorded and the sessions that hold it keep working without Premium.
    func canOpenExercise(_ id: String) -> Bool {
        ExerciseLibrary.isOpen(id, isPremium: isPremium)
    }
}

// MARK: - Removed features

extension AppModel {
    /// The water mini-app was removed (2026-10-15): its widgets leave « Mes widgets » (and the combined
    /// widgets that held one keep their other parts), its reminders stop. The glasses already noted stay
    /// in the saved data, untouched, so nothing else is lost.
    fileprivate func removeRetiredFeatures() {
        var kept: [WidgetDesign] = []
        var changed = false
        for var design in designs {
            if design.isCombo, design.options.parts.contains(where: { $0.kind.isRetired }) {
                design.options.parts.removeAll { $0.kind.isRetired }
                changed = true
                guard let first = design.options.parts.first else { continue }
                if design.kind.isRetired { design.kind = first.kind }
            } else if design.kind.isRetired {
                changed = true
                continue
            }
            kept.append(design)
        }
        if changed {
            designs = kept
            store.designs = kept
            scheduleWidgetReload()
        }
        if settings.hydrationReminders {
            updateSettings { $0.hydrationReminders = false }
            NotificationScheduler.cancelWaterReminders()
        }
    }
}

// MARK: - « Mes informations »

extension AppModel {
    /// Installs from before « Mes informations »: a value already changed in a space counts as given,
    /// and the body weight moves to the profile, its only home from now on.
    fileprivate func migrateProfile() {
        guard !profile.migrated else { return }
        var migrated = profile
        let nutritionDefaults = NutritionGoals()
        if nutrition.goals.kcal != nutritionDefaults.kcal { migrated.provided.insert(.kcalTarget) }
        if nutrition.goals.protein != nutritionDefaults.protein { migrated.provided.insert(.proteinTarget) }
        if nutrition.goals.carbs != nutritionDefaults.carbs { migrated.provided.insert(.carbsTarget) }
        if nutrition.goals.fat != nutritionDefaults.fat { migrated.provided.insert(.fatTarget) }
        if fitness.weeklyGoal != FitnessState().weeklyGoal { migrated.provided.insert(.weeklyWorkouts) }
        if budget.monthlyBudget != BudgetState().monthlyBudget { migrated.provided.insert(.monthlyBudget) }
        if business.name != BusinessState().name { migrated.provided.insert(.businessName) }
        if business.monthlyGoal != BusinessState().monthlyGoal { migrated.provided.insert(.businessGoal) }
        if productivity.weeklyFocusGoalHours != ProductivityState().weeklyFocusGoalHours { migrated.provided.insert(.focusGoal) }
        if content.hydration.goal != HydrationState().goal { migrated.provided.insert(.hydrationGoal) }
        if car.name != CarState().name { migrated.provided.insert(.carName) }
        if migrated.weightKg == nil, fitness.bodyWeightKg != FitnessState().bodyWeightKg {
            migrated.weightKg = fitness.bodyWeightKg
        }
        migrated.migrated = true
        profile = migrated
        store.save(profile)
    }

    /// The study hours of « Mes paramètres » used to be a second number (`weeklyStudyHours`) that nothing read; the
    /// goal everything uses is `StudentState.weeklyStudyGoalHours`. An account that typed the old one while the goal
    /// was never set takes it over, once (the goal then counts as given, so this does not run again). The old
    /// field stays in the file.
    func migrateStudyGoal() {
        guard !profile.knows(.studyGoal) else { return }
        // A goal already set on the Révisions page is the person's: it is kept, and counts as given so that
        // « Mes paramètres » shows it.
        if student.weeklyStudyGoalHours != StudentState().weeklyStudyGoalHours {
            markProvided(.studyGoal)
            return
        }
        guard let typed = profile.weeklyStudyHours, typed > 0 else { return }
        setStudyGoal(typed)
    }

    /// The user cleared a value: it is unknown again (the space keeps its default, never shown as theirs).
    func forget(_ fact: ProvidedFact) {
        guard profile.provided.contains(fact) else { return }
        update(\.profile) { $0.provided.remove(fact) }
    }

    /// Today's odometer reading (replaces one already noted today). Clearing the field changes nothing.
    func setOdometer(_ kilometres: Double?) {
        guard let kilometres, kilometres > 0 else { return }
        let now = Date()
        update(\.car) { state in
            state.readings.removeAll { DateMath.isSameDay($0.date, now) }
            state.readings.append(OdometerReading(date: now, km: kilometres))
        }
    }

    /// The odometer as shown in « Mes informations »: today's reading while it is being typed, else the latest.
    var odometer: Double? {
        todayOdometerReading ?? CarMath.odometer(car)
    }

    private var todayOdometerReading: Double? {
        car.readings.last { DateMath.isSameDay($0.date, Date()) }?.km
    }

    private func markProvided(_ facts: ProvidedFact...) {
        guard !Set(facts).isSubset(of: profile.provided) else { return }
        update(\.profile) { $0.provided.formUnion(facts) }
    }

    /// The daily nutrition targets typed by hand (« Mes infos »). Nil leaves a target as it was.
    func setNutritionTargets(kcal: Double? = nil, protein: Double? = nil, carbs: Double? = nil, fat: Double? = nil) {
        let typed: [(NutritionTarget, Double?)] = [(.kcal, kcal), (.protein, protein), (.carbs, carbs), (.fat, fat)]
        for (target, value) in typed where value != nil {
            setNutritionTarget(target, value)
        }
    }

    /// A target typed by hand. While the targets follow the calculation, it stays as typed (« Personnalisé »)
    /// and the others keep following; the macronutrients then follow typed calories. Nil gives it back to the
    /// calculation (or, without the calculation, makes it unknown again).
    func setNutritionTarget(_ target: NutritionTarget, _ value: Double?) {
        let auto = profile.followsNutritionCalculation
        guard let value else {
            if auto {
                resetNutritionTarget(target)
            } else if let fact = target.providedFact {
                forget(fact)
            }
            return
        }
        update(\.nutrition) { $0.goals[target] = max(0, value) }
        update(\.profile) { profile in
            profile.nutritionAuto = auto
            if auto { profile.customTargets.insert(target) }
            if let fact = target.providedFact { profile.provided.insert(fact) }
        }
    }

    /// Back to the calculated value.
    func resetNutritionTarget(_ target: NutritionTarget) {
        update(\.profile) { profile in
            profile.nutritionAuto = true
            profile.customTargets.remove(target)
        }
    }

    /// Targets that follow the calculation (on), or stay as they are now, the person's own (off).
    func setNutritionCalculation(_ on: Bool) {
        update(\.profile) { profile in
            profile.nutritionAuto = on
            if on { profile.customTargets = [] }
        }
        if !on { markProvided(.kcalTarget, .proteinTarget, .carbsTarget, .fatTarget) }
    }

    /// The activity level of the calculation: the one chosen, else the one of the workouts per week.
    func setNutritionActivity(_ activity: NutritionCalculator.Activity?) {
        update(\.profile) { $0.calculatedActivity = activity }
    }

    /// A touch on an activity chip: the chosen level touched again goes back to the workouts; the level the workouts
    /// give (nothing chosen yet) touched changes nothing, so it keeps following them; any other level is chosen.
    func tapNutritionActivity(_ level: NutritionCalculator.Activity) {
        if profile.calculatedActivity == nil, activityFromWorkouts == level { return }
        setNutritionActivity(profile.calculatedActivity == level ? nil : level)
    }

    /// The one goal, for Sport and Nutrition (nil takes it back). Nothing else is written: targets that
    /// follow the calculation follow the new goal; targets set by hand stay as they are, and Nutrition
    /// proposes the new calculation (`goalChangeProposal`).
    func setGoal(_ goal: FitnessGoal?) {
        // The goal the targets stand for is noted BEFORE it changes (an older account has none noted yet), so
        // the first change is proposed too. Without any goal until now the calculation was maintaining.
        noteTargetsGoal()
        if profile.goal == nil, profile.targetsGoal == nil,
           !profile.followsNutritionCalculation || !profile.customTargets.isEmpty {
            update(\.profile) { $0.targetsGoal = .maintain }
        }
        update(\.profile) { $0.setGoal(goal) }
    }

    /// Remembers the goal the targets stand for: the first time it is known, or while every target follows the
    /// calculation (they follow the new goal). Targets set by hand keep the older goal, so that the change
    /// can be proposed rather than applied.
    private func noteTargetsGoal() {
        guard let goal = profile.goal, profile.targetsGoal != goal else { return }
        let purelyCalculated = profile.followsNutritionCalculation && profile.customTargets.isEmpty
        guard profile.targetsGoal == nil || purelyCalculated else { return }
        update(\.profile) { $0.targetsGoal = goal }
    }

    /// The calculation to offer after the goal changed while some targets are the person's own: nil when
    /// there is nothing to offer (every target follows the calculation, nothing changed, or the body
    /// is not known yet). Never applied by itself.
    var goalChangeProposal: NutritionGoals? {
        guard let goal = profile.goal, let seen = profile.targetsGoal, seen != goal else { return nil }
        guard !profile.followsNutritionCalculation || !profile.customTargets.isEmpty else { return nil }
        guard let fresh = recommendedNutritionGoals(followingTypedCalories: false) else { return nil }
        let current = nutrition.goals
        guard abs(fresh.kcal - current.kcal) >= 1 || abs(fresh.protein - current.protein) >= 1 else { return nil }
        return fresh
    }

    /// « Utiliser ce calcul »: the calories and the three macronutrients go back to the calculation for the
    /// new goal (the targets that follow it take them; for targets kept by hand, the four values are written
    /// and stay the person's own).
    func useGoalChangeProposal() {
        guard let fresh = recommendedNutritionGoals(followingTypedCalories: false) else { return }
        if profile.followsNutritionCalculation {
            update(\.profile) { profile in
                profile.customTargets.subtract([.kcal, .protein, .carbs, .fat])
                profile.targetsGoal = profile.goal
            }
        } else {
            update(\.nutrition) {
                $0.goals.kcal = fresh.kcal
                $0.goals.protein = fresh.protein
                $0.goals.carbs = fresh.carbs
                $0.goals.fat = fresh.fat
            }
            markProvided(.kcalTarget, .proteinTarget, .carbsTarget, .fatTarget)
            update(\.profile) { $0.targetsGoal = $0.goal }
        }
    }

    /// « Garder mes valeurs »: the proposal is set aside, the targets stay as they are.
    func keepNutritionTargets() {
        update(\.profile) { $0.targetsGoal = $0.goal }
    }

    /// Targets the user set or accepted at once. `calculatedWith` is an activity of the calculation: the
    /// targets then follow the body data they come from.
    func setNutritionGoals(_ goals: NutritionGoals, calculatedWith activity: NutritionCalculator.Activity? = nil) {
        update(\.nutrition) { $0.goals = goals }
        update(\.profile) { profile in
            profile.provided.formUnion([.kcalTarget, .proteinTarget, .carbsTarget, .fatTarget])
            profile.nutritionAuto = activity != nil
            profile.customTargets = []
            if let activity { profile.calculatedActivity = activity }
        }
    }

    /// Recalculates the targets that follow the calculation, when what they depend on changed (the body, the
    /// aim, the activity, the workouts per week). Targets typed by hand stay; calories typed by hand lead the
    /// macronutrients.
    func followCalculatedNutritionGoals() {
        noteTargetsGoal()
        guard profile.followsNutritionCalculation, let fresh = recommendedNutritionGoals() else { return }
        var goals = nutrition.goals
        for target in NutritionTarget.allCases where !profile.customTargets.contains(target) {
            goals[target] = fresh[target]
        }
        if goals != nutrition.goals {
            // Through `update`, which starts again from the saved file: a quick add made from a widget since
            // the last read is kept (saving the copy in memory would write over it).
            update(\.nutrition) { $0.goals = goals }
        }
        // Calculated from the person's own body: every widget counts them as theirs, and they keep following
        // the calculation once given (the mode is kept, not guessed again).
        let facts: Set<ProvidedFact> = [.kcalTarget, .proteinTarget, .carbsTarget, .fatTarget]
        if profile.nutritionAuto == nil || !facts.isSubset(of: profile.provided) {
            update(\.profile) { profile in
                profile.nutritionAuto = true
                profile.provided.formUnion(facts)
            }
        }
    }

    /// The targets the calculation recommends now, with calories typed by hand leading the macronutrients
    /// (`followingTypedCalories`). Nil until the age, the height, the weight and the gender are known.
    func recommendedNutritionGoals(followingTypedCalories: Bool = true) -> NutritionGoals? {
        guard let age, let height = profile.heightCm, let weight = profile.weightKg, let sex = profile.calculatorSex else { return nil }
        var typed = followingTypedCalories && profile.customTargets.contains(.kcal) ? nutrition.goals.kcal : nil
        // The calories the user accepted for a weight goal lead the macronutrients too (no plan: unchanged).
        var goal = nutritionGoal
        if let accepted = inForceWeightPlanKcal, let aim = profile.aim {
            typed = typed ?? accepted
            goal = profile.goal?.calculatorGoal ?? aim.calculatorGoal
        }
        // Within the safety bounds (a minor, a pregnancy, a low body mass index, the calories floor, the ranges).
        return NutritionSafety.goals(sex: sex, age: age, heightCm: height, weightKg: weight,
                                     activity: nutritionActivity, goal: goal, kcal: typed)
    }

    // MARK: Weight plan (chantier 15)

    /// The weight goal, while the aim chosen is to lose or to gain (another aim sets it aside, unchanged).
    var activeWeightPlan: WeightPlan? {
        guard let plan = profile.weightPlan, let aim = profile.aim, aim != .maintain else { return nil }
        return plan
    }

    /// The calories accepted for the plan, only while the plan still holds: same aim as the one chosen and a
    /// calculation that is still safe (never a deficit that outlives an unsafe plan, a pregnancy answer, a
    /// minor, or another aim). Otherwise nil, and the calculation of before applies.
    var inForceWeightPlanKcal: Double? {
        guard let plan = activeWeightPlan, let accepted = plan.acceptedKcal, plan.aim == profile.aim else { return nil }
        switch evaluateWeightPlan() {
        case .ok?, .adjusted?: return accepted
        default: return nil
        }
    }

    /// The profile as the nutrition calculation reads it: the activity is the one of the rest of Nutrition.
    private var weightPlanProfile: UserProfile {
        var copy = profile
        copy.calculatedActivity = nutritionActivity
        return copy
    }

    /// A reasonable number of weeks for a goal: the middle of the advised pace (0,6 % of the weight a week
    /// to lose, 0,35 % to gain), between 4 weeks and two years.
    func defaultWeightPlanWeeks(targetKg: Double) -> Int {
        guard let weight = WeightPlanCalculator.smoothedWeight(profile.weightLog) ?? profile.weightKg, weight > 0 else { return 12 }
        let percent = targetKg < weight ? 0.6 : 0.35
        let weeks = (abs(targetKg - weight) / (percent / 100 * weight)).rounded(.up)
        guard weeks.isFinite else { return 12 }
        return min(max(Int(weeks), 4), WeightPlanCalculator.maxSuggestedWeeks)
    }

    /// Sets (or changes) the weight to reach and the day. The calories already accepted stay in force until
    /// the user accepts the new calculation: nothing changes by itself. A missing target changes nothing
    /// (`removeWeightPlan` takes the goal away).
    func setWeightPlan(targetKg: Double?, targetDate: Date? = nil, now: Date = Date()) {
        guard let targetKg, targetKg.isFinite, targetKg > 0 else { return }
        let minor = profile.isMinor(birthday: life.birthday, now: now)
        update(\.profile) { profile in
            // The calculation reads an unanswered situation as « préfère ne pas répondre » (no loss, no gain).
            // The question is not asked of a man: for him only, an adult is written. Anyone else answers
            // it herself (or themselves); a minor is left to the calculation.
            if profile.lifeStage == nil && !minor && profile.sex == .male { profile.lifeStage = .adult }
            if var plan = profile.weightPlan {
                // A day never chosen (still the default of the previous weight) follows the new weight.
                let untouched = targetDate == nil && plan.acceptedKcal == nil
                    && plan.targetDate == defaultWeightPlanDate(from: plan.startDate, targetKg: plan.targetKg)
                plan.targetKg = targetKg
                if let targetDate {
                    plan.targetDate = targetDate
                } else if untouched {
                    plan.targetDate = defaultWeightPlanDate(from: plan.startDate, targetKg: targetKg)
                }
                profile.weightPlan = plan
            } else {
                let start = WeightPlanCalculator.smoothedWeight(profile.weightLog, now: now) ?? profile.weightKg ?? targetKg
                let date = targetDate ?? defaultWeightPlanDate(from: now, targetKg: targetKg)
                profile.weightPlan = WeightPlan(targetKg: targetKg, startKg: start, startDate: now, targetDate: date)
            }
        }
    }

    private func defaultWeightPlanDate(from start: Date, targetKg: Double) -> Date {
        let days = defaultWeightPlanWeeks(targetKg: targetKg) * 7
        return DateMath.calendar.date(byAdding: .day, value: days, to: start) ?? start.addingTimeInterval(Double(days) * 86_400)
    }

    /// The date alone (the weight stays); nothing without a goal.
    func setWeightPlanDate(_ date: Date) {
        guard let plan = profile.weightPlan else { return }
        setWeightPlan(targetKg: plan.targetKg, targetDate: date)
    }

    /// The calculation of the goal now, without saving anything (nil: no goal for the aim chosen).
    func evaluateWeightPlan(now: Date = Date()) -> WeightPlanCalculator.Outcome? {
        guard let plan = activeWeightPlan, let aim = profile.aim else { return nil }
        let days = WeightPlanCalculator.days(until: plan.targetDate, from: now)
        let input = WeightPlanCalculator.input(profile: weightPlanProfile, birthday: life.birthday, aim: aim,
                                               targetKg: plan.targetKg, days: days, now: now)
        return WeightPlanCalculator.evaluate(input)
    }

    /// The user accepts the calculation: its calories and macronutrients become the targets, as calculated
    /// targets (typed targets stay theirs). Nothing is applied for an unsafe or uncalculable goal (false).
    @discardableResult
    func acceptWeightPlan(now: Date = Date()) -> Bool {
        guard let outcome = evaluateWeightPlan(now: now) else { return false }
        switch outcome {
        case .ok(let plan), .adjusted(let plan, _):
            applyWeightPlan(kcal: plan.targetKcal, goals: plan.goals, startKg: plan.startKg, now: now)
            return true
        case .unsafe, .referToProfessional:
            return false
        }
    }

    /// A change of calories the weigh-ins call for, to accept or not (nil: nothing to propose now).
    func proposedAdjustment(now: Date = Date()) -> WeightPlanCalculator.Proposal? {
        guard let plan = activeWeightPlan, plan.acceptedKcal != nil else { return nil }
        return WeightPlanCalculator.proposeAdjustment(plan: plan, profile: weightPlanProfile, birthday: life.birthday,
                                                      currentKcal: nutrition.goals.kcal, now: now)
    }

    func acceptAdjustment(_ proposal: WeightPlanCalculator.Proposal, now: Date = Date()) {
        guard let plan = activeWeightPlan, plan.acceptedKcal != nil else { return }
        let smoothed = WeightPlanCalculator.smoothedWeight(profile.weightLog, now: now) ?? profile.weightKg ?? plan.startKg
        applyWeightPlan(kcal: proposal.newKcal, goals: proposal.goals, startKg: smoothed, now: now)
    }

    /// « Plus tard »: no new proposal for two weeks.
    func dismissAdjustment(now: Date = Date()) {
        guard profile.weightPlan != nil else { return }
        update(\.profile) { $0.weightPlan?.dismissedProposalDate = now }
    }

    /// Takes the goal away. Targets that follow the calculation go back to it; typed ones stay.
    func removeWeightPlan() {
        guard profile.weightPlan != nil else { return }
        update(\.profile) { $0.weightPlan = nil }
    }

    /// Keeps the accepted calories in the plan (a new start for the tracking) and puts them in force. While
    /// the targets follow the calculation, the calculation reads them (`recommendedNutritionGoals`); for
    /// targets kept by hand, the four main values are written (the mode stays manual).
    private func applyWeightPlan(kcal: Double, goals: NutritionGoals, startKg: Double, now: Date) {
        let manual = !profile.followsNutritionCalculation
        update(\.profile) { profile in
            guard var plan = profile.weightPlan else { return }
            plan.acceptedKcal = kcal
            plan.startKg = startKg
            plan.startDate = now
            plan.dismissedProposalDate = nil
            profile.weightPlan = plan
        }
        if manual {
            update(\.nutrition) {
                $0.goals.kcal = goals.kcal
                $0.goals.protein = goals.protein
                $0.goals.carbs = goals.carbs
                $0.goals.fat = goals.fat
            }
            markProvided(.kcalTarget, .proteinTarget, .carbsTarget, .fatTarget)
        }
    }

    /// The steps of the calculation, for « Comment c'est calculé ».
    var nutritionBreakdown: NutritionCalculator.Breakdown? {
        guard let age, let height = profile.heightCm, let weight = profile.weightKg, let sex = profile.calculatorSex else { return nil }
        return NutritionCalculator.breakdown(sex: sex, age: age, heightCm: height, weightKg: weight, activity: nutritionActivity, goal: nutritionGoal)
    }

    /// What the calculation still needs, in the order the questions are asked.
    var nutritionCalculationMissing: [String] {
        var missing: [String] = []
        if age == nil { missing.append(tr("ton âge")) }
        if profile.heightCm == nil { missing.append(tr("ta taille")) }
        if profile.weightKg == nil { missing.append(tr("ton poids")) }
        if profile.calculatorSex == nil { missing.append(tr("ton genre")) }
        return missing
    }

    /// The activity of the calculation: the one chosen, else the workouts per week, else light.
    var nutritionActivity: NutritionCalculator.Activity {
        profile.calculatedActivity ?? activityFromWorkouts ?? .light
    }

    /// The aim of the calculation: the one goal shared by Sport and Nutrition (`UserProfile.goal`), else
    /// maintaining. A loss or a gain only where it is safe for the body known (`NutritionSafety.allowedGoal`):
    /// maintaining otherwise.
    var nutritionGoal: NutritionCalculator.Goal {
        let requested = profile.goal?.calculatorGoal ?? .maintain
        guard let height = profile.heightCm, let weight = profile.weightKg else { return requested }
        return NutritionSafety.allowedGoal(requested, heightCm: height, weightKg: weight,
                                           isMinor: profile.isMinor(birthday: life.birthday), lifeStage: profile.lifeStage)
    }

    func setWeeklyWorkouts(_ count: Int) {
        update(\.fitness) { $0.weeklyGoal = min(7, max(1, count)) }
        markProvided(.weeklyWorkouts)
    }

    func setMonthlyBudget(_ amount: Double) {
        update(\.budget) { $0.monthlyBudget = max(0, amount) }
        markProvided(.monthlyBudget)
    }

    /// « Solde de départ »: what the account held at the start of a day; nil takes it away (the
    /// balance chart starts from zero again).
    func setOpeningBalance(_ amount: Double?, on date: Date) {
        update(\.budget) {
            $0.openingBalance = amount
            $0.openingDate = amount == nil ? nil : DateMath.startOfDay(date)
        }
    }

    func setBusinessName(_ name: String) {
        update(\.business) { $0.name = name }
        markProvided(.businessName)
    }

    func setBusinessGoal(_ amount: Double) {
        update(\.business) { $0.monthlyGoal = max(0, amount) }
        markProvided(.businessGoal)
    }

    func setFocusGoal(_ hours: Double) {
        update(\.productivity) { $0.weeklyFocusGoalHours = max(0.5, hours) }
        markProvided(.focusGoal)
    }

    /// The study hours a week: the one goal of Études (page Révisions, card, widget, notifications).
    func setStudyGoal(_ hours: Double) {
        update(\.student) { $0.weeklyStudyGoalHours = min(60, max(1, hours)) }
        markProvided(.studyGoal)
    }

    func setCarName(_ name: String) {
        update(\.car) { $0.name = name }
        markProvided(.carName)
    }

    /// The body weight: the profile is its only home, every space and widget reads it from there.
    func setWeight(_ kilograms: Double?) {
        update(\.profile) { $0.recordWeight(kilograms) }
    }

    /// The age, kept as a birth year unless the birthday of « Ma vie » is set.
    var age: Int? { profile.age(birthday: life.birthday) }

    func setAge(_ years: Int?) {
        update(\.profile) { profile in
            profile.birthYear = years.flatMap { $0 > 0 && $0 < 120 ? DateMath.calendar.component(.year, from: Date()) - $0 : nil }
        }
    }

    /// Nutrition targets from the profile (Mifflin-St Jeor) with this activity, when age, height, weight and
    /// sex are known.
    func calculatedNutritionGoals(activity: NutritionCalculator.Activity) -> NutritionGoals? {
        guard let age, let height = profile.heightCm, let weight = profile.weightKg, let sex = profile.calculatorSex else { return nil }
        return NutritionSafety.goals(sex: sex, age: age, heightCm: height, weightKg: weight, activity: activity, goal: nutritionGoal)
    }

    /// The activity level that goes with the workouts per week, when the user gave them.
    var activityFromWorkouts: NutritionCalculator.Activity? {
        guard profile.knows(.weeklyWorkouts) else { return nil }
        return NutritionCalculator.Activity.forWorkouts(perWeek: fitness.weeklyGoal)
    }
}

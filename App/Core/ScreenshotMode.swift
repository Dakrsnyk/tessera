import SwiftUI
import WidgetKit

#if DEBUG
/// Test-build helper: `-screenshotScreen <name>` opens a given screen with demo content,
/// so the CI can capture every screen and every widget for visual review.
enum ScreenshotMode {
    static var screen: String? { UserDefaults.standard.string(forKey: "screenshotScreen") }
    static var isActive: Bool { screen != nil }

    enum Action {
        case none
        case onboarding
        case gallery(String)
    }

    @MainActor
    static func apply(model: AppModel, router: Router) -> Action {
        guard let screen else { return .none }
        seed(model)
        // A capture of a new person (`…-fresh`) clears the demo data: the next captures bring it back.
        if !screen.hasSuffix("-fresh"), model.fitness.routines.isEmpty, model.student.courses.isEmpty {
            restoreDemoData(model)
        }
        model.seedDemoCaches(SampleData.domains(now: Date()))
        // Ads: `-screenshotTasksDone 1`, the demo tasks with their first N open ones checked (the Tasks screen just after a
        // tap). Saved like any change: in scripts/ad_screens.txt a last line with 0 puts the list back for the next captures.
        // `-screenshotTasksDone 0` puts the demo list back unchecked (the captures that follow see the usual tasks).
        // Ads (« Your day in two sentences. », c1223-1300-2, 2026-12-08): `-screenshotTasks Call%20the%20dentist|Buy%20groceries`,
        // these open tasks due today instead of the demo ones, as `tasks=` of an export job (the launch arguments are cut at the
        // spaces, hence the %20); with `-screenshotTasksDone N`, the first N of them checked.
        let adTasks = UserDefaults.standard.string(forKey: "screenshotTasks")
        if UserDefaults.standard.object(forKey: "screenshotTasksDone") != nil || adTasks != nil {
            let tasksDone = UserDefaults.standard.integer(forKey: "screenshotTasksDone")
            model.updateContent { content in
                // From the demo list (or the given one) each time, so the capture is the same however many times it runs.
                content.tasks = adTasks.map { text in
                    text.split(separator: "|").map { name in
                        TaskItem(title: String(name).removingPercentEncoding ?? String(name), due: DateMath.startOfDay(Date()))
                    }
                } ?? SampleData.content(now: Date()).tasks
                for id in content.tasks.filter({ !$0.isDone }).prefix(tasksDone).map(\.id) { content.toggleTask(id) }
            }
        }
        // Ads: `-screenshotInvest 1` (or 2, a minute later), the made-up portfolio, watchlist and fixed prices of AdInvest
        // (c1219-1300); AppModel.refreshMarkets then keeps them instead of reading the live prices.
        if UserDefaults.standard.object(forKey: "screenshotInvest") != nil {
            let step = min(max(UserDefaults.standard.integer(forKey: "screenshotInvest"), 1), 2)
            var data = SampleData.domains(now: Date())
            AdInvest.apply(step, to: &data, now: Date())
            model.update(\.portfolio) { $0 = data.portfolio }
            model.seedDemoCaches(data)
        }
        // Ads: `-screenshotMealsNone 1`, the day without any meal; `-screenshotFood pasta:250,tomatosauce:125,bread:40`, then this
        // lunch noted now (AdMeals, « Same calories. Not the same protein. »). Saved like any change: give both, so that the
        // capture is the same however many times it runs.
        let foodText = UserDefaults.standard.string(forKey: "screenshotFood")
        if UserDefaults.standard.bool(forKey: "screenshotMealsNone") || foodText != nil {
            let clears = UserDefaults.standard.bool(forKey: "screenshotMealsNone")
            let items = foodText.flatMap(AdMeals.items) ?? []
            model.update(\.nutrition) { state in
                if clears { AdMeals.clearDay(&state, now: Date()) }
                AdMeals.log(items, into: &state, now: Date())
            }
        }
        // Ads: `-screenshotFitnessRoutine full` (or upper, lower), the demo workout under way on that routine whatever the day of
        // the run (AdFitness, « What's your deadlift PR? »). Saved like any change, and the same however many times it runs.
        if let id = UserDefaults.standard.string(forKey: "screenshotFitnessRoutine") {
            model.update(\.fitness) { state in _ = AdFitness.startDemoSession(id, in: &state, now: Date()) }
        }
        // Ads: `-screenshotBedtime 5`, the tasks, the deadline and the project of « Empty your head before bed. » (AdBedtime).
        if UserDefaults.standard.object(forKey: "screenshotBedtime") != nil {
            let step = UserDefaults.standard.integer(forKey: "screenshotBedtime")
            var tasks = model.content.tasks
            var productivity = model.productivity
            AdBedtime.apply(step, tasks: &tasks, productivity: &productivity, now: Date())
            model.updateContent { $0.tasks = tasks }
            model.update(\.productivity) { $0 = productivity }
        }
        // Ads: `-screenshotLights 1`, the habits of « One light for every day you tried. » (AdLights).
        if UserDefaults.standard.bool(forKey: "screenshotLights") {
            model.updateContent { $0.habits = AdLights.habits(now: Date()) }
        }
        // Ads: `-screenshotNotes 1`, the widget of « A gift that changes every morning. » in « Photos et citations » (AdNotes).
        if UserDefaults.standard.bool(forKey: "screenshotNotes"), !model.photoQuoteDesigns.contains(where: { $0.options.quote?.texts == AdNotes.texts }) {
            model.save(AdNotes.design())
        }
        // The offer is captured as a free user sees it (and Home with its gold « Premium » sign, `home-free`);
        // every other screen with Premium unlocked. The first launch too: a new person has no Premium.
        model.setDebugPremium(!screen.hasPrefix("onboarding") && screen != "paywall" && screen != "setups-free" && screen != "home-free" && screen != "studio-free"
            // `-screenshotFree 1`: any other screen as a person without Premium sees it.
            && !UserDefaults.standard.bool(forKey: "screenshotFree"))
        // `-screenshotStyle ocean -screenshotAppearance dark`: the app style to capture with (default otherwise).
        let defaults = UserDefaults.standard
        // Ads: `-screenshotCourseColors forest`, the demo courses drawn in the greens of a Home Screen.
        StudentState.adCourseColors = defaults.string(forKey: "screenshotCourseColors").flatMap(StudentState.adCourseColors(named:))
        model.updateSettings {
            $0.appStyle = defaults.string(forKey: "screenshotStyle").flatMap(AppStyleID.init(named:)) ?? .free
            $0.appearance = defaults.string(forKey: "screenshotAppearance").flatMap(AppearanceMode.init(rawValue:)) ?? .system
            $0.hasChosenStyle = true
            $0.hasCompletedProfileSetup = true
            // The tour follows the first questions; every other capture starts without it.
            $0.hasSeenTutorial = !screen.hasPrefix("onboarding")
            // Captures and tests start with no guide shown after a save (a counter left by an earlier run would change them).
            $0.addGuideCount = 0
        }
        // The first launch starts with nothing about the user (a topic page, with the interest that leads to it).
        // Every other capture shows « Mes informations » filled in, whatever an earlier capture left.
        if !screen.hasPrefix("onboarding"), !screen.hasSuffix("-fresh"), model.profile != .sample {
            model.update(\.profile) { $0 = .sample }
            // The demo « Ma vie » too, if a first launch (no birthday) came before.
            if model.life.birthday == nil { model.update(\.life) { $0 = SampleData.domains(now: Date()).life } }
        }
        if screen.hasPrefix("onboarding") {
            let topic = ProfileTopic(rawValue: String(screen.dropFirst("onboarding-".count)))
            // Nothing about the person: the demo birthday of « Ma vie » (set by the demo data) would otherwise
            // give an age and lock the age field of « Mes informations ».
            model.update(\.life) { $0 = LifeState() }
            model.update(\.profile) { profile in
                profile = UserProfile()
                profile.migrated = true
                profile.interests = Interest.allCases.filter { topic != nil && $0.topics.first == topic }
            }
            // A new person has arranged nothing in « Mon Quotidien »: an earlier test that moved, resized or removed
            // cards would otherwise leave its order to this first launch (run 449: Nutrition was found last).
            model.updateSettings {
                $0.dailyOrder = []
                $0.dailyWide = [:]
                $0.dailyHidden = []
                $0.dailyAdded = []
            }
        }
        switch screen {
        case "onboarding": return .onboarding
        case "home-info": router.tab = .home
        case "setups", "setups-free":
            router.tab = .explore
            // Pushed once the Store tab is on screen: switching tab and pushing in the same
            // instant leaves the tab bar on the Store with the previous page still shown.
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(900))
                router.storePath = [.setups]
            }
        case "home", "home-habits-wide", "home-free":
            router.tab = .home
            // `home-habits-wide`: the Habits card across the whole width (a row of days a habit). `home` puts it back
            // to its own size, so the tests after the one that widened it see Home as before.
            model.updateSettings { settings in
                settings.dailyCardPages = [:]
                settings.dailyWide["habits"] = screen == "home-habits-wide" ? true : nil
            }
        case "home-pages":
            // « Mon Quotidien » with every card swiped to its second view.
            router.tab = .home
            model.updateSettings { settings in
                for card in ["nutrition", "workout", "steps"] { settings.dailyCardPages[card] = 1 }
            }
        case "spaces-lock":
            router.tab = .spaces
            router.showsLockScreenCreator = true
        case "explore": router.tab = .explore
        case "editor": router.openEditor(TemplateCatalog.design("countdown-holidays"), isNew: true)
        case "mywidgets": router.tab = .mine
        case "paywall": router.isPaywallPresented = true
        // The paywall opened for what was touched: a widget with a Premium style, the months before.
        case "paywall-widget": router.showPaywall(.designs([TemplateCatalog.design("focus-futuristic")]))
        case "paywall-history": router.showPaywall(.financesHistory)
        case "reminders": router.content = .reminders
        case "settings", "profile": router.isProfilePresented = true
        case "icons": router.isIconPickerPresented = true
        case "content": router.content = .money
        case "spaces": router.tab = .spaces
        case "store": router.tab = .explore
        case "editor-v2": router.openEditor(TemplateCatalog.design("calories-glass"), isNew: true)
        case "scan-frame":
            // The barcode scanner with a plain camera area, over « Ajouter un aliment » and the Nutrition
            // mini-app (ScanFrameScreenshotStage, shown by RootView).
            router.tab = .home
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(700))
                router.openApp(.nutrition)
            }
            return .gallery(screen)
        case "scan-recap", "scan-recap-photo":
            // The recap of a scan before anything is logged (ScanRecapView, over Home): `scan-recap` a product
            // read from its barcode (« Vérifié »), `scan-recap-photo` a dish guessed from a photo (« Estimation »).
            router.tab = .home
            return .gallery(screen)
        case "app-planning-import-pick", "app-planning-import-reading", "app-planning-import-review":
            // « Importer mon horaire » on its first step (choose a photo or a PDF), held on its reading step, or on its
            // check step with the demo timetable (ScheduleImportView, shown alone by WidgetGalleryView): the photo
            // picker cannot be driven by a test.
            router.tab = .home
            return .gallery(screen)
        case "nutrition-plan":
            // The weight goal recap (WeightPlanSummaryView, chantier 15): lose 6 kg, the calculation not yet
            // accepted. The demo person is back to the sample profile at the next capture (see above).
            router.tab = .home
            model.update(\.profile) { $0.nutritionAim = .lose }
            model.setWeightPlan(targetKg: 72)
            return .gallery(screen)
        case "export":
            // The pieces of the ad films written as PNG files (AdExport, Documents/ad_export.txt).
            router.tab = .home
            Task { @MainActor in await AdExport.run() }
        default:
            // A demo screen added for an ad by the workshop of the marketing HQ (`AdScreens`), shown alone.
            if screen.hasPrefix(AdScreens.prefix) {
                router.tab = .home
                return .gallery(screen)
            }
            if screen.hasPrefix("gallery") || screen.hasPrefix("marketing") { return .gallery(screen) }
            // Steps of the first launch (the flow picks the step itself, see `OnboardingView`).
            if screen.hasPrefix("onboarding-") { return .onboarding }
            if screen == "scan-food" { router.handle(.scanFood, model: model) }
            // Ads (« Last shopping weekend », 2026-12-07): « Nouvelle dépense » over Home, as the « Dépense rapide » widget
            // opens it, with `-screenshotExpenseAmount 38` typed in (QuickAddExpenseSheet.demoAmount).
            if screen == "add-expense" {
                router.tab = .home
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(700))
                    router.handle(.addExpense, model: model)
                }
            }
            // Ads (« Run a small shop? », 2026-12-07): the Business mini-app with « Vente » open (BusinessAppView.showsDemoSale),
            // `-screenshotSaleAmount 48` typed in (SaleEditor.demoAmount).
            if screen == "add-sale" {
                router.tab = .home
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(700))
                    router.openApp(.business)
                }
            }
            // `tutorial-store`: the tutorial open on one of its steps (it shows its tab itself).
            if screen.hasPrefix("tutorial-"), let step = TutorialStep(rawValue: String(screen.dropFirst(9))) {
                router.tutorialStep = step
            }
            if screen.hasPrefix("space-"), let space = Space(rawValue: String(screen.dropFirst(6))) {
                router.openSpace(space)
            }
            if screen.hasPrefix("creator-"), let space = Space(rawValue: String(screen.dropFirst(8))) {
                router.tab = .spaces
                router.requestedCreator = space
            }
            if screen == "mywidgets-fusion" {
                router.tab = .mine
                router.startsFusion = true
            }
            if screen == "mywidgets-select" {
                router.tab = .mine
                router.startsSelection = true
            }
            // A mini-app on Home, and one of its pages: app-nutrition, app-nutrition-history…
            if screen.hasPrefix("app-") {
                let parts = screen.dropFirst(4).split(separator: "-").map(String.init)
                // Études is its own mini-app: app-studies opens it (once, nothing pushed on it), app-studies-<page> one of its pages.
                if let app = parts.first.flatMap(MiniApp.init(rawValue:)) {
                    let name = "\(app.rawValue)-\(parts.dropFirst().first ?? "")"
                    // Travel is captured during the trip, the richest moment of the mini-app.
                    if app == .travel { model.update(\.travel) { $0 = SampleData.travel(now: Date(), ongoing: true) } }
                    let tripID = model.travel.trips.first?.id
                    let page: MiniAppPage? = switch name {
                    case "nutrition-meal": .nutritionMeal(.breakfast, Date())
                    case "nutrition-history": .nutritionHistory
                    case "nutrition-ideas": .nutritionIdeas
                    case "nutrition-nutrients": .nutritionNutrients(Date())
                    case "nutrition-saved": .nutritionSavedMeals
                    case "fitness-session": .fitnessSession
                    case "fitness-program": .fitnessProgram
                    case "fitness-library": .fitnessLibrary
                    case "fitness-exercise": .fitnessExercise(parts.count > 2 ? parts.dropFirst(2).joined(separator: "-") : "bench-press")
                    case "fitness-history": .fitnessHistory
                    case "fitness-progress": parts.count > 2 ? MiniAppPage.fitnessProgressCategory(parts[2]) : MiniAppPage.fitnessProgress
                    case "fitness-activity": .fitnessActivity
                    case "planning-tasks": .planningTasks
                    case "planning-week": .planningWeek
                    case "planning-month": .planningMonth
                    case "planning-projects": .planningProjects
                    case "planning-habits": .planningHabits
                    case "planning-focus": .planningFocus
                    case "studies-timetable": .studiesTimetable
                    case "studies-courses": .studiesCourses
                    case "studies-course": model.student.courses.first.map { .studiesCourse($0.id) }
                    case "studies-exams": .studiesExams
                    case "studies-assignments": .studiesAssignments
                    case "studies-grades": .studiesGrades
                    case "studies-revision": .studiesRevision
                    case "finances-transactions": .financesTransactions
                    case "finances-categories": .financesCategories
                    case "finances-bills": .financesBills
                    case "finances-savings": .financesSavings
                    case "finances-investments": .financesInvestments
                    case "finances-companies": .financesCompanies
                    case "finances-trends": .financesTrends
                    case "finances-month": .financesMonth
                    case "business-sales": .businessSales
                    case "business-results": .businessResults
                    case "business-recurring": .businessRecurring
                    case "business-metrics": .businessMetrics
                    case "travel-program": tripID.map { .travelProgram($0) }
                    case "travel-budget": tripID.map { .travelBudget($0) }
                    case "travel-checklist": tripID.map { .travelChecklist($0) }
                    case "car-fuel": .carFuel
                    case "car-mileage": .carMileage
                    case "car-maintenance": .carMaintenance
                    case "car-deadlines": .carDeadlines
                    case "car-costs": .carCosts
                    default: nil
                    }
                    // A workout under way, two sets done, for the session page.
                    if name == "fitness-session", let routine = model.fitness.routines.first {
                        model.update(\.fitness) { state in
                            state.startSession(routine, at: Date().addingTimeInterval(-600))
                            state.completeNextSet(at: Date().addingTimeInterval(-400))
                            state.completeNextSet(at: Date().addingTimeInterval(-60))
                        }
                    }
                    router.tab = .home
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(700))
                        router.openApp(app, page: page)
                    }
                }
            }
            // The discovery tour of a mini-app, shown on its first screen (tour-nutrition, tour-fitness…): the only capture
            // that sees a tour (`MiniAppTourController.begin`).
            if screen.hasPrefix("tour-"), let app = MiniApp(rawValue: String(screen.dropFirst(5))) {
                router.tab = .home
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(700))
                    router.openApp(app)
                }
            }
            // « Mes informations » and one of its areas, pushed on Home.
            if screen == "info" || screen.hasPrefix("info-") {
                router.tab = .home
                let area = InfoArea(rawValue: String(screen.dropFirst(5)))
                Task { @MainActor in
                    try? await Task.sleep(for: .milliseconds(700))
                    router.homePath = area.map { [.info, .infoArea($0)] } ?? [.info]
                }
            }
            // Home as a new person sees it: interests chosen, nothing entered yet.
            if screen.hasSuffix("-fresh") {
                model.update(\.profile) { profile in
                    profile = UserProfile()
                    profile.migrated = true
                    profile.interests = [.nutrition, .sport, .budget]
                }
                model.update(\.nutrition) { $0 = NutritionState() }
                model.update(\.fitness) { $0 = FitnessState() }
                model.update(\.budget) { $0 = BudgetState() }
                model.update(\.student) { $0 = StudentState() }
                model.update(\.productivity) { $0 = ProductivityState() }
                model.update(\.travel) { $0 = TravelState() }
                model.update(\.car) { $0 = CarState() }
                // No birthday either: it would give an age and lock the age field of « Mes informations ».
                model.update(\.life) { $0 = LifeState() }
                model.updateContent { $0 = ContentState() }
                if screen == "home-fresh" { router.tab = .home }
                if screen == "editor-fresh" { router.openEditor(TemplateCatalog.design("calories-glass"), isNew: true) }
            }
            // The Widget Studio, open on one of its sections, on a widget with lines, parts and a chart.
            if screen == "studio-multi" {
                // Several widgets made together, opened in the Studio as a creation does.
                let designs = [WidgetKind.caloriesLeft, .macros, .proteinLeft].map { kind in
                    WidgetDesign(kind: kind, themeID: .modern, accentHex: "2F8F7A", format: .small)
                }
                router.editor = EditorRequest(designs: designs, isNew: true, section: "colors")
            } else if screen.hasPrefix("studio-") {
                let section = String(screen.dropFirst(7))
                // « studio-note »: a widget without a chart; « studio-main-… »: the colors with a main color picked.
                // Ads: the Studio on another widget, size, style and accent (-screenshotStudioKind timetable
                // -screenshotStudioFormat large -screenshotStudioTheme dark -screenshotStudioAccent 3FC8E0).
                let defaults = UserDefaults.standard
                let kind: WidgetKind = defaults.string(forKey: "screenshotStudioKind").flatMap { WidgetKind(rawValue: $0) }
                    ?? (section == "chart" ? .nutritionWeek : (section == "note" ? .note : (section == "free" ? .savingsGoal : .macros)))
                var design = WidgetDesign(kind: kind, themeID: .modern, accentHex: "2F8F7A", format: .medium)
                if let raw = defaults.string(forKey: "screenshotStudioFormat"), let format = WidgetFormat(rawValue: raw) {
                    design.format = format
                }
                if let raw = defaults.string(forKey: "screenshotStudioTheme"), let theme = ThemeID(rawValue: raw) {
                    design.themeID = theme
                }
                if let accent = defaults.string(forKey: "screenshotStudioAccent") {
                    design.accentHex = accent
                }
                // Ads: the Studio on a style of the Style tab (-screenshotStudioLook ballet-rose), applied as the Studio applies it.
                if let id = defaults.string(forKey: "screenshotStudioLook"), let look = StyleCatalog.look(id) {
                    design = look.applied(to: design)
                }
                // Ads: the Studio on a combined widget (-screenshotStudioParts nextSet+trainingStreak).
                if let spec = defaults.string(forKey: "screenshotStudioParts"), let parts = ComboPart.adParts(spec) {
                    design.kind = parts[0].kind
                    design.options.parts = parts
                    design.format = ComboLayout.format(parts)
                }
                if section.hasPrefix("main-") {
                    let theme = ThemeID(rawValue: String(section.dropFirst(5))) ?? .neon
                    design.themeID = theme
                    design = design.recolored(to: "3366FF")
                }
                if section.hasPrefix("palette-") {
                    design = ColorPalette.palette(String(section.dropFirst(8)))?.applied(to: design) ?? design
                }
                if section == "myStyles" {
                    for saved in model.savedStyles { model.deleteStyle(saved.id) }
                    var looks = design
                    looks = StylePreset.preset("ocean")?.applied(to: looks) ?? looks
                    model.saveStyle(named: "Océan du matin", from: looks)
                    model.saveStyle(named: "Mon thème", from: StylePreset.preset("midnight")?.applied(to: design) ?? design)
                }
                let opened = section.hasPrefix("main-") || section.hasPrefix("palette-") ? "colors" : section
                // « studio-free »: a widget already saved, since the free plan has no room left for a new one.
                router.openEditor(design, isNew: section != "free", section: opened)
            }
            if screen.hasPrefix("pack-") {
                router.tab = .explore
                let id = String(String(screen.dropFirst(5)).split(separator: "-").first ?? "")
                router.startsPackSetup = screen.contains("-setup")
                router.openedPackID = id
            }
            if screen.hasPrefix("store-") {
                router.tab = .explore
                let name = String(screen.dropFirst(6))
                let page: StorePage? = switch name {
                case "combos": .combos
                case "packs": .packs
                case "collections": .collections
                // "store-icons", "store-wallpapers"…: the page a shortcut of the Store opens.
                case _ where ExploreView.StoreAisle(rawValue: name) != nil: .aisle(name)
                default: name.hasPrefix("collection-") ? .collection(String(name.dropFirst(11))) : nil
                }
                if name.hasPrefix("category-") {
                    router.exploreCategory = WidgetCategory(rawValue: String(name.dropFirst(9)))
                }
                if let page {
                    // Pushed once the Store tab is on screen (see "setups").
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(900))
                        router.storePath = [page]
                    }
                }
            }
            if screen.hasPrefix("setup-") {
                router.tab = .explore
                router.openedSetupID = String(screen.dropFirst(6))
            }
        }
        return .none
    }

    @MainActor
    private static func seed(_ model: AppModel) {
        guard model.designs.isEmpty else { return }
        model.updateSettings {
            $0.hasCompletedOnboarding = true
        }
        for id in ["progress-year", "tasks-minimal", "upnext-elegant", "habits-dark", "countdown-holidays", "money-net"] {
            model.save(TemplateCatalog.design(id))
        }
        // Widgets made in a space at each size, and merged ones.
        var mediumMeals = TemplateCatalog.template(for: .mealsToday)?.makeDesign() ?? WidgetDesign(kind: .mealsToday)
        mediumMeals.format = .medium
        model.save(mediumMeals)
        if let merged = Fusion.merge([WidgetDesign(kind: .caloriesLeft, themeID: .aurora, format: .small), WidgetDesign(kind: .macros, format: .small)]) {
            model.save(merged)
        }
        let dashboard = [WidgetKind.nextSet, .trainingStreak, .personalRecords, .caloriesBurned].map { WidgetDesign(kind: $0, themeID: .dark, accentHex: "FF6B57", format: .small) }
        if let merged = Fusion.merge(dashboard) { model.save(merged) }
        restoreDemoData(model)
    }

    /// The demo person's data in every space, and « Mes informations » filled in as after the first launch.
    @MainActor
    private static func restoreDemoData(_ model: AppModel) {
        let sample = SampleData.content(now: Date())
        let money = SamplePayload.make(for: .moneyFlow).content.money
        model.updateContent {
            $0.tasks = sample.tasks
            $0.habits = sample.habits
            $0.hydration = sample.hydration
            $0.money = money
        }
        let data = SampleData.domains(now: Date())
        // « Mes informations » filled in, as after the first launch.
        model.update(\.profile) { $0 = .sample }
        model.update(\.nutrition) { $0 = data.nutrition }
        model.update(\.fitness) { $0 = data.fitness }
        model.update(\.budget) { $0 = data.budget }
        model.update(\.business) { $0 = data.business }
        model.update(\.portfolio) { $0 = data.portfolio }
        model.update(\.student) { $0 = data.student }
        model.update(\.travel) { $0 = data.travel }
        model.update(\.car) { $0 = data.car }
        model.update(\.productivity) { $0 = data.productivity }
        model.update(\.life) { $0 = data.life }
        model.update(\.following) { $0 = data.following }
    }
}

/// Every Home Screen setup, one page of each (gallery-setups-home or gallery-setups-lock), for visual QA.
struct SetupGalleryView: View {
    let mode: String

    var body: some View {
        let page: SetupPage = mode.hasSuffix("lock") ? .lock : .home
        GeometryReader { geo in
            let spacing: CGFloat = 6
            let width = (geo.size.width - 12 - spacing * 3) / 4
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(width), spacing: spacing), count: 4), spacing: spacing) {
                ForEach(HomeSetupCatalog.all) { setup in
                    SetupScreenshot(setup: setup, page: page)
                }
            }
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(Color.black.ignoresSafeArea())
    }
}

/// Every widget kind rendered at one size, page by page, used for visual QA in test builds.
/// Mode: gallery-<small|medium|large|lock>[-<page>].
struct WidgetGalleryView: View {
    let mode: String

    private var parts: [String] { mode.split(separator: "-").map(String.init) }

    private var family: WidgetFamily {
        switch parts[safe: 1] ?? "small" {
        case "medium": .systemMedium
        case "large": .systemLarge
        case "lock": .accessoryRectangular
        case "circular": .accessoryCircular
        default: .systemSmall
        }
    }

    private var page: Int { max(1, Int(parts[safe: 2] ?? "1") ?? 1) }

    private var pageSize: Int {
        switch family {
        case .systemSmall: 18
        case .systemMedium: 14
        case .systemLarge: 9
        case .accessoryCircular: 30
        default: 22
        }
    }

    private var themes: [ThemeID] { [.minimal, .dark, .aurora, .retro, .elegant, .glass] }

    private var columns: Int {
        switch family {
        case .systemSmall, .systemLarge: 3
        case .accessoryCircular: 5
        default: 2
        }
    }

    @ViewBuilder
    var body: some View {
        // The screens of the ad kit that are not in a mini-app's page list (see `NutritionScreenshotStage`).
        if mode == "scan-recap" || mode == "scan-recap-photo" || mode == "nutrition-plan" {
            NutritionScreenshotStage(mode: mode)
        } else if mode == "app-planning-import-pick" {
            ScheduleImportView()
        } else if mode == "app-planning-import-reading" || mode == "app-planning-import-review" {
            ScheduleImportView(demoReading: mode == "app-planning-import-reading")
        } else if mode.hasPrefix(AdScreens.prefix) {
            AdScreens.view(named: mode)
        } else {
            grid
        }
    }

    private var grid: some View {
        GeometryReader { geo in
            let spacing: CGFloat = 8
            let width = (geo.size.width - 16 - spacing * CGFloat(columns - 1)) / CGFloat(columns)
            LazyVGrid(columns: Array(repeating: GridItem(.fixed(width), spacing: spacing), count: columns), spacing: spacing) {
                ForEach(Array(pageKinds.enumerated()), id: \.offset) { pair in
                    let kind = pair.element
                    let index = (page - 1) * pageSize + pair.offset
                    WidgetPreview(
                        design: WidgetDesign(kind: kind, themeID: themes[index % themes.count], accentHex: Palette.freeAccents[index % Palette.freeAccents.count].hex),
                        family: family,
                        payload: SamplePayload.make(for: kind),
                        width: width
                    )
                }
            }
            .padding(8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        }
        .background(family.isAccessory ? AnyShapeStyle(Color(hex: "1F2A44")) : AnyShapeStyle(.screenFill))
    }

    private var kinds: [WidgetKind] {
        WidgetKind.offered.filter { $0.families.contains(family) }
    }

    private var pageKinds: [WidgetKind] {
        let start = (page - 1) * pageSize
        guard start < kinds.count else { return [] }
        return Array(kinds[start..<min(kinds.count, start + pageSize)])
    }
}

/// `-screenshotScreen scan-recap | scan-recap-photo | nutrition-plan`: a screen of the Nutrition scan or of the
/// weight goal shown alone (shown by RootView as the gallery screens are), with demo foods from the food table.
struct NutritionScreenshotStage: View {
    let mode: String
    @State private var recap: ScanRecap

    init(mode: String) {
        self.mode = mode
        _recap = State(initialValue: Self.demoRecap(photo: mode == "scan-recap-photo"))
    }

    var body: some View {
        NavigationStack {
            Group {
                if mode == "nutrition-plan" {
                    ScrollView {
                        WeightPlanSummaryView()
                            .padding(20)
                    }
                    .cristalScreen()
                } else {
                    ScanRecapView(recap: $recap, source: mode == "scan-recap-photo" ? .photo : .barcode, onDone: {})
                }
            }
            .navigationTitle(mode == "nutrition-plan" ? tr("Ton objectif de poids") : tr("Récapitulatif"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Annuler")) {}
                }
            }
        }
    }

    /// A breakfast read from barcodes (values of the table, « Vérifié »), or a dish guessed from a photo: the roast chicken
    /// thigh on rice with eggplant and a tomato-cucumber salad of the Nutrition ad (Pexels 34453034, 2026-11-20).
    static func demoRecap(photo: Bool) -> ScanRecap {
        if photo {
            // `-screenshotScanFood apple:180` (launch film, 2026-12-29): these foods of the table instead of the dish below.
            if let text = UserDefaults.standard.string(forKey: "screenshotScanFood"), let items = AdMeals.items(text) {
                return ScanRecap(proposals: items.map { item in
                    MealProposal(food: item.food, grams: item.grams, confidence: 0.94, label: item.food.id.replacingOccurrences(of: "builtin.", with: ""))
                })
            }
            var proposals: [MealProposal] = []
            for (id, grams, confidence) in [("chickenthigh", 180.0, 0.94), ("rice", 180.0, 0.91), ("eggplant", 60.0, 0.87), ("tomato", 90.0, 0.89), ("cucumber", 70.0, 0.86)] {
                // The ids of the table are « builtin.<id> » (a bare id finds nothing: the recap was empty).
                if let food = FoodDatabase.item("builtin.\(id)") {
                    proposals.append(MealProposal(food: food, grams: grams, confidence: confidence, label: id))
                }
            }
            return ScanRecap(proposals: proposals)
        }
        var recap = ScanRecap()
        for id in ["greekyogurt", "oats", "blueberries"] {
            if let food = FoodDatabase.item("builtin.\(id)") { _ = recap.add(food) }
        }
        return recap
    }
}
#endif

extension View {
    /// Test builds: `-screenshotScroll center|bottom` opens long screens scrolled, for review captures.
    @ViewBuilder
    func screenshotScroll() -> some View {
        #if DEBUG
        switch UserDefaults.standard.string(forKey: "screenshotScroll") {
        case "center": defaultScrollAnchor(.center)
        case "bottom": defaultScrollAnchor(.bottom)
        case let value?:
            // A fraction of the page, for long pages shot in several slices ("0.3").
            if let fraction = Double(value) { defaultScrollAnchor(UnitPoint(x: 0, y: fraction)) } else { self }
        default: self
        }
        #else
        self
        #endif
    }
}

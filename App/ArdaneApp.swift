import StoreKit
import SwiftUI
import UIKit
import WidgetKit

@main
struct ArdaneApp: App {
    @UIApplicationDelegateAdaptor(ArdaneAppDelegate.self) private var appDelegate
    @State private var quickActions = QuickActions.shared
    @State private var openRequests = AppOpenRequests.shared
    @State private var model = AppModel()
    @State private var router = Router()
    @State private var premium = PremiumStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // A Stripe key left in the keychain by an earlier installation goes with the rest of the data.
        SecretStore.forgetIfFreshInstall(hasSavedData: SharedStore.shared.hasSavedData)
        // The encouragements show as a banner while the app is open too.
        NotificationPresenter.install()
        // A workout or food button accepted outside the app's screens (its intent runs here): a light
        // tap, once, only while the app is on screen. iOS plays no haptic for an app in the background.
        ButtonFeedback.play = {
            DispatchQueue.main.async {
                guard ButtonFeedback.shouldPlay(accepted: true, appIsActive: UIApplication.shared.applicationState == .active) else { return }
                Haptics.tap()
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .environment(router)
                .environment(premium)
                .onAppear {
                    premium.start(model: model)
                    QuickActions.install()
                }
                // A long press on the icon, then « Changer d'icône »: straight to the icons.
                .onChange(of: quickActions.pending, initial: true) { _, action in
                    guard action == QuickActions.changeIcon else { return }
                    quickActions.pending = nil
                    router.isIconPickerPresented = true
                }
                .onOpenURL { url in
                    if let link = DeepLink(url: url) {
                        router.handle(link, model: model)
                    }
                }
                // The « Scanner un aliment » control (iOS 18): its intent runs in the app and asks for the scanner.
                .onChange(of: openRequests.pending, initial: true) { _, link in
                    guard let link else { return }
                    openRequests.pending = nil
                    router.handle(link, model: model)
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        // The iPhone is unlocked: older files become readable on the Lock Screen too.
                        Task.detached(priority: .utility) { SharedStore.shared.relaxFileProtection() }
                        // Kept on the first activation too: when iOS started the app in the background before the first
                        // unlock, `AppModel.init` could not read the protected files, and saving that empty state would
                        // replace the person's data.
                        model.reloadFromDisk()
                        model.countOpen()
                        // Mon Quotidien's steps: read again on each return (the card's `.task` only runs once).
                        Task { await StepCounter.shared.refresh() }
                        #if DEBUG
                        if !ScreenshotMode.isActive { ReviewPrompt.recordOpen() }
                        #else
                        ReviewPrompt.recordOpen()
                        #endif
                        // A set validated from the Lock Screen while the app was closed.
                        Task { await WorkoutLiveActivity.sync(model.fitness) }
                        RestChime.shared.follow(model.fitness)
                        // The exercise names (900 exercises, 7 languages) are indexed away from the screen.
                        Task.detached(priority: .utility) { ExerciseMatcher.warmUp() }
                        // The Store's catalogs (504 styles, 50 Home Screens, dressed packs) built before it is opened.
                        Task.detached(priority: .utility) { StoreWarmUp.run() }
                        // A study timer stopped or cancelled from the Lock Screen while the app was closed.
                        Task { await StudyLiveActivity.sync(model.student) }
                        Task { await premium.refreshEntitlements() }
                        // Premium: the purchases of the Wallet cards since the last opening (FinanceKit, where Apple allows it).
                        Task { await WalletImport.sync(model: model) }
                        Task { await model.refreshInsights() }
                        // A new day, or something done from a widget: the reminders follow.
                        model.syncReminders()
                    } else if phase == .background {
                        RestChime.shared.disarm()
                        WidgetCenter.shared.reloadAllTimelines()
                    }
                }
        }
    }
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.requestReview) private var requestReview
    @State private var showsLaunch = true
    /// The app grows into place as the launch mark lifts away.
    @State private var revealed = false
    @State private var showsOnboarding = false
    @State private var showsStylePicker = false
    /// Installs from before « Mes informations »: the questions about the user, once.
    @State private var showsPersonalization = false
    @State private var galleryMode: String?
    /// The welcome offer: at the end of the first tour (PDG, 2026-12-29; before, at the end of the questions), then once
    /// more three days later (`WelcomeOfferReturn`).
    @State private var showsWelcomeOffer = false

    var body: some View {
        @Bindable var router = router
        ZStack {
            MainTabView()
                // Until the first tour is over, the person hasn't met Premium: its signs stay out of what the tour shows.
                .environment(\.showsPremiumSigns, model.settings.hasSeenTutorial)
                .scaleEffect(revealed ? 1 : 0.94)
                .opacity(revealed ? 1 : 0)
                .sheet(item: $router.editor) { request in
                    EditorView(request: request)
                }
                .sheet(item: $router.photoQuoteDraft) { draft in
                    PhotoQuoteEditor(draft: draft)
                }
                .sheet(isPresented: $router.isPaywallPresented, onDismiss: { router.paywallContext = nil }) {
                    PaywallView(context: router.paywallContext)
                }
                .sheet(item: $router.content) { screen in
                    ContentScreenView(screen: screen)
                }
                .sheet(isPresented: $router.isFoodScanPresented) {
                    // From a Nutrition widget: straight to the camera, with the search as the fallback.
                    FoodSearchView(startsWithScanner: true)
                }
                .sheet(isPresented: $router.isAddExpensePresented) {
                    QuickAddExpenseSheet()
                        .presentationDetents([.medium])
                }
                .sheet(isPresented: $router.isAddGuidePresented) {
                    AddToHomeScreenGuide(designName: router.lastSavedName, designID: router.lastSavedID)
                }
                .sheet(isPresented: $router.isProfilePresented) {
                    ProfileView()
                        .appStyle(model.settings, isPremium: model.isPremium)
                }
                .sheet(isPresented: $router.isIconPickerPresented) {
                    NavigationStack {
                        AppIconPicker()
                            .toolbar {
                                ToolbarItem(placement: .confirmationAction) {
                                    Button(tr("OK")) { router.isIconPickerPresented = false }
                                }
                            }
                    }
                    .appStyle(model.settings, isPremium: model.isPremium)
                }
                .fullScreenCover(isPresented: $showsOnboarding) {
                    OnboardingView {
                        model.completeOnboarding()
                        showsOnboarding = false
                        // Then the tour of the app, once the questions have slid away.
                        startTutorialIfNeeded(after: 0.75)
                    }
                    .appStyle(model.settings, isPremium: model.isPremium)
                }
                .fullScreenCover(isPresented: $showsPersonalization) {
                    OnboardingView(personalizationOnly: true) {
                        model.updateSettings { $0.hasCompletedProfileSetup = true }
                        showsPersonalization = false
                    }
                    .appStyle(model.settings, isPremium: model.isPremium)
                }
                // Installs from before the styles existed: the style picker alone, once.
                .fullScreenCover(isPresented: $showsStylePicker) {
                    OnboardingView(styleOnly: true) {
                        model.updateSettings { $0.hasChosenStyle = true }
                        showsStylePicker = false
                    }
                    .appStyle(model.settings, isPremium: model.isPremium)
                }

            #if DEBUG
            if let galleryMode {
                Group {
                    if galleryMode.hasPrefix("marketing") {
                        MarketingView(scene: galleryMode)
                    } else if galleryMode.hasPrefix("gallery-setups") {
                        SetupGalleryView(mode: galleryMode)
                    } else if galleryMode.hasPrefix("gallery-demos") {
                        DemoGalleryView(mode: galleryMode)
                    } else if ["gallery-styles", "gallery-presets", "gallery-layouts", "gallery-charts", "gallery-looks", "gallery-palettes", "gallery-recolor"].contains(where: galleryMode.hasPrefix) {
                        StudioGalleryView(mode: galleryMode)
                    } else if galleryMode == "scan-frame" {
                        ScanFrameScreenshotStage()
                    } else {
                        WidgetGalleryView(mode: galleryMode)
                    }
                }
                .zIndex(2)
            }
            #endif

            if let step = router.tutorialStep {
                TutorialOverlay(step: step) {
                    guard !model.isPremium else { return }
                    WelcomeOfferReturn.isPending = true
                    showsWelcomeOffer = true
                }
                    .transition(.opacity)
                    .zIndex(2.5)
            }

            if let flight = router.saveFlight {
                SaveFlightOverlay(flight: flight) {
                    router.saveFlight = nil
                    // The guide comes once the widget has landed in « Mes widgets » (the first three saves only).
                    if router.showsAddGuideAfterEditor {
                        router.showsAddGuideAfterEditor = false
                        router.isAddGuidePresented = true
                    }
                }
                    .id(flight.id)
                    .zIndex(3)
            }

            if showsLaunch {
                LaunchView()
                    .transition(.asymmetric(insertion: .identity, removal: .opacity.combined(with: .scale(scale: 1.15))))
                    .zIndex(1)
            }
        }
        .appStyle(model.settings, isPremium: model.isPremium)
        .onChange(of: model.settings.hasCompletedOnboarding) { _, done in
            if !done && !showsLaunch { showsOnboarding = true }
        }
        .task {
            #if DEBUG
            if ScreenshotMode.isActive {
                // `-screenshotScreen launch` keeps the launch mark on screen.
                showsLaunch = ScreenshotMode.screen == "launch"
                revealed = true
                switch ScreenshotMode.apply(model: model, router: router) {
                case .onboarding: showsOnboarding = true
                case let .gallery(mode): galleryMode = mode
                case .none: break
                }
                return
            }
            #endif
            try? await Task.sleep(for: .milliseconds(1_150))
            withAnimation(.spring(response: 0.6, dampingFraction: 0.86)) {
                showsLaunch = false
                revealed = true
            }
            if !model.settings.hasCompletedOnboarding {
                showsOnboarding = true
            } else if !model.settings.hasChosenStyle {
                showsStylePicker = true
            } else if !model.settings.hasCompletedProfileSetup {
                showsPersonalization = true
            } else if !model.isPremium && model.settings.hasSeenTutorial && (WelcomeOfferReturn.isPending || WelcomeOfferReturn.takeIfDue()) {
                showsWelcomeOffer = true
            } else {
                // Left during the tour: it starts again, until it is finished or skipped.
                startTutorialIfNeeded(after: 0.3)
            }
        }
        .fullScreenCover(isPresented: $showsWelcomeOffer) {
            OnboardingOffer {
                WelcomeOfferReturn.isPending = false
                showsWelcomeOffer = false
            }
                .appStyle(model.settings, isPremium: model.isPremium)
        }
        .animation(.easeInOut(duration: 0.25), value: router.tutorialStep == nil)
        // A good moment (a workout finished, a goal reached, a widget made): perhaps a rating.
        .onChange(of: model.goodMoments) { _, _ in
            #if DEBUG
            if ScreenshotMode.isActive { return }
            #endif
            ReviewPrompt.noteGoodMoment()
            Task { await askForReviewAfterGoodMoment() }
        }
    }

    /// Right after a good moment, never at the opening, and only if `ReviewPrompt` agrees (enough use,
    /// a real positive experience, spaced attempts, not opted out), when the screen is calm (nothing
    /// sliding, no tour, no form, no workout under way). It waits a little for a sheet to close, then
    /// lets the moment go. The attempt is saved BEFORE the single system call.
    private func askForReviewAfterGoodMoment() async {
        guard ReviewPrompt.isWorthWaitingFor(settings: model.settings) else { return }
        for _ in 0..<12 {
            try? await Task.sleep(for: .seconds(1.5))
            guard ReviewPrompt.isWorthWaitingFor(settings: model.settings) else { return }
            if isCalmForReview {
                guard ReviewPrompt.claimRequest(settings: model.settings) else { return }
                requestReview()
                return
            }
        }
    }

    private var isCalmForReview: Bool {
        router.editor == nil && !router.isPaywallPresented && !router.isAddGuidePresented && router.saveFlight == nil
            && router.tutorialStep == nil && router.content == nil && !router.isFoodScanPresented && !router.isAddExpensePresented
            && !showsOnboarding && !showsPersonalization && !showsStylePicker && !showsLaunch && !showsWelcomeOffer
            && (model.fitness.active.map { $0.isFinished } ?? true)
    }

    private func startTutorialIfNeeded(after delay: Double) {
        guard !model.settings.hasSeenTutorial else { return }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(delay))
            if router.tutorialStep == nil { router.startTutorial() }
        }
    }
}

struct MainTabView: View {
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        // Styles repaint in place (see `AppFill`): no tab is ever rebuilt.
        TabView(selection: $router.tab) {
            HomeView()
                .pageEntrance(.home)
                .tabItem { Label(tr("Accueil"), systemImage: "square.grid.2x2") }
                .tag(Router.Tab.home)
            CreateView()
                .pageEntrance(.spaces)
                .tabItem { Label(tr("Créer"), systemImage: "plus.square.on.square") }
                .tag(Router.Tab.spaces)
            ExploreView()
                .pageEntrance(.explore)
                .tabItem { Label(tr("Store"), systemImage: "bag") }
                .tag(Router.Tab.explore)
            MyWidgetsView()
                .pageEntrance(.mine)
                .tabItem { Label(tr("Mes widgets"), systemImage: "rectangle.stack") }
                .tag(Router.Tab.mine)
        }
    }
}

/// Sheets for the data behind widgets (tasks, habits, money, calendar access).
struct ContentScreenView: View {
    let screen: ContentScreen
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Group {
                switch screen {
                case .tasks: TasksView()
                case .habits: HabitsView()
                case .money: MoneyView()
                case .calendar: CalendarAccessView()
                case .reminders: SmartRemindersView()
                }
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("OK")) { dismiss() }
                }
            }
        }
    }
}

/// Opening a tab: its page fades in and rises into place. The page is hidden as it is left,
/// so it is ready to come back in without a flash.
struct PageEntrance: ViewModifier {
    let tab: Router.Tab
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var visible = true

    func body(content: Content) -> some View {
        content
            .opacity(visible ? 1 : 0)
            .offset(y: visible || reduceMotion ? 0 : 16)
            .scaleEffect(visible || reduceMotion ? 1 : 0.985, anchor: .top)
            .onChange(of: router.tab) { old, new in
                if old == tab && new != tab {
                    var transaction = Transaction()
                    transaction.disablesAnimations = true
                    withTransaction(transaction) { visible = false }
                } else if new == tab && old != tab {
                    withAnimation(.spring(response: 0.42, dampingFraction: 0.86)) { visible = true }
                }
            }
    }
}

extension View {
    func pageEntrance(_ tab: Router.Tab) -> some View {
        modifier(PageEntrance(tab: tab))
    }
}

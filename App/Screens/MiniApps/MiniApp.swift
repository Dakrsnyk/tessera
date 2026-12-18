import SwiftUI

/// The mini-apps reached from Home: each one is a whole part of Ardane (a dashboard, then its
/// sections), built on the same data as the widgets, « Mes informations » and the spaces of Créer.
enum MiniApp: String, CaseIterable, Identifiable, Hashable {
    case nutrition, fitness, planning, studies, finances, business, travel, car, photos
    var id: String { rawValue }

    /// The mini-apps of the app today: Auto was removed (PDG, 2026-11-25); its case stays only so old saved
    /// entries still read.
    static var offered: [MiniApp] { allCases.filter { $0 != .car } }

    var title: String {
        switch self {
        case .nutrition: tr("Nutrition")
        case .fitness: tr("Fitness")
        case .planning: tr("Planning")
        case .studies: tr("Études")
        case .finances: tr("Finances")
        case .business: tr("Business")
        case .travel: tr("Voyage")
        case .car: tr("Auto")
        case .photos: tr("Photos et citations")
        }
    }

    var symbol: String {
        switch self {
        case .nutrition: "fork.knife"
        case .fitness: "dumbbell.fill"
        case .planning: "calendar"
        case .studies: "graduationcap.fill"
        case .finances: "creditcard.fill"
        case .business: "briefcase.fill"
        case .travel: "airplane"
        case .car: "car.fill"
        case .photos: "photo.on.rectangle.angled"
        }
    }

    var colorHex: String {
        switch self {
        case .nutrition: "F08A24"
        case .fitness: "E5484D"
        case .planning: "3366FF"
        case .studies: "D6409F"
        case .finances: "2F8F7A"
        case .business: "8C6CFF"
        case .travel: "12A4B5"
        case .car: "6B7280"
        case .photos: "D9608B"
        }
    }

    var color: Color { Color(hex: colorHex) }

    /// The space of Créer holding the same data (its widgets are made there).
    var space: Space? {
        switch self {
        case .nutrition: .nutrition
        case .fitness: .fitness
        case .planning: .productivity
        case .studies: .student
        case .finances: .budget
        case .business: .business
        case .travel: .travel
        case .car: .car
        case .photos: nil
        }
    }

    /// Every mini-app is built; kept so a new one can open its space's data until it is.
    var isBuilt: Bool { true }

    init?(space: Space) {
        // The student space is the Études mini-app (`.studies`), the productivity space is Planning.
        guard let app = MiniApp.allCases.first(where: { $0.space == space }) else { return nil }
        self = app
    }
}

/// The detailed pages of the mini-apps (level 4), pushed on the Home stack so « back » always
/// returns where the person was.
enum MiniAppPage: Hashable {
    case nutritionDay(Date)
    case nutritionMeal(MealType, Date)
    case nutritionNutrients(Date)
    case nutritionIdeas
    case nutritionHistory
    case nutritionSavedMeals
    /// « Bilan » (calories, nutrients, weight) and « Ma bibliothèque » (favorites, saved meals, personal foods).
    case nutritionReview(Date)
    case nutritionLibrary
    case fitnessSession
    case fitnessProgram
    case fitnessLibrary
    case fitnessExercise(String)
    case fitnessHistory
    case fitnessSessionDetail(UUID)
    case fitnessProgress
    /// The exercises done in one category of the Progress page (`ExerciseCategory.rawValue`).
    case fitnessProgressCategory(String)
    case fitnessActivity
    case planningTasks
    case planningWeek
    case planningMonth
    case planningProjects
    case planningHabits
    case planningFocus
    /// The pages of the Études mini-app (`MiniApp.studies`): the timetable, the courses, homework, exams, the average and the cards.
    case studiesHome
    case studiesTimetable
    case studiesCourses
    case studiesCourse(UUID)
    case studiesExams
    case studiesAssignments
    case studiesGrades
    case studiesRevision
    case studiesDeadlines
    case studiesHistory
    case financesTransactions
    /// The account statement; `start`: where the balance counts from without a « Solde de départ ».
    case financesStatement(Date)
    case financesCategories
    case financesBills
    case financesSavings
    /// « Placements »: the portfolio with its charts (PDG, 2026-12-06).
    case financesInvestments
    /// « Sociétés cotées »: the followed companies, under Placements.
    case financesCompanies
    case financesTrends
    /// « Revenus et dépenses » of a month: where the balance comes from, spending by category, incomes.
    case financesMonth
    case businessSales
    case businessResults
    case businessRecurring
    case businessMetrics
    case travelProgram(UUID)
    case travelBudget(UUID)
    case travelChecklist(UUID)
    /// « Mes voyages »: the trips to come and the finished ones, each with its pages.
    case travelTrips
    case carFuel
    case carMileage
    case carMaintenance
    case carDeadlines
    case carCosts
}

/// A mini-app, or its space's data while it isn't built yet.
struct MiniAppView: View {
    let app: MiniApp
    @Environment(AppModel.self) private var model

    var body: some View {
        content
            .onAppear {
                // The tour decides first: it reads the opens BEFORE this one is counted (opened before = not a first time).
                MiniAppTourController.shared.begin(app.rawValue, priorOpens: MiniAppUsage.load()[app.rawValue] ?? 0,
                                                   hasData: MiniAppSummary.hasData(app, model))
                MiniAppUsage.record(app)
            }
    }

    @ViewBuilder
    private var content: some View {
        switch app {
        case .nutrition:
            NutritionAppView()
        case .fitness:
            FitnessAppView()
        case .planning:
            PlanningAppView()
        case .studies:
            StudiesAppView()
        case .finances:
            FinancesAppView()
        case .business:
            BusinessAppView()
        case .travel:
            TravelAppView()
        case .car:
            CarAppView()
        case .photos:
            PhotoQuotesAppView()
        }
    }
}

struct MiniAppPageView: View {
    let page: MiniAppPage

    var body: some View {
        switch page {
        case let .nutritionDay(day): NutritionAppView(day: day)
        case let .nutritionMeal(meal, day): NutritionMealPage(meal: meal, day: day)
        case let .nutritionNutrients(day): NutritionNutrientsPage(day: day)
        case .nutritionIdeas: NutritionIdeasPage()
        case .nutritionHistory: NutritionHistoryPage()
        case .nutritionSavedMeals: NutritionSavedMealsPage()
        case let .nutritionReview(day): NutritionReviewPage(day: day)
        case .nutritionLibrary: NutritionLibraryPage()
        case .fitnessSession: FitnessSessionPage()
        case .fitnessProgram: FitnessProgramPage()
        case .fitnessLibrary: ExerciseLibraryPage()
        case let .fitnessExercise(id):
            if let exercise = ExerciseLibrary.info(id) {
                ExerciseGate(exercise: exercise)
            } else {
                ContentUnavailableView(tr("Exercice introuvable"), systemImage: "dumbbell")
            }
        case .fitnessHistory: FitnessHistoryPage()
        case let .fitnessSessionDetail(id): FitnessSessionDetailPage(sessionID: id)
        case .fitnessProgress: FitnessProgressPage()
        case let .fitnessProgressCategory(raw): FitnessProgressCategoryPage(category: ExerciseCategory(rawValue: raw) ?? .other)
        case .fitnessActivity: FitnessActivityPage()
        case .planningTasks: PlanningTasksPage()
        case .planningWeek: PlanningWeekPage()
        case .planningMonth: PlanningMonthPage()
        case .planningProjects: PlanningProjectsPage()
        case .planningHabits: PlanningHabitsPage()
        case .planningFocus: PlanningFocusPage()
        case .studiesHome: StudiesAppView()
        case .studiesTimetable: StudiesTimetablePage()
        case .studiesCourses: StudiesCoursesPage()
        case let .studiesCourse(id): StudiesCoursePage(courseID: id)
        case .studiesExams: StudiesExamsPage()
        case .studiesAssignments: StudiesAssignmentsPage()
        case .studiesGrades: StudiesGradesPage()
        case .studiesRevision: StudiesRevisionPage()
        case .studiesDeadlines: StudiesDeadlinesPage()
        case .studiesHistory: StudiesHistoryPage()
        case .financesTransactions: FinancesTransactionsPage()
        case let .financesStatement(start): FinancesStatementPage(start: start)
        case .financesCategories: FinancesCategoriesPage()
        case .financesBills: FinancesBillsPage()
        case .financesSavings: FinancesSavingsPage()
        case .financesInvestments: FinancesInvestmentsPage()
        case .financesCompanies: SpaceView(space: .markets, isEmbedded: true)
        case .financesTrends: FinancesTrendsPage()
        case .financesMonth: FinancesMonthPage()
        case .businessSales: BusinessSalesPage()
        case .businessResults: BusinessResultsPage()
        case .businessRecurring: BusinessRecurringPage()
        case .businessMetrics: BusinessMetricsPage()
        case let .travelProgram(id): TravelProgramPage(tripID: id)
        case let .travelBudget(id): TravelBudgetPage(tripID: id)
        case let .travelChecklist(id): TravelChecklistPage(tripID: id)
        case .travelTrips: TravelTripsPage()
        case .carFuel: CarFuelPage()
        case .carMileage: CarMileagePage()
        case .carMaintenance: CarMaintenancePage()
        case .carDeadlines: CarDeadlinesPage()
        case .carCosts: CarCostsPage()
        }
    }
}

// MARK: - Shared pieces

/// The frame every mini-app screen shares: its background, spacing and margins.
struct MiniAppScroll<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                content()
            }
            .padding(.horizontal, 20)
            .padding(.top, 6)
            .padding(.bottom, 32)
        }
        .cristalScreen()
        .screenshotScroll()
    }
}

/// A section title inside a mini-app, with an optional link on the right.
struct MiniSectionTitle: View {
    let title: String
    var detail: String?
    /// On a mini-app screen the title starts with a small bar in the app's color.
    @Environment(\.miniAccent) private var accent

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let accent {
                Capsule().fill(accent).frame(width: 4, height: 16).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
            }
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let detail {
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// A tappable row inside a card: an icon in a tinted circle, a title, a detail and a value.
struct MiniRow: View {
    let symbol: String
    let colorHex: String
    let title: String
    var detail: String?
    var value: String?
    var showsChevron = true
    @Environment(\.appStyle) private var style
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let tint = CristalPalette.of(style.id).category(colorHex)
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(tint.opacity(scheme == .dark ? 0.20 : 0.13), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if let value {
                Text(value)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

/// Rows stacked in one card with hairlines between them.
struct MiniRowsCard<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            content()
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 4)
        .miniCard()
    }
}

/// The colors and corner radii the mini-apps share, so a card or a state looks the same in all of them.
enum MiniStyle {
    /// A card (a list of rows, a hero, a chart) and a smaller tile (a figure).
    static let cardRadius: CGFloat = 20
    static let tileRadius: CGFloat = 18
    /// Over a budget, a late or dangerous state.
    static let alertHex = "E5484D"
    /// Income, on track, done.
    static let goodHex = "1E9E75"
    /// Steps and walking.
    static let stepsHex = "12A4B5"
}

/// A Cristal panel whose radius is the palette's minus `inset` (the card: 0, the tile: 4).
private struct MiniPanel: ViewModifier {
    let inset: CGFloat
    @Environment(\.appStyle) private var style

    func body(content: Content) -> some View {
        content.cristalPanel(radius: CristalPalette.of(style.id).radius - inset)
    }
}

extension View {
    /// The card of the mini-apps: a Cristal panel with the palette's corner radius.
    func miniCard() -> some View {
        modifier(MiniPanel(inset: 0))
    }

    /// A smaller tile (a figure, a count): a Cristal panel, 4 points tighter than the card.
    func miniTile() -> some View {
        modifier(MiniPanel(inset: 4))
    }
}

/// The small grey note closing a mini-app screen (a source, a reminder that values are indicative).
struct MiniFootnote: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A big colored action, or a softer one beside it.
struct MiniActionButton: View {
    let title: String
    let symbol: String
    let colorHex: String
    var isProminent = true
    let action: () -> Void
    /// A double tap runs the action once (adding an expense, a meal or a set twice is never wanted).
    @State private var tapGuard = TapGuard()
    @Environment(\.appStyle) private var style
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        // Cristal: the mini-app's color, made readable (strong) for the filled button, its ink chosen by contrast.
        let palette = CristalPalette.of(style.id)
        let strong = palette.strongHex(colorHex)
        let fill = scheme == .dark ? strong.dark : strong.light
        Button { tapGuard.run(action) } label: {
            Label(title, systemImage: symbol)
                .font(.headline)
                .foregroundStyle(isProminent ? Color.readableInk(on: fill) : palette.strong(colorHex))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(isProminent ? Color(hex: fill) : palette.category(colorHex).opacity(scheme == .dark ? 0.20 : 0.13), in: Capsule())
        }
        .buttonStyle(.pressable)
    }
}

/// A small round « + » to add an item (empty list, or end of a list to chain several additions).
/// The label stays for VoiceOver only.
struct MiniAddButton: View {
    let label: String
    let colorHex: String
    var alignment: Alignment = .center
    let action: () -> Void
    @State private var tapGuard = TapGuard()
    @Environment(\.appStyle) private var style
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let palette = CristalPalette.of(style.id)
        let strong = palette.strongHex(colorHex)
        let fill = scheme == .dark ? strong.dark : strong.light
        Button { tapGuard.run(action) } label: {
            Image(systemName: "plus")
                .font(.headline.weight(.bold))
                .foregroundStyle(Color.readableInk(on: fill))
                .frame(width: 44, height: 44)
                .background(Color(hex: fill), in: Circle())
        }
        .buttonStyle(.pressable)
        .frame(maxWidth: .infinity, alignment: alignment)
        .accessibilityLabel(Text(label))
    }
}

/// The same small « + », opening a menu when there is more than one thing to add (an exam or an assignment).
struct MiniAddMenu<Items: View>: View {
    let label: String
    let colorHex: String
    var alignment: Alignment = .center
    @ViewBuilder let items: () -> Items
    @Environment(\.appStyle) private var style
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let strong = CristalPalette.of(style.id).strongHex(colorHex)
        let fill = scheme == .dark ? strong.dark : strong.light
        Menu {
            items()
        } label: {
            Image(systemName: "plus")
                .font(.headline.weight(.bold))
                .foregroundStyle(Color.readableInk(on: fill))
                .frame(width: 44, height: 44)
                .background(Color(hex: fill), in: Circle())
        }
        .frame(maxWidth: .infinity, alignment: alignment)
        .accessibilityLabel(Text(label))
    }
}

/// A figure with its label, for the stat grids of the mini-apps.
struct MiniStat: View {
    let title: String
    let value: String
    var unit: String?
    var detail: String?
    var colorHex: String?
    @Environment(\.appStyle) private var style

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(colorHex.map { CristalPalette.of(style.id).strong($0) } ?? Color.primary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let unit {
                    Text(unit)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }
            if let detail {
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .miniTile()
    }
}

/// A hairline between the rows of a card.
struct MiniDivider: View {
    var body: some View {
        Divider().padding(.leading, 46)
    }
}

/// Moves between days without leaving the screen: the day before, the day after, any date from the
/// calendar (a touch on the date), and back to today. Logs (meals, habits) stop at today; plans
/// (agenda, tasks, program) look ahead too.
struct DaySwitcher: View {
    @Binding var day: Date
    var colorHex = "F08A24"
    var allowsFuture = false
    @State private var picking = false
    @Environment(\.appStyle) private var style

    private var isToday: Bool { DateMath.isSameDay(day, Date()) }

    var body: some View {
        HStack(spacing: 6) {
            Button {
                move(-1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.subheadline.weight(.bold))
                    .frame(width: 40, height: 36)
                    .tapAreaOutset(4)
            }
            .accessibilityLabel(Text(tr("Jour précédent")))
            Button {
                picking = true
            } label: {
                HStack(spacing: 4) {
                    Text(title)
                        .contentTransition(.numericText())
                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .opacity(0.6)
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 36)
            }
            .accessibilityLabel(Text(tr("Choisir une date")))
            .accessibilityValue(Text(title))
            if !isToday {
                Button {
                    Haptics.tap()
                    withAnimation(.snappy) { day = Date() }
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.caption.weight(.bold))
                        .frame(width: 32, height: 36)
                        .tapAreaOutset(6)
                }
                .accessibilityLabel(Text(tr("Revenir à aujourd'hui")))
                .transition(.scale.combined(with: .opacity))
            }
            Button {
                move(1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.subheadline.weight(.bold))
                    .frame(width: 40, height: 36)
                    .tapAreaOutset(4)
            }
            .disabled(isToday && !allowsFuture)
            .accessibilityLabel(Text(tr("Jour suivant")))
        }
        .foregroundStyle(style.cristal.strong(colorHex))
        .cristalGlass(in: Capsule())
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("day-switcher")
        .sheet(isPresented: $picking) {
            NavigationStack {
                DatePicker(tr("Date"), selection: Binding(get: { day }, set: { day = $0; picking = false }),
                           in: allowsFuture ? Date.distantPast...Date.distantFuture : Date.distantPast...Date(),
                           displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .tint(style.cristal.strong(colorHex))
                    .environment(\.locale, Fmt.locale)
                    .padding(.horizontal)
                    .navigationTitle(tr("Choisir une date"))
                    .navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(tr("Aujourd'hui")) {
                                day = Date()
                                picking = false
                            }
                        }
                        ToolbarItem(placement: .confirmationAction) {
                            Button(tr("OK")) { picking = false }
                        }
                    }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var title: String {
        if isToday { return tr("Aujourd'hui") }
        let calendar = DateMath.calendar
        if let yesterday = calendar.date(byAdding: .day, value: -1, to: Date()), DateMath.isSameDay(day, yesterday) { return tr("Hier") }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date()), DateMath.isSameDay(day, tomorrow) { return tr("Demain") }
        return Fmt.longDay(day)
    }

    private func move(_ days: Int) {
        guard let next = DateMath.calendar.date(byAdding: .day, value: days, to: day) else { return }
        Haptics.tap()
        withAnimation(.snappy) { day = allowsFuture ? next : min(next, Date()) }
    }
}

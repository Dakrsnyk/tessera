import SwiftUI
import WidgetKit

/// A widget shown in a Store shelf, at a given size and in a given look.
struct ShowcaseItem: Identifiable {
    let widget: SetupWidget
    let title: String
    let subtitle: String
    /// A style of the Studio's « Style » tool applied on top of the widget (nil: the widget's own theme).
    var look: StyleLook? = nil

    var id: String { "\(widget.kind.rawValue)-\(widget.theme.rawValue)-\(widget.accent)-\(title)-\(look?.id ?? "")" }

    /// The widget as shown and as opened in the Studio.
    func makeDesign() -> WidgetDesign {
        let design = widget.makeDesign()
        return look?.applied(to: design) ?? design
    }
}

/// A themed set of widgets, shown as a colored tile in the Store and as a page of its own.
struct StoreCollection: Identifiable {
    let id: String
    let title: String
    let subtitle: String
    let symbol: String
    let colorHex: String
    /// The interests it speaks to, to show it first to the people who have them.
    var categories: [WidgetCategory] = []
    let items: [ShowcaseItem]

    /// The widget shown on the tile: the first small one.
    var cover: ShowcaseItem { items.first { $0.widget.family == .systemSmall } ?? items[0] }
}

enum StoreShowcase {
    private static func item(_ kind: WidgetKind, _ family: WidgetFamily, _ theme: ThemeID, _ accent: String,
                             _ template: String? = nil, title: String? = nil) -> ShowcaseItem {
        ShowcaseItem(
            widget: SetupWidget(kind: kind, family: family, theme: theme, accent: accent, template: template),
            title: title ?? kind.title,
            subtitle: ThemeCatalog.theme(theme).name
        )
    }

    static let lockScreen: [ShowcaseItem] = [
        item(.progress, .accessoryCircular, .minimal, "2F8F7A", "progress-year"),
        item(.caloriesLeft, .accessoryCircular, .minimal, "2F8F7A"),
        item(.tasks, .accessoryRectangular, .minimal, "2F8F7A"),
        item(.habitStreak, .accessoryCircular, .minimal, "3366FF"),
        item(.nextSet, .accessoryRectangular, .minimal, "FF6B57"),
        item(.trainingStreak, .accessoryCircular, .minimal, "FF6B57"),
        item(.budgetLeft, .accessoryRectangular, .minimal, "2F8F7A"),
        item(.countdown, .accessoryCircular, .minimal, "F2A33A", "countdown-holidays"),
        item(.nextClass, .accessoryRectangular, .minimal, "3366FF"),
        item(.moonPhase, .accessoryCircular, .minimal, "6B7280"),
        item(.flight, .accessoryRectangular, .minimal, "3366FF"),
        item(.savingsGoal, .accessoryCircular, .minimal, "2F8F7A"),
    ]

    /// The same countdown in a style of each family: the first of every family of `StyleCatalog`.
    static var allStyles: [ShowcaseItem] {
        var seen = Set<String>()
        return StyleCatalog.all.filter { seen.insert($0.family).inserted }.map(styleItem)
    }

    /// The demonstration countdown in this style.
    static func styleItem(_ look: StyleLook) -> ShowcaseItem {
        ShowcaseItem(
            widget: SetupWidget(kind: .countdown, family: .systemSmall, theme: look.themeID,
                                accent: look.accentHex ?? Palette.defaultAccent, template: "countdown-holidays"),
            title: look.name,
            subtitle: look.isPremium ? tr("Premium") : tr("Gratuit"),
            look: look
        )
    }

    /// The same widget in each free color.
    static var allColors: [ShowcaseItem] {
        Palette.freeAccents.map { swatch in
            ShowcaseItem(
                widget: SetupWidget(kind: .habitStreak, family: .systemSmall, theme: .colorful, accent: swatch.hex),
                title: swatch.name,
                subtitle: tr("Série")
            )
        }
    }

    static let collections: [StoreCollection] = drawnCollections.map(dressed)

    /// Each widget in a style of its mini-app, a different one for every widget (2026-12-20). The sets about a style or a
    /// color keep theirs, and the first widget of each set its own.
    private static func dressed(_ collection: StoreCollection) -> StoreCollection {
        guard !["styles", "colors", "minimal"].contains(collection.id) else { return collection }
        let items = collection.items.enumerated().map { index, item -> ShowcaseItem in
            guard index > 0, item.look == nil,
                  let look = StoreLooks.look(for: item.widget.kind.category, at: index + collection.id.utf8.count) else { return item }
            return ShowcaseItem(widget: item.widget, title: item.title, subtitle: look.name, look: look)
        }
        return StoreCollection(id: collection.id, title: collection.title, subtitle: collection.subtitle, symbol: collection.symbol,
                               colorHex: collection.colorHex, categories: collection.categories, items: items)
    }

    private static let drawnCollections: [StoreCollection] = [
        StoreCollection(id: "sport", title: tr("Pour les sportifs"), subtitle: tr("Séance, séries, repos et calories."),
                        symbol: "figure.strengthtraining.traditional", colorHex: "E5484D", categories: [.fitness, .nutrition], items: [
            item(.nextSet, .systemSmall, .dark, "FF6B57"),
            item(.todaysWorkout, .systemMedium, .dark, "FF6B57"),
            item(.restTimer, .systemSmall, .dark, "FF6B57"),
            item(.personalRecords, .systemSmall, .retro, "F2A33A"),
            item(.weeklyVolume, .systemMedium, .futuristic, "3366FF"),
            item(.caloriesLeft, .systemSmall, .colorful, "2F8F7A"),
            item(.proteinLeft, .systemSmall, .glass, "8C6CFF"),
            item(.workoutMonth, .systemLarge, .dark, "FF6B57"),
            item(.trainingStreak, .systemSmall, .colorful, "FF6B57"),
            item(.caloriesBurned, .systemSmall, .light, "FF6B57"),
        ]),
        StoreCollection(id: "study", title: tr("Pour étudier"), subtitle: tr("Cours, examens, devoirs et révisions."),
                        symbol: "graduationcap.fill", colorHex: "D6409F", categories: [.student], items: [
            item(.nextExam, .systemSmall, .light, "3366FF"),
            item(.timetable, .systemMedium, .retro, "F2A33A"),
            item(.flashcard, .systemSmall, .retro, "F2A33A", "flashcard-retro"),
            item(.assignments, .systemSmall, .minimal, "F2588F"),
            item(.studyHours, .systemMedium, .light, "8C6CFF"),
            item(.gradeAverage, .systemSmall, .typography, "3366FF"),
            item(.semesterProgress, .systemSmall, .colorful, "F2588F"),
            item(.nextClass, .systemSmall, .minimal, "3366FF"),
            item(.timetable, .systemLarge, .minimal, "F2588F"),
        ]),
        StoreCollection(id: "money", title: tr("Budget serré"), subtitle: tr("Reste du mois, factures, épargne et abonnements."),
                        symbol: "creditcard.fill", colorHex: "2F8F7A", categories: [.finance, .investing], items: [
            item(.budgetLeft, .systemSmall, .light, "2F8F7A"),
            item(.spendingByCategory, .systemMedium, .light, "FF6B57"),
            item(.savingsGoal, .systemSmall, .colorful, "2F8F7A"),
            item(.quickExpense, .systemSmall, .colorful, "FF6B57"),
            item(.billsUpcoming, .systemMedium, .dark, "F2A33A"),
            item(.subscriptions, .systemSmall, .minimal, "8C6CFF"),
            item(.netWorth, .systemSmall, .elegant, "F2A33A"),
            item(.moneyFlow, .systemLarge, .light, "2F8F7A", "money-net"),
        ]),
        StoreCollection(id: "business", title: tr("Pour entreprendre"), subtitle: tr("Ventes, objectifs, bénéfice et MRR."),
                        symbol: "briefcase.fill", colorHex: "C28A12", categories: [.business, .markets], items: [
            item(.revenueGoal, .systemSmall, .elegant, "F2A33A"),
            item(.businessDashboard, .systemMedium, .elegant, "F2A33A"),
            item(.profit, .systemSmall, .dark, "2F8F7A"),
            item(.mrr, .systemSmall, .futuristic, "3366FF"),
            item(.revenueTrend, .systemMedium, .light, "2F8F7A"),
            item(.revenueToday, .systemSmall, .colorful, "F2A33A"),
            item(.companySnapshot, .systemSmall, .futuristic, "3366FF", "company-futuristic"),
            item(.businessKPIs, .systemLarge, .elegant, "F2A33A"),
        ]),
        StoreCollection(id: "travel", title: tr("En voyage"), subtitle: tr("Départ, vol, hôtel et heure sur place."),
                        symbol: "airplane", colorHex: "12A4B5", categories: [.travel], items: [
            item(.tripCountdown, .systemSmall, .aurora, "3366FF", "trip-aurora"),
            item(.flight, .systemMedium, .light, "3366FF"),
            item(.localTime, .systemSmall, .minimal, "2F8F7A"),
            item(.currency, .systemSmall, .glass, "8C6CFF"),
            item(.hotel, .systemSmall, .retro, "F2A33A"),
            item(.nextActivity, .systemMedium, .light, "F2A33A"),
            item(.tripProgress, .systemSmall, .colorful, "3366FF"),
        ]),
        StoreCollection(id: "calm", title: tr("Bien-être"), subtitle: tr("Habitudes et lune."),
                        symbol: "leaf.fill", colorHex: "7FA33A", categories: [.wellbeing], items: [
            item(.habits, .systemMedium, .glass, "8C6CFF"),
            item(.habitRate, .systemSmall, .glass, "F2588F"),
            item(.moonPhase, .systemSmall, .elegant, "F2A33A"),
            item(.habitStreak, .systemSmall, .colorful, "7FA33A"),
            item(.habitWeek, .systemLarge, .light, "8C6CFF"),
        ]),
        StoreCollection(id: "minimal", title: tr("Minimal et noir"), subtitle: tr("L'essentiel, sans une couleur de trop."),
                        symbol: "circle.lefthalf.filled", colorHex: "3A3A3F", categories: [.time, .productivity], items: [
            item(.clock, .systemSmall, .monochrome, "6B7280"),
            item(.progress, .systemMedium, .monochrome, "6B7280", "progress-day"),
            item(.calendar, .systemSmall, .monochrome, "6B7280"),
            item(.moonPhase, .systemSmall, .monochrome, "6B7280"),
            item(.weekView, .systemMedium, .monochrome, "6B7280"),
            item(.countdown, .systemSmall, .monochrome, "6B7280", "countdown-since"),
            item(.tasks, .systemSmall, .monochrome, "6B7280"),
            item(.yearDots, .systemLarge, .monochrome, "6B7280"),
        ]),
        StoreCollection(id: "vivid", title: tr("Couleurs vives"), subtitle: tr("Ta couleur en plein fond."),
                        symbol: "sparkles", colorHex: "F2588F", items: [
            item(.moonPhase, .systemSmall, .colorful, "3366FF"),
            item(.now, .systemMedium, .colorful, "FF6B57"),
            item(.habitStreak, .systemSmall, .colorful, "F2588F"),
            item(.budgetLeft, .systemMedium, .colorful, "F2A33A"),
            item(.trainingStreak, .systemSmall, .colorful, "7FA33A"),
            item(.caloriesLeft, .systemSmall, .colorful, "2F8F7A"),
        ]),
        StoreCollection(id: "mediums", title: tr("Widgets moyens"), subtitle: tr("Deux fois plus de place, pour tout voir d'un coup d'œil."),
                        symbol: "rectangle.fill", colorHex: "3366FF", items: [
            item(.now, .systemMedium, .colorful, "8C6CFF"),
            item(.calendar, .systemMedium, .elegant, "F2A33A"),
            item(.tasks, .systemMedium, .light, "2F8F7A"),
            item(.spendingByCategory, .systemMedium, .light, "FF6B57"),
            item(.portfolio, .systemMedium, .futuristic, "3366FF"),
            item(.todaysWorkout, .systemMedium, .dark, "F2A33A"),
            item(.worldClock, .systemMedium, .minimal, "3366FF", "world-minimal"),
            item(.progress, .systemMedium, .retro, "F2A33A", "progress-month-retro"),
            item(.mealsToday, .systemMedium, .light, "F2A33A"),
            item(.timetable, .systemMedium, .typography, "F2588F"),
            item(.businessKPIs, .systemMedium, .elegant, "F2A33A"),
            item(.upNext, .systemMedium, .digital, "2F8F7A"),
        ]),
        StoreCollection(id: "larges", title: tr("Grands formats"), subtitle: tr("Ta semaine, ton mois ou ta journée entière."),
                        symbol: "square.fill", colorHex: "5B6CFF", items: [
            item(.calendar, .systemLarge, .typography, "FF6B57"),
            item(.myDay, .systemLarge, .glass, "8C6CFF"),
            item(.habitWeek, .systemLarge, .light, "8C6CFF"),
            item(.spendingByCategory, .systemLarge, .dark, "F2A33A"),
            item(.yearDots, .systemLarge, .monochrome, "6B7280"),
            item(.mealsToday, .systemLarge, .retro, "F2A33A"),
            item(.weeklyVolume, .systemLarge, .futuristic, "3366FF"),
            item(.tasks, .systemLarge, .minimal, "2F8F7A"),
        ]),
        StoreCollection(id: "styles", title: tr("Un widget, \(StyleCatalog.all.count) styles"), subtitle: tr("Le même compte à rebours, dans un style de chaque famille."),
                        symbol: "paintbrush.fill", colorHex: "8C6CFF", items: allStyles),
        StoreCollection(id: "colors", title: tr("Toutes les couleurs"), subtitle: tr("Choisis la tienne, ou n'importe quelle autre avec Premium."),
                        symbol: "eyedropper.halffull", colorHex: "F2A33A", items: allColors),
    ]

    static func collection(_ id: String) -> StoreCollection? {
        collections.first { $0.id == id }
    }

    /// The collections that match the person's interests first, the others after, each group in catalog order.
    static func collections(preferring categories: [WidgetCategory]) -> [StoreCollection] {
        func rank(_ collection: StoreCollection) -> Int {
            collection.categories.compactMap { categories.firstIndex(of: $0) }.min() ?? Int.max
        }
        return collections.enumerated()
            .sorted { lhs, rhs in
                let left = rank(lhs.element)
                let right = rank(rhs.element)
                return left == right ? lhs.offset < rhs.offset : left < right
            }
            .map(\.element)
    }
}

// MARK: - Views

/// A Lock Screen widget on a small piece of wallpaper, under the clock.
struct LockShowcaseCard: View {
    let item: ShowcaseItem
    let index: Int
    let isPremiumUser: Bool

    private static let wallpapers: [[String]] = [
        ["1C2566", "2A6F9B"], ["16302A", "2F8F7A"], ["2B0B4F", "7A1C7A"], ["1B1B1D", "3A3A3F"], ["4A1628", "C0445F"], ["0A1428", "34528F"],
    ]

    var body: some View {
        let design = item.widget.makeDesign()
        let family = item.widget.family
        let width: CGFloat = family == .accessoryRectangular ? 212 : 132
        VStack(alignment: .leading, spacing: 8) {
            ZStack {
                LinearGradient(colors: Self.wallpapers[index % Self.wallpapers.count].map { Color(hex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing)
                VStack(spacing: 4) {
                    Text("9:41")
                        .font(.system(size: 34, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color.white.opacity(0.92))
                    WidgetPreview(design: design, family: family, payload: SamplePayload.make(for: design), width: WidgetMetrics.size(family).width)
                }
            }
            .frame(width: width, height: 150)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            HStack(spacing: 6) {
                Text(item.title)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Spacer(minLength: 0)
                if design.kind.isInteractive {
                    InteractiveBadge()
                }
                if design.kind.isPremium && !isPremiumUser {
                    PremiumBadge(compact: true)
                }
            }
        }
        .frame(width: width)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

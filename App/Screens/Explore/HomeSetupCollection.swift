import SwiftUI
import WidgetKit

// The Home Screens of the Store (2026-12-20): a « photo » wallpaper of the collection, one style of the Studio on every
// widget and a pack of icons in the same mood. The drawn ones of before stay in `HomeSetupCatalog.classics`, for the ads
// already made with them. Airy, as the PDG asked on the 2026-12-15: one large widget, two medium ones, two small ones or
// a medium with two small ones that never touch, apps around them.

/// Where the widgets sit on the page.
enum SetupLayout {
    /// The medium one on a whole row (0: top, 1: middle, 2: bottom), each small one on its own row beside four apps,
    /// the first on the left, the second on the right.
    case air(WidgetKind, WidgetKind, WidgetKind, at: Int)
    case large(WidgetKind)
    case mediums(WidgetKind, WidgetKind)
    case smalls(WidgetKind, WidgetKind)

    var kinds: [WidgetKind] {
        switch self {
        case let .air(medium, first, second, _): [medium, first, second]
        case let .large(kind): [kind]
        case let .mediums(first, second), let .smalls(first, second): [first, second]
        }
    }
}

enum SetupApps {
    /// The eight apps around the widgets, chosen by the interest of the screen.
    static func around(_ tag: SetupTag) -> [SetupApp] {
        switch tag {
        case .fitness: [.health, .fitness, .music, .maps, .weather, .photos, .clock, .settings]
        case .study, .productivity: [.books, .notes, .calendar, .reminders, .files, .mail, .music, .clock]
        case .money: [.wallet, .mail, .calendar, .files, .notes, .clock, .photos, .settings]
        case .travel: [.maps, .photos, .weather, .wallet, .clock, .books, .music, .notes]
        case .wellbeing: [.health, .music, .podcasts, .weather, .notes, .books, .photos, .clock]
        default: [.photos, .maps, .weather, .music, .notes, .calendar, .books, .settings]
        }
    }
}

extension HomeSetupCatalog {
    /// `theme`: the interest of the screen, which also picks its apps. `ink`: the color of the labels on a light
    /// wallpaper (nil: white). `accent`: the color of the free styles, which have none of their own.
    private static func screen(_ id: String, _ name: String, _ theme: SetupTag, _ moods: [SetupTag], tagline: String? = nil,
                               photo: String, ink: String? = nil, pack: IconPack, look lookID: String,
                               accent: String = Palette.defaultAccent, clock: Font.Design = .default,
                               _ layout: SetupLayout) -> HomeSetup {
        let look = StyleCatalog.look(lookID)
        func widget(_ kind: WidgetKind, _ family: WidgetFamily) -> SetupWidget {
            SetupWidget(kind: kind, family: family, theme: look?.themeID ?? .minimal, accent: look?.accentHex ?? accent,
                        template: nil, look: lookID)
        }
        let apps = SetupApps.around(theme)
        let first = Array(apps.prefix(4))
        let second = Array(apps.dropFirst(4))
        let rows: [SetupRow]
        switch layout {
        case let .air(medium, left, right, place):
            var lines: [SetupRow] = [
                .widgetAndApps(widget(left, .systemSmall), first, widgetFirst: true),
                .widgetAndApps(widget(right, .systemSmall), second, widgetFirst: false),
            ]
            lines.insert(.widgets([widget(medium, .systemMedium)]), at: min(2, max(0, place)))
            rows = lines
        case let .large(kind):
            rows = [.widgets([widget(kind, .systemLarge)]), .apps(first), .apps(second)]
        case let .mediums(top, bottom):
            rows = [.widgets([widget(top, .systemMedium)]), .apps(first), .widgets([widget(bottom, .systemMedium)]), .apps(second)]
        case let .smalls(left, right):
            rows = [.widgetAndApps(widget(left, .systemSmall), first, widgetFirst: true),
                    .widgetAndApps(widget(right, .systemSmall), second, widgetFirst: false)]
        }
        // Lock Screen: the widgets of the page that come in a circle, then everyday ones; iOS draws them in its own colors.
        var circles: [WidgetKind] = []
        for kind in layout.kinds + [.progress, .moonPhase, .countdown]
        where !circles.contains(kind) && circles.count < 3 && kind.families.contains(.accessoryCircular) {
            circles.append(kind)
        }
        let lock = circles.map {
            SetupWidget(kind: $0, family: .accessoryCircular, theme: .minimal, accent: Palette.defaultAccent)
        }
        return HomeSetup(
            id: id, name: name,
            tagline: tagline ?? tr("Le style « \(look?.name ?? "") » et les icônes « \(pack.name) », sur un fond assorti."),
            tags: [theme] + moods, wallpaper: .graphite, icons: .glass, rows: rows,
            dock: [.phone, .messages, .web, .camera], lock: SetupLock(widgets: lock, clockDesign: clock),
            photo: photo, photoInk: ink, pack: pack
        )
    }

    /// The Home Screens of the Store, the free ones among the first.
    static let all: [HomeSetup] = firstScreens + videoScreens + worldScreens + moreScreens

    /// The old ids are kept (favorites, links). Free whole: « creme », « graphite », « blanc », « ardoise »,
    /// « topographie » and « tweed » (original styles, free wallpapers and free icons).
    private static let firstScreens: [HomeSetup] = [
        screen("satin", tr("Satin rose"), .wellbeing, [.light, .pastel], photo: "wp-photo-satin-rose-1", pack: .satin,
               look: "riche-boudoir", clock: .serif, .air(.calendar, .countdown, .habitStreak, at: 0)),
        screen("minuit", tr("Minuit"), .productivity, [.dark], tagline: tr("Or et bleu nuit, serif et étoiles : ton agenda en élégance."),
               photo: "wp-photo-tweed-bleu-marine-2", pack: .midnight, look: "luxe-phase-lune", clock: .serif,
               .air(.upNext, .clock, .moonPhase, at: 1)),
        screen("creme", tr("Crème"), .minimal, [.light], tagline: tr("Des tons chauds et l'essentiel de la journée, sans bruit."),
               photo: "wp-photo-fleurs-sechees-pastel-1", ink: "3A2E24", pack: .cream, look: "light", accent: "F2A33A",
               .air(.progress, .weekView, .note, at: 0)),
        screen("chrome", tr("Chrome liquide"), .productivity, [.dark, .minimal], photo: "wp-photo-chrome-noir-1", pack: .chrome,
               look: "chrome-liquide", .smalls(.clock, .focus)),
        screen("jade", tr("Jade"), .fitness, [.colorful], tagline: tr("Calories, séance et régularité, aux couleurs d'Ardane."),
               photo: "wp-photo-papier-plisse-sauge-2", pack: .matcha, look: "aura-matcha", clock: .rounded,
               .air(.todaysWorkout, .caloriesLeft, .trainingStreak, at: 1)),
        screen("graphite", tr("Graphite"), .minimal, [.dark], tagline: tr("Noir, blanc et rien d'autre. L'heure, la journée, la semaine."),
               photo: "wp-photo-satin-noir-1", pack: .black, look: "monochrome", accent: "6B7280",
               .air(.weekView, .clock, .progress, at: 2)),
        screen("ocean", tr("Océan"), .wellbeing, [.colorful], tagline: tr("L'eau, le ciel et tes habitudes, en bleu profond."),
               photo: "wp-photo-eau-turquoise-caustiques-1", pack: .ocean, look: "luxe-marina",
               .air(.habitWeek, .moonPhase, .habitStreak, at: 0)),
        screen("bureau", tr("Bureau"), .money, [.dark], tagline: tr("Ventes, MRR et portefeuille, façon art déco."),
               photo: "wp-photo-ceramique-noire-or-1", pack: .blackMarble, look: "luxe-noir-or", clock: .serif,
               .air(.businessDashboard, .revenueToday, .mrr, at: 1)),
        screen("pastel", tr("Pastel"), .pastel, [.light], tagline: tr("Une brume rose et lilas pour les dates qui comptent."),
               photo: "wp-photo-degrade-lilas-2", ink: "3C2560", pack: .lilac, look: "lavande", clock: .serif,
               .air(.note, .countdown, .birthday, at: 2)),
        screen("foret", tr("Forêt"), .fitness, [.dark], tagline: tr("Ton mois d'entraînement, à l'ombre des pins."),
               photo: "wp-photo-foret-aube-2", pack: .forest, look: "nat-foret",
               .air(.workoutMonth, .trainingStreak, .caloriesBurned, at: 0)),
        screen("crepuscule", tr("Crépuscule"), .travel, [.colorful, .dark], tagline: tr("Le coucher du soleil, la semaine et ce qui t'attend."),
               photo: "wp-photo-mer-crepuscule-1", pack: .sunset, look: "sp-endurance",
               .air(.weekView, .countdown, .moonPhase, at: 2)),
        screen("blanc", tr("Blanc pur"), .minimal, [.light], photo: "wp-photo-plumes-blanches-1", ink: "2B2B2E", pack: .white,
               look: "light", accent: "6B7280", .large(.calendar)),
        screen("neon", tr("Néon"), .productivity, [.dark, .colorful], tagline: tr("Focus, échéances et fuseaux, en cyan électrique."),
               photo: "wp-photo-neon-lignes-rose-2", pack: .neonPink, look: "cyber-neon-pluie", clock: .monospaced,
               .air(.worldClock, .focus, .deadline, at: 1)),
        screen("etudes", tr("Études"), .study, [.light, .productivity], photo: "wp-photo-encre-aquarelle-indigo-2",
               pack: .midnight, look: "nat-ceramique", .air(.tasks, .nextClass, .nextExam, at: 0)),
        screen("dune", tr("Dune"), .travel, [.colorful], tagline: tr("Le départ, le vol et l'heure sur place, au soleil couchant."),
               photo: "wp-photo-sable-ondule-dore-2", pack: .sand, look: "nat-savane", clock: .rounded,
               .air(.flight, .tripCountdown, .localTime, at: 1)),
        screen("ardoise", tr("Ardoise"), .productivity, [.dark, .minimal], photo: "wp-photo-nuages-doux-nb-1", pack: .slate,
               look: "dark", accent: "3366FF", .mediums(.tasks, .calendar)),
        screen("marbre", tr("Marbre et or"), .money, [.light], photo: "wp-photo-marbre-or-1", ink: "4A3516", pack: .marble,
               look: "mini-ivoire-or", clock: .serif, .air(.spendingByCategory, .budgetLeft, .savingsGoal, at: 2)),
        screen("corail", tr("Corail"), .money, [.colorful], tagline: tr("Ton budget en grandes formes colorées."),
               photo: "wp-photo-terre-cuite-arches-1", pack: .terracotta, look: "nat-corail", clock: .rounded,
               .smalls(.budgetLeft, .savingsGoal)),
        screen("aurore", tr("Aurore"), .wellbeing, [.dark, .colorful], tagline: tr("Des dégradés boréals pour les habitudes et la lune."),
               photo: "wp-photo-foret-noire-or-1", pack: .smoked, look: "aurore-vitre",
               .air(.now, .moonPhase, .habitStreak, at: 0)),
        screen("topographie", tr("Sauge"), .wellbeing, [.light, .minimal], photo: "wp-photo-degrade-sauge-1", ink: "26351B",
               pack: .sage, look: "light", accent: "7FA33A", .air(.calendar, .habits, .moonPhase, at: 2)),
        screen("nebuleuse", tr("Nébuleuse"), .money, [.dark, .colorful], photo: "wp-photo-orage-violet-1", pack: .storm,
               look: "cyber-quantique", clock: .monospaced, .air(.portfolio, .crypto, .topMover, at: 1)),
        screen("terrazzo", tr("Pop"), .productivity, [.light, .colorful], photo: "wp-photo-holographique-2", ink: "33285C",
               pack: .pop, look: "kawaii-doux", clock: .rounded, .air(.tasks, .deadline, .focus, at: 0)),
        screen("seventies", tr("Seventies"), .study, [.colorful], tagline: tr("Cours, fiches et heures d'étude, en arcs rétro."),
               photo: "wp-photo-cuir-cognac-2", pack: .leather, look: "retro-seventies-fleur", clock: .rounded,
               .air(.studyHours, .nextClass, .flashcard, at: 2)),
        screen("tweed", tr("Tweed marine"), .study, [.dark, .minimal], photo: "wp-photo-tweed-bleu-marine-1", pack: .tweed,
               look: "dark", accent: "F2A33A", .large(.timetable)),
    ]

    /// The Home Screens of the themed worlds (`themed`), in the order of their packs.
    private static let worldScreens: [HomeSetup] = [
        screen("espace", tr("Espace"), .minimal, [.dark], tagline: tr("Poussière d'étoiles, lune et fuseaux horaires, en argent lunaire."),
               photo: "wp-photo-mercure-etoiles-1", pack: .stars, look: "cyber-orbite", .air(.worldClock, .clock, .moonPhase, at: 0)),
        screen("mars", tr("Mars"), .colorful, [.dark], tagline: tr("Rouille et poussière : l'heure, la lune et le compte à rebours de la planète rouge."),
               photo: "wp-photo-terre-cuite-arches-2", pack: .terracotta, look: "nat-lave", .air(.progress, .clock, .countdown, at: 2)),
        screen("nature", tr("Nature"), .wellbeing, [.dark], tagline: tr("Feuillage et lumière verte : la lune, le calendrier et tes habitudes."),
               photo: "wp-photo-mousse-foret-1", pack: .matcha, look: "nat-serre", clock: .serif,
               .air(.calendar, .moonPhase, .habitStreak, at: 1)),
        screen("botanique", tr("Botanique"), .wellbeing, [.light, .minimal], tagline: tr("Un carnet de serre : habitudes, eau, calendrier et notes."),
               photo: "wp-photo-feuilles-monstera-ombre-1", pack: .cream, look: "vint-herbier", clock: .serif,
               .air(.calendar, .habitStreak, .note, at: 0)),
        screen("vagues", tr("Océan profond"), .wellbeing, [.dark, .colorful], tagline: tr("Bleu abyssal et vagues : les habitudes, le calendrier et la lune."),
               photo: "wp-photo-eau-turquoise-caustiques-2", pack: .ocean, look: "aquarium", .mediums(.habitWeek, .calendar)),
    ]

    private static let moreScreens: [HomeSetup] = [
        screen("nuage", tr("Nuage rose"), .wellbeing, [.pastel, .colorful], photo: "wp-photo-nuage-coucher-pastel-2",
               pack: .pinkCloud, look: "miel-rose", clock: .rounded, .air(.habitWeek, .habitStreak, .moonPhase, at: 1)),
        screen("carbone", tr("Carbone"), .fitness, [.dark], photo: "wp-photo-origami-gris-graphite-2", pack: .carbon,
               look: "prime-titane", .air(.weeklyVolume, .nextSet, .restTimer, at: 0)),
        screen("cerise", tr("Cerise"), .wellbeing, [.dark, .colorful], photo: "wp-photo-vernis-cerise-1", pack: .cherry,
               look: "lip-gloss", .smalls(.countdown, .clock)),
        screen("givre", tr("Givre"), .travel, [.light], photo: "wp-photo-glace-givre-bleu-1", ink: "1E3448", pack: .frost,
               look: "glacier", .air(.flight, .localTime, .tripCountdown, at: 2)),
        screen("ballet", tr("Ballet rose"), .pastel, [.light], photo: "wp-photo-dentelle-rose-1", ink: "5A2438", pack: .satin,
               look: "ballet-rose", clock: .serif, .large(.calendar)),
        screen("emeraude", tr("Émeraude et or"), .money, [.dark], photo: "wp-photo-velours-emeraude-3", pack: .emerald,
               look: "riche-emeraude-or", clock: .serif, .air(.portfolio, .netWorth, .savingsGoal, at: 1)),
        screen("nacre", tr("Nacre"), .minimal, [.light, .pastel], photo: "wp-photo-nacre-1", ink: "3E3554", pack: .pearl,
               look: "opale", .air(.calendar, .clock, .moonPhase, at: 0)),
        screen("noyer", tr("Bois de noyer"), .study, [.dark], photo: "wp-photo-bois-noyer-2", pack: .walnut, look: "vint-phonographe",
               clock: .serif, .air(.studyHours, .nextExam, .semesterProgress, at: 2)),
        screen("leopard", tr("Léopard rose"), .productivity, [.colorful], photo: "wp-photo-soie-leopard-rose-1", pack: .pinkLeopard,
               look: "mademoiselle", clock: .serif, .smalls(.clock, .countdown)),
        screen("neonbleu", tr("Néon bleu"), .productivity, [.dark, .colorful], photo: "wp-photo-orage-lointain-1", pack: .neonBlue,
               look: "cyber-ion", clock: .monospaced, .mediums(.worldClock, .progress)),
        screen("bordeaux", tr("Bordeaux et or"), .money, [.dark], photo: "wp-photo-bordeaux-or-1", pack: .burgundy,
               look: "riche-velours", clock: .serif, .air(.revenueTrend, .revenueGoal, .profit, at: 0)),
        screen("bonbon", tr("Bonbon"), .pastel, [.light, .colorful], photo: "wp-photo-rayures-ruban-1", ink: "6B2E48", pack: .candy,
               look: "coquette-ruban", clock: .rounded, .smalls(.birthday, .countdown)),
        screen("champagne", tr("Champagne"), .productivity, [.light], photo: "wp-photo-champagne-or-1", ink: "4A3A22", pack: .champagne,
               look: "riche-ivoire-dore", clock: .serif, .air(.upNext, .calendar, .clock, at: 2)),
        screen("holo", tr("Holographique"), .colorful, [.light, .pastel], photo: "wp-photo-holographique-3", ink: "33285C",
               pack: .holographic, look: "y2k-holo", clock: .rounded, .air(.progress, .habitStreak, .countdown, at: 1)),
        screen("satin-noir", tr("Satin noir"), .money, [.dark, .minimal], photo: "wp-photo-leopard-nb-1", pack: .blackSatin,
               look: "prime-carte-noire", .smalls(.budgetLeft, .netWorth)),
        screen("or-rose", tr("Or rose"), .wellbeing, [.light], photo: "wp-photo-satin-perles-1", ink: "4B2A24", pack: .roseGold,
               look: "luxe-rose-or", clock: .serif, .air(.habitWeek, .clock, .birthday, at: 0)),
        screen("strass", tr("Strass argent"), .minimal, [.dark], photo: "wp-photo-sequins-argent-1", pack: .sequins,
               look: "riche-cristal-lustre", .air(.calendar, .countdown, .clock, at: 2)),
        screen("lavande", tr("Lavande"), .pastel, [.colorful], photo: "wp-photo-fourrure-lavande-1", pack: .lilac,
               look: "lilas-brume", clock: .rounded, .smalls(.habitStreak, .moonPhase)),
        screen("verre-fume", tr("Verre fumé"), .minimal, [.dark], photo: "wp-photo-verre-fume-1", pack: .smoked, look: "verre-fume",
               .mediums(.weekView, .progress)),
        screen("pivoine", tr("Pivoine"), .wellbeing, [.pastel], photo: "wp-photo-pivoines-lait-1", ink: "4F2438", pack: .pinkCloud,
               look: "pivoine", clock: .serif, .air(.calendar, .birthday, .note, at: 1)),
        screen("ambre", tr("Ambre doré"), .fitness, [.colorful], photo: "wp-photo-verre-cannele-ambre-1", pack: .sand,
               look: "sirop-vitre", .air(.todaysWorkout, .trainingStreak, .caloriesLeft, at: 2)),
    ]

    /// The Home Screens of the styles seen in the videos that had none (2026-12-29), on the wallpapers added the same day.
    /// « Salle de sport » is free whole: a free style, free wallpaper and free icons.
    private static let videoScreens: [HomeSetup] = [
        screen("salle", tr("Salle de sport"), .fitness, [.dark, .colorful], photo: "wp-photo-flammes-satin-1", pack: .black,
               look: "sp-salle", .air(.todaysWorkout, .trainingStreak, .caloriesLeft, at: 0)),
        screen("mercure", tr("Mercure"), .minimal, [.dark], photo: "wp-photo-metal-liquide-1", pack: .chrome, look: "mercure",
               .smalls(.clock, .moonPhase)),
        screen("lait-fraise", tr("Lait fraise"), .pastel, [.light, .colorful], photo: "wp-photo-collage-rose-1", ink: "6B2E48",
               pack: .candy, look: "lait-fraise", clock: .rounded, .air(.calendar, .birthday, .countdown, at: 1)),
        screen("cigare", tr("Cave à Cigares"), .study, [.dark], photo: "wp-photo-bibliotheque-1", pack: .leather, look: "luxe-cigare",
               clock: .serif, .air(.studyHours, .clock, .note, at: 0)),
        screen("coton-bleu", tr("Coton bleu"), .wellbeing, [.light, .pastel], photo: "wp-photo-bleu-flou-1", pack: .frost,
               look: "coton-bleu", clock: .rounded, .air(.habitWeek, .habitStreak, .moonPhase, at: 2)),
        screen("haute-horlogerie", tr("Haute Horlogerie"), .money, [.dark], photo: "wp-photo-cuir-gaufre-2", pack: .champagne,
               look: "luxe-haute", clock: .serif, .air(.revenueTrend, .clock, .savingsGoal, at: 1)),
        screen("opale", tr("Opale"), .colorful, [.pastel], photo: "wp-photo-holographique-1", ink: "33285C", pack: .holographic,
               look: "aura-opale", clock: .serif, .smalls(.countdown, .moonPhase)),
        screen("chrome-noir", tr("Chrome noir"), .productivity, [.dark, .minimal], photo: "wp-photo-courbes-noires-1",
               pack: .blackSatin, look: "cyber-chrome-noir", clock: .monospaced, .air(.upNext, .focus, .worldClock, at: 0)),
        screen("carnet", tr("Carnet à dessin"), .study, [.light], photo: "wp-photo-papier-ivoire-1", ink: "4A3A2C", pack: .cream,
               look: "ill-carnet", .air(.tasks, .nextExam, .note, at: 2)),
        screen("guilloche", tr("Guilloché"), .productivity, [.dark], photo: "wp-photo-foret-noire-or-2", pack: .blackMarble,
               look: "luxe-guilloche", clock: .serif, .mediums(.upNext, .calendar)),
        screen("joaillerie", tr("Joaillerie"), .money, [.dark, .colorful], photo: "wp-photo-aurore-verte-1", pack: .emerald,
               look: "luxe-joaillerie", clock: .serif, .smalls(.savingsGoal, .netWorth)),
        screen("menthe", tr("Menthe douce"), .wellbeing, [.light, .colorful], photo: "wp-photo-vagues-turquoise-1", pack: .matcha,
               look: "menthe-douce", clock: .rounded, .air(.calendar, .caloriesLeft, .habitStreak, at: 0)),
        screen("miroir", tr("Miroir argent"), .minimal, [.light], photo: "wp-photo-alu-brosse-1", ink: "2B2B2E", pack: .sequins,
               look: "miroir-argent", .air(.weekView, .clock, .countdown, at: 0)),
        screen("galerie", tr("Galerie d'art"), .minimal, [.light], photo: "wp-photo-peinture-epaisse-2", ink: "1C1C1E", pack: .white,
               look: "nat-galerie", .large(.calendar)),
        screen("grand-hotel", tr("Grand Hôtel"), .travel, [.dark], photo: "wp-photo-bibliotheque-2", pack: .walnut,
               look: "riche-grand-hotel", clock: .serif, .air(.flight, .localTime, .tripCountdown, at: 2)),
        screen("jade-poli", tr("Jade poli"), .wellbeing, [.dark], photo: "wp-photo-mousse-foret-2", pack: .forest, look: "riche-jade",
               clock: .serif, .air(.habitWeek, .moonPhase, .clock, at: 1)),
        screen("depoli", tr("Verre dépoli"), .productivity, [.dark], photo: "wp-photo-soie-marine-1", pack: .midnight,
               look: "verre-depoli", .air(.tasks, .clock, .progress, at: 0)),
    ]
}

// MARK: - Drawing

/// The wallpaper of a Home Screen: the picture of the collection, or the drawing of the older ones.
struct SetupBackdrop: View {
    let setup: HomeSetup
    /// The full picture, to save it; the light one (536 px wide) is enough everywhere the screen is drawn smaller.
    var isFull = false

    var body: some View {
        if let photo = setup.photo {
            Image(isFull ? photo : photo + "-thumb")
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: SetupScreen.size.width, height: SetupScreen.size.height)
                .clipped()
                .accessibilityHidden(true)
        } else {
            SetupWallpaperView(wallpaper: setup.wallpaper)
        }
    }
}

/// The icons of the packs at the size of a Home Screen, kept small: the pictures are 512 px, a page shows twelve.
/// Decoded away from the screen (PDG, 2026-12-20: the Store froze about 2 s when opened, twenty 512 px icons per
/// Home Screen were decoded on the main thread). NSCache and UIImage(named:) are safe from any thread.
enum IconPackThumbs {
    nonisolated(unsafe) private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 24 * 1024 * 1024
        return cache
    }()

    static func cached(_ name: String) -> UIImage? { cache.object(forKey: name as NSString) }

    /// Decodes now, on the calling thread: for the pictures drawn by ImageRenderer, which can't wait.
    static func image(_ name: String) -> UIImage? {
        if let known = cached(name) { return known }
        let side: CGFloat = 186
        guard let full = UIImage(named: name) else { return nil }
        let small = full.preparingThumbnail(of: CGSize(width: side, height: side)) ?? full
        cache.setObject(small, forKey: name as NSString, cost: Int(side * side * 4))
        return small
    }

    /// Decodes away from the main thread.
    static func load(_ name: String) async -> UIImage? {
        if let known = cached(name) { return known }
        return await Task.detached(priority: .userInitiated) { image(name) }.value
    }

    /// Every icon of a Home Screen's pack, decoded away from the main thread before the screen is drawn.
    static func preload(_ setup: HomeSetup) async {
        guard let pack = setup.pack else { return }
        let apps = setup.dock + setup.rows.flatMap { row -> [SetupApp] in
            switch row {
            case .widgets: []
            case let .widgetAndApps(_, apps, _): apps
            case let .apps(apps): apps
            }
        }
        let names = Set(apps.compactMap { $0.packSymbol.map(pack.picture) })
        let missing = names.filter { cached($0) == nil }
        guard !missing.isEmpty else { return }
        await Task.detached(priority: .userInitiated) { for name in missing { _ = image(name) } }.value
    }
}

/// True where the view is drawn into a picture (ImageRenderer): the pack icons are then decoded at once.
private struct PackIconsNowKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    var drawsPackIconsNow: Bool {
        get { self[PackIconsNowKey.self] }
        set { self[PackIconsNowKey.self] = newValue }
    }
}

extension SetupApp {
    /// The icon that stands for the app in the packs.
    var packSymbol: IconPackSymbol? {
        switch self {
        case .phone: .phone
        case .messages: .message
        case .mail: .mail
        case .music: .music
        case .photos: .photos
        case .camera: .camera
        case .maps: .pin
        case .notes: .notes
        case .settings: .gear
        case .clock: .clock
        case .calendar: .calendar
        case .books: .book
        case .weather: .weather
        case .reminders: .tasks
        case .health: .heart
        case .fitness: .dumbbell
        case .wallet: .card
        case .web: .globe
        case .podcasts: .mic
        case .files: .folder
        default: nil
        }
    }
}

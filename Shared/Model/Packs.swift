import Foundation

/// A themed set of widgets installed in one tap from the Store, with a shared look.
/// The seasons of the Store: Halloween in October, Christmas in December.
enum StoreSeason: String, Hashable, CaseIterable {
    case halloween, christmas

    /// The season of the date, if any.
    static func current(_ now: Date = Date()) -> StoreSeason? {
        switch DateMath.calendar.component(.month, from: now) {
        case 10: .halloween
        case 12: .christmas
        default: nil
        }
    }
}

/// Where a pack sits in the Store: the everyday packs, the themed worlds, or a season's collection.
enum PackGroup: Hashable {
    case everyday, themed
    case seasonal(StoreSeason)
}

struct WidgetPack: Identifiable, Hashable {
    let id: String
    let name: String
    let tagline: String
    let symbol: String
    let themeID: ThemeID
    let accentHex: String
    let kinds: [WidgetKind]
    var group: PackGroup = .everyday
    /// A style of the Studio on every widget (`StyleCatalog`, 2026-12-20); nil: `themeID` and `accentHex`.
    var lookID: String?

    var look: StyleLook? { lookID.flatMap { StyleCatalog.look($0) } }
    var styleName: String { look?.name ?? ThemeCatalog.theme(themeID).name }

    var isPremium: Bool {
        look?.isPremium == true || ThemeCatalog.theme(themeID).isPremium || kinds.contains { !$0.isRetired && $0.isPremium }
            || !Palette.freeAccents.contains { $0.hex == accentHex }
    }

    /// The widgets shown as small ones in the Store (a few exist only in medium or large).
    func smallDesigns() -> [WidgetDesign] {
        designs().filter { $0.kind.families.contains(.systemSmall) }
    }

    func designs() -> [WidgetDesign] {
        kinds.filter { !$0.isRetired }.map { kind in
            var design = TemplateCatalog.template(for: kind)?.makeDesign() ?? WidgetDesign.starter(for: kind)
            design.name = kind.title
            design.themeID = themeID
            design.accentHex = accentHex
            design.background = .theme
            return look?.applied(to: design) ?? design
        }
    }
}

enum PackCatalog {
    static let all: [WidgetPack] = [
        WidgetPack(id: "morning", name: tr("Bien démarrer"), tagline: tr("Agenda, tâches et habitudes, dès le réveil."), symbol: "sunrise.fill",
                   themeID: .glass, accentHex: "8C6CFF", kinds: [.now, .morning, .upNext, .habitStreak, .tasks], lookID: "aura-aube"),
        WidgetPack(id: "student", name: tr("Étudiant"), tagline: tr("Cours, examens, devoirs et fiches de révision."), symbol: "graduationcap.fill",
                   themeID: .minimal, accentHex: "F2588F", kinds: [.nextClass, .nextExam, .assignments, .timetable, .flashcard, .semesterProgress]),
        WidgetPack(id: "athlete", name: tr("Sportif"), tagline: tr("Séance, séries, repos, calories et protéines."), symbol: "figure.strengthtraining.traditional",
                   themeID: .dark, accentHex: "FF6B57", kinds: [.todaysWorkout, .nextSet, .restTimer, .trainingStreak, .caloriesLeft, .proteinLeft], lookID: "sp-salle"),
        WidgetPack(id: "founder", name: tr("Entrepreneur"), tagline: tr("Chiffre d'affaires, objectif, bénéfice et MRR."), symbol: "briefcase.fill",
                   themeID: .elegant, accentHex: "F2A33A", kinds: [.revenueGoal, .revenueToday, .profit, .businessKPIs, .mrr, .businessDashboard], lookID: "riche-deco"),
        WidgetPack(id: "budget", name: tr("Budget serré"), tagline: tr("Reste du mois, dépenses rapides, factures et épargne."), symbol: "creditcard.fill",
                   themeID: .light, accentHex: "2F8F7A", kinds: [.budgetLeft, .quickExpense, .billsUpcoming, .savingsGoal, .subscriptions, .moneyDashboard]),
        WidgetPack(id: "traveler", name: tr("Voyageur"), tagline: tr("Départ, vol, hôtel, heure et devise sur place."), symbol: "airplane",
                   themeID: .aurora, accentHex: "3366FF", kinds: [.tripCountdown, .flight, .hotel, .tripProgress, .localTime, .currency], lookID: "vint-postale"),
        WidgetPack(id: "investor", name: tr("Investisseur"), tagline: tr("Portefeuille, répartition, cours et chiffres officiels."), symbol: "chart.line.uptrend.xyaxis",
                   themeID: .futuristic, accentHex: "3366FF", kinds: [.portfolio, .allocation, .watchlist, .marketOverview, .companySnapshot, .companyCompare], lookID: "prime-bourse"),
        WidgetPack(id: "calm", name: tr("Minimal"), tagline: tr("L'essentiel en noir et blanc, sans rien de plus."), symbol: "circle.lefthalf.filled",
                   themeID: .monochrome, accentHex: "6B7280", kinds: [.clock, .calendar, .progress, .weekView, .moonPhase, .note]),
        WidgetPack(id: "essentials", name: tr("L'essentiel"), tagline: tr("Heure, tâches, habitudes et dates."), symbol: "star.fill",
                   themeID: .minimal, accentHex: "2F8F7A", kinds: [.clock, .progress, .tasks, .habits, .calendar, .countdown]),
        WidgetPack(id: "nutrition", name: tr("Nutrition complète"), tagline: tr("Calories, macros, protéines, repas et semaine."), symbol: "fork.knife",
                   themeID: .glass, accentHex: "2F8F7A", kinds: [.caloriesLeft, .macros, .proteinLeft, .mealsToday, .nutritionWeek, .nextMeal], lookID: "aura-matcha"),
        WidgetPack(id: "habits", name: tr("Bonnes habitudes"), tagline: tr("Routine, eau, séries, taux de réussite et rythme du jour."), symbol: "leaf.fill",
                   themeID: .minimal, accentHex: "8C6CFF", kinds: [.habits, .habitWeek, .habitStreak, .habitRate, .progress, .moonPhase], lookID: "lilas-brume"),
        WidgetPack(id: "focus", name: tr("Concentration"), tagline: tr("Focus, travail profond, tâches et échéances."), symbol: "scope",
                   themeID: .futuristic, accentHex: "3366FF", kinds: [.focus, .deepWork, .deadline, .project, .tasks], lookID: "cyber-ion"),
        WidgetPack(id: "dates", name: tr("Dates importantes"), tagline: tr("Anniversaires, comptes à rebours et jours fériés."), symbol: "gift.fill",
                   themeID: .typography, accentHex: "F2588F", kinds: [.birthday, .countdown, .holiday, .calendar, .ageProgress, .note], lookID: "lait-fraise"),
        WidgetPack(id: "gym", name: tr("Salle de sport"), tagline: tr("Séance, volume, records et mois d'entraînement."), symbol: "dumbbell.fill",
                   themeID: .futuristic, accentHex: "FF6B57", kinds: [.todaysWorkout, .weeklyVolume, .personalRecords, .workoutMonth, .caloriesBurned, .nextSet], lookID: "sp-montre"),
        WidgetPack(id: "elegant", name: tr("Élégance"), tagline: tr("Serif et reflets dorés pour l'agenda et la journée."), symbol: "crown.fill",
                   themeID: .elegant, accentHex: "F2A33A", kinds: [.clock, .calendar, .upNext, .countdown, .note, .moonPhase], lookID: "luxe-phase-lune"),
        WidgetPack(id: "neon", name: tr("Néon"), tagline: tr("Heure, fuseaux, focus et crypto en cyan électrique."), symbol: "bolt.fill",
                   themeID: .futuristic, accentHex: "3366FF", kinds: [.clock, .worldClock, .focus, .crypto, .progress, .countdown], lookID: "cyber-neon-pluie"),
        WidgetPack(id: "retro", name: tr("Rétro"), tagline: tr("Papier chaud et typo ronde, pour tous les jours."), symbol: "camera.macro",
                   themeID: .retro, accentHex: "F2A33A", kinds: [.calendar, .progress, .countdown, .habits, .note, .moonPhase], lookID: "retro-seventies-fleur"),
        WidgetPack(id: "vivid", name: tr("Couleurs vives"), tagline: tr("Ta couleur en plein fond, sur six widgets."), symbol: "paintpalette.fill",
                   themeID: .colorful, accentHex: "F2588F", kinds: [.now, .tasks, .habits, .habitStreak, .budgetLeft, .trainingStreak], lookID: "neon-rose-bleu"),
        WidgetPack(id: "evening", name: tr("Bonne soirée"), tagline: tr("La lune, la journée qui s'achève et tes habitudes."), symbol: "moon.stars.fill",
                   themeID: .glass, accentHex: "8C6CFF", kinds: [.moonPhase, .habitStreak, .progress, .calendar, .note, .countdown], lookID: "nat-nuit"),
        WidgetPack(id: "crypto", name: tr("Crypto"), tagline: tr("Bitcoin, marché, portefeuille et plus forte variation."), symbol: "bitcoinsign.circle.fill",
                   themeID: .digital, accentHex: "2F8F7A", kinds: [.crypto, .marketOverview, .portfolio, .topMover, .watchlist, .allocation], lookID: "cyber-matrice"),
    ] + themedPacks + familyPacks + halloweenPacks + christmasPacks

    /// One world each: its own style, its own motif, its matching Home Screen.
    private static let themedPacks: [WidgetPack] = [
        WidgetPack(id: "space", name: tr("Espace"), tagline: tr("L'heure, la lune, l'année en points et le monde, sous les étoiles."), symbol: "sparkles",
                   themeID: .space, accentHex: "8C6CFF", kinds: [.clock, .moonPhase, .yearDots, .worldClock, .progress, .countdown], group: .themed, lookID: "cyber-orbite"),
        WidgetPack(id: "mars", name: tr("Mars"), tagline: tr("Heure, lune et compte à rebours, sur la planète rouge."), symbol: "globe.europe.africa.fill",
                   themeID: .mars, accentHex: "FF6B57", kinds: [.clock, .moonPhase, .calendar, .countdown, .focus, .progress], group: .themed, lookID: "nat-lave"),
        WidgetPack(id: "nature", name: tr("Nature"), tagline: tr("Habitudes, lune et calendrier, au cœur de la forêt."), symbol: "tree.fill",
                   themeID: .nature, accentHex: "2F8F7A", kinds: [.habits, .moonPhase, .calendar, .progress, .note, .countdown], group: .themed, lookID: "nat-foret"),
        WidgetPack(id: "plants", name: tr("Botanique"), tagline: tr("Habitudes, eau, séries et notes, comme un carnet de serre."), symbol: "leaf.fill",
                   themeID: .botanical, accentHex: "2F8F7A", kinds: [.habits, .weekView, .habitStreak, .habitRate, .note, .calendar], group: .themed, lookID: "nat-serre"),
        WidgetPack(id: "water", name: tr("Océan"), tagline: tr("Lune, heure et progression, au fil des vagues."), symbol: "water.waves",
                   themeID: .ocean, accentHex: "3366FF", kinds: [.moonPhase, .clock, .progress, .calendar, .countdown, .note], group: .themed, lookID: "nat-ocean"),
    ]

    /// Halloween: heroes of the night and dark, mysterious moods (colours and motifs only).
    /// A pack per family of styles (2026-12-20), so that every look of the Studio has its set. « Nature » has its own above.
    private static let familyPacks: [WidgetPack] = [
        family("aura", "aura-iris", "sparkle", [.habitStreak, .moonPhase, .calendar, .countdown, .note, .clock]),
        family("prime", "prime-cobalt", "creditcard.fill", [.budgetLeft, .savingsGoal, .netWorth, .subscriptions, .billsUpcoming, .quickExpense]),
        family("luxe", "luxe-guilloche", "crown.fill", [.clock, .calendar, .countdown, .moonPhase, .upNext, .progress]),
        family("riche", "riche-velours", "diamond.fill", [.countdown, .birthday, .clock, .note, .calendar, .holiday]),
        family("chrome", "chrome-liquide", "circle.hexagongrid.fill", [.portfolio, .crypto, .topMover, .allocation, .watchlist, .marketOverview]),
        family("verre", "verre-fume", "square.on.square", [.clock, .progress, .weekView, .focus, .tasks, .deadline]),
        family("girl", "coquette-ruban", "heart.fill", [.birthday, .countdown, .habits, .note, .calendar, .habitStreak]),
        family("rose", "nuage-doux", "cloud.fill", [.caloriesLeft, .proteinLeft, .macros, .nextMeal, .nutritionWeek, .mealsToday]),
        family("pixel", "pixel-8bit", "square.grid.3x3.fill", [.focus, .clock, .countdown, .habitStreak, .tasks, .progress]),
        family("gaming", "jeu-rgb", "gamecontroller.fill", [.nextSet, .trainingStreak, .personalRecords, .restTimer, .todaysWorkout, .weeklyVolume]),
        family("cyberpunk", "cyber-terminal", "cpu.fill", [.crypto, .worldClock, .focus, .portfolio, .clock, .countdown]),
        family("y2k", "y2k-holo", "opticaldisc.fill", [.countdown, .birthday, .clock, .habitStreak, .calendar, .note]),
        family("vintage", "vint-sepia", "book.closed.fill", [.note, .calendar, .flashcard, .nextExam, .gradeAverage, .studyHours]),
        family("retro", "retro-flipclock", "radio.fill", [.clock, .calendar, .progress, .countdown, .weekView, .worldClock]),
        family("neon", "neon-enseigne", "lightbulb.fill", [.countdown, .clock, .moonPhase, .focus, .progress, .habitStreak]),
        family("minimal", "mini-ivoire-or", "circle", [.clock, .calendar, .progress, .tasks, .weekView, .countdown]),
        family("brutal", "brut-klein", "square.fill", [.deadline, .tasks, .focus, .project, .progress, .countdown]),
        family("illustration", "ill-vecteur", "pencil.and.outline", [.nextClass, .nextExam, .assignments, .flashcard, .semesterProgress, .timetable]),
        family("sport", "sp-stade", "sportscourt.fill", [.todaysWorkout, .nextSet, .trainingStreak, .caloriesBurned, .weeklyVolume, .personalRecords]),
    ]

    private static func family(_ id: String, _ lookID: String, _ symbol: String, _ kinds: [WidgetKind]) -> WidgetPack {
        let look = StyleCatalog.look(lookID)
        return WidgetPack(id: "family-\(id)", name: StyleCatalog.families.first { $0.id == id }?.name ?? "",
                          tagline: tr("Six widgets dans le style « \(look?.name ?? "") »."), symbol: symbol,
                          themeID: look?.themeID ?? .dark, accentHex: look?.accentHex ?? Palette.defaultAccent, kinds: kinds,
                          group: .themed, lookID: lookID)
    }

    private static let halloweenPacks: [WidgetPack] = [
        WidgetPack(id: "hero-cape", name: tr("Cape héroïque"), tagline: tr("Séance, séries, records et calories, en bleu, rouge et or."), symbol: "bolt.shield.fill",
                   themeID: .heroic, accentHex: "E5484D", kinds: [.todaysWorkout, .nextSet, .personalRecords, .trainingStreak, .caloriesBurned, .weeklyVolume],
                   group: .seasonal(.halloween)),
        WidgetPack(id: "night-watch", name: tr("Justicier de la nuit"), tagline: tr("L'heure, ce qui vient et ta concentration, sur la ville endormie."),
                   symbol: "moon.fill", themeID: .vigilante, accentHex: "F2A33A", kinds: [.clock, .calendar, .upNext, .focus, .tasks, .moonPhase],
                   group: .seasonal(.halloween)),
        WidgetPack(id: "city-web", name: tr("Toile urbaine"), tagline: tr("Cours, devoirs, ce qui vient et compte à rebours, tissés serré."), symbol: "circle.hexagongrid.fill",
                   themeID: .webSlinger, accentHex: "3366FF", kinds: [.nextClass, .assignments, .upNext, .countdown, .note, .tasks],
                   group: .seasonal(.halloween)),
        WidgetPack(id: "dark-jest", name: tr("Farce sombre"), tagline: tr("Compte à rebours, lune, note et compteur, avec un sourire inquiétant."), symbol: "theatermasks.fill",
                   themeID: .jester, accentHex: "8C6CFF", kinds: [.countdown, .moonPhase, .note, .counter, .clock, .progress],
                   group: .seasonal(.halloween)),
        WidgetPack(id: "pumpkin-night", name: tr("Nuit des citrouilles"), tagline: tr("Le compte à rebours d'Halloween et la lune du soir."), symbol: "moon.stars.fill",
                   themeID: .pumpkin, accentHex: "F2A33A", kinds: [.countdown, .moonPhase, .progress, .calendar, .clock, .note],
                   group: .seasonal(.halloween)),
    ]

    /// Christmas, from the start of December.
    private static let christmasPacks: [WidgetPack] = [
        WidgetPack(id: "christmas-eve", name: tr("Veillée de Noël"), tagline: tr("Le compte à rebours de Noël, le calendrier et les jours fériés."), symbol: "gift.fill",
                   themeID: .christmas, accentHex: "E5484D", kinds: [.countdown, .calendar, .holiday, .clock, .note, .moonPhase],
                   group: .seasonal(.christmas)),
        WidgetPack(id: "snow-night", name: tr("Nuit de neige"), tagline: tr("Lune, heure et calendrier, sous les flocons."), symbol: "snowflake",
                   themeID: .snowfall, accentHex: "3366FF", kinds: [.moonPhase, .clock, .calendar, .countdown, .yearDots, .note],
                   group: .seasonal(.christmas)),
    ]

    /// The packs that stay in the Store all year, outside the themed worlds.
    static var everyday: [WidgetPack] { all.filter { $0.group == .everyday } }

    /// The themed worlds: space, Mars, nature, plants, water.
    static var themed: [WidgetPack] { all.filter { $0.group == .themed } }

    /// A season's collection, kept apart from the packs of all year.
    static func seasonal(_ season: StoreSeason) -> [WidgetPack] {
        all.filter { $0.group == .seasonal(season) }
    }

    static func pack(_ id: String) -> WidgetPack? {
        all.first { $0.id == id }
    }
}

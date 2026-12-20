import SwiftUI
import WidgetKit

/// A complete, ready-made screen: a wallpaper, Ardane widgets placed as on a real iPhone,
/// app icons in the same mood and a matching Lock Screen. Shown in the Store, installed in one tap.
struct HomeSetup: Identifiable {
    let id: String
    let name: String
    let tagline: String
    let tags: [SetupTag]
    let wallpaper: SetupWallpaper
    let icons: SetupIconStyle
    /// Home Screen rows, top to bottom.
    let rows: [SetupRow]
    let dock: [SetupApp]
    let lock: SetupLock
    /// A « photo » wallpaper of the collection (`WallpaperCatalog`); nil: the drawn `wallpaper`.
    var photo: String?
    /// The color of the labels on a light photo (nil: a dark photo, white labels).
    var photoInk: String?
    /// The pack the icons come from (`IconPack`); nil: the drawn `icons`.
    var pack: IconPack?

    /// Every widget of the setup, Home Screen first, one per kind.
    var widgets: [SetupWidget] {
        var seen: Set<WidgetKind> = []
        var result: [SetupWidget] = []
        for widget in rows.flatMap(\.widgets) + lock.allWidgets where !seen.contains(widget.kind) {
            seen.insert(widget.kind)
            result.append(widget)
        }
        return result
    }

    var homeWidgets: [SetupWidget] { widgets.filter { !$0.family.isAccessory } }
    var lockOnlyWidgets: [SetupWidget] { widgets.filter(\.family.isAccessory) }

    func designs() -> [WidgetDesign] { widgets.map { $0.makeDesign() } }

    var isPremium: Bool {
        designs().contains(where: \.usesPremiumFeatures) || pack?.isPremium == true
            || homeWidgets.contains { $0.look.flatMap { StyleCatalog.look($0) }?.isPremium == true }
            || WallpaperCatalog.all.contains { $0.isPremium && $0.style == .photo(photo ?? "") }
    }

    var isLight: Bool { photo == nil ? wallpaper.isLight : photoInk != nil }
    var darkInk: String { photo == nil ? wallpaper.darkInk : photoInk ?? "1C1C1E" }
    var wallpaperTitle: String {
        guard let photo else { return wallpaper.title }
        return WallpaperCatalog.all.first { $0.style == .photo(photo) }?.name ?? name
    }
    /// The icon pack that goes with the screen.
    var matchingPack: IconPack { pack ?? IconPack.matching(wallpaper) }

    /// Colors of the text drawn on the wallpaper (icon labels, clock, status bar).
    var ink: Color { isLight ? Color(hex: darkInk) : .white }
}

enum SetupTag: String, CaseIterable, Identifiable {
    case minimal, dark, light, colorful, pastel, productivity, fitness, study, travel, money, wellbeing
    var id: String { rawValue }

    var title: String {
        switch self {
        case .minimal: tr("minimal")
        case .dark: tr("sombre")
        case .light: tr("clair")
        case .colorful: tr("coloré")
        case .pastel: tr("pastel")
        case .productivity: tr("productivité")
        case .fitness: tr("sport")
        case .study: tr("études")
        case .travel: tr("voyage")
        case .money: tr("finances")
        case .wellbeing: tr("bien-être")
        }
    }
}

/// One widget placed in a setup, at the size it is shown.
struct SetupWidget {
    let kind: WidgetKind
    let family: WidgetFamily
    let theme: ThemeID
    let accent: String
    var template: String?
    /// A style of the Studio over the whole widget (`StyleCatalog`); never on the Lock Screen, which iOS draws in its colors.
    var look: String?

    func makeDesign() -> WidgetDesign {
        var design = template.flatMap { TemplateCatalog.template($0) }.map { $0.makeDesign() }
            ?? TemplateCatalog.template(for: kind)?.makeDesign()
            ?? WidgetDesign.starter(for: kind)
        design.kind = kind
        design.name = kind.title
        design.themeID = theme
        design.accentHex = accent
        design.background = .theme
        design.font = .theme
        if !family.isAccessory, let look = look.flatMap({ StyleCatalog.look($0) }) { return look.applied(to: design) }
        return design
    }
}

enum SetupRow {
    /// Two small widgets, one medium or one large.
    case widgets([SetupWidget])
    /// A small widget and four app icons in a square, on either side.
    case widgetAndApps(SetupWidget, [SetupApp], widgetFirst: Bool)
    /// A row of four app icons.
    case apps([SetupApp])

    var widgets: [SetupWidget] {
        switch self {
        case let .widgets(widgets): widgets
        case let .widgetAndApps(widget, _, _): [widget]
        case .apps: []
        }
    }
}

struct SetupLock {
    /// Next to the date, above the clock.
    var inline: SetupWidget?
    /// Below the clock: up to four circular widgets, or rectangular ones (each counts for two).
    var widgets: [SetupWidget]
    var clockDesign: Font.Design = .default
    var clockWeight: Font.Weight = .semibold

    var allWidgets: [SetupWidget] { widgets + [inline].compactMap { $0 } }
}

/// A generic app for the icons around the widgets (no brand, no real app icon).
struct SetupApp: Hashable {
    let name: String
    let symbol: String

    static let phone = SetupApp(name: tr("Téléphone"), symbol: "phone.fill")
    static let messages = SetupApp(name: tr("Messages"), symbol: "message.fill")
    static let mail = SetupApp(name: tr("Mail"), symbol: "envelope.fill")
    static let music = SetupApp(name: tr("Musique"), symbol: "music.note")
    static let photos = SetupApp(name: tr("Photos"), symbol: "photo.on.rectangle.angled")
    static let camera = SetupApp(name: tr("Caméra"), symbol: "camera.fill")
    static let maps = SetupApp(name: tr("Plans"), symbol: "map.fill")
    static let notes = SetupApp(name: tr("Notes", context: "app"), symbol: "note.text")
    static let settings = SetupApp(name: tr("Réglages"), symbol: "gearshape.fill")
    static let clock = SetupApp(name: tr("Horloge"), symbol: "clock.fill")
    static let calendar = SetupApp(name: tr("Calendrier"), symbol: "calendar")
    static let books = SetupApp(name: tr("Livres"), symbol: "book.fill")
    static let weather = SetupApp(name: tr("Météo"), symbol: "cloud.sun.fill")
    static let reminders = SetupApp(name: tr("Rappels"), symbol: "checklist")
    static let health = SetupApp(name: tr("Santé"), symbol: "heart.fill")
    static let fitness = SetupApp(name: tr("Forme"), symbol: "figure.run")
    static let wallet = SetupApp(name: tr("Cartes", context: "app"), symbol: "creditcard.fill")
    static let web = SetupApp(name: tr("Web"), symbol: "globe")
    static let podcasts = SetupApp(name: tr("Podcasts"), symbol: "mic.fill")
    static let files = SetupApp(name: tr("Fichiers"), symbol: "folder.fill")
    static let tessera = SetupApp(name: tr("Ardane"), symbol: "")
}

enum SetupIconStyle {
    /// Translucent white tiles, white symbols.
    case glass
    /// Near-black tiles, colored symbols.
    case tinted(String)
    case solid(background: String, symbol: String)
    case gradient([String], symbol: String)
}

enum SetupWallpaper: String, CaseIterable {
    case midnight, cream, aurora, topography, synthwave, dunes, jade, pastel, graphite, paper, bureau, bauhaus
    case ocean, forest, sunset, terrazzo, nebula, seventies

    var isLight: Bool {
        switch self {
        case .cream, .topography, .dunes, .pastel, .paper, .bauhaus, .terrazzo, .seventies: true
        default: false
        }
    }

    /// Ink for text drawn on a light wallpaper.
    var darkInk: String {
        switch self {
        case .cream: "3B2F22"
        case .topography: "2E3A26"
        case .dunes: "4A2616"
        case .pastel: "4A2E40"
        case .paper: "1E2A44"
        case .bauhaus: "3A1F1A"
        case .terrazzo: "3A2E2A"
        case .seventies: "4A2616"
        default: "1C1C1E"
        }
    }

    var title: String {
        switch self {
        case .midnight: tr("Nuit étoilée")
        case .cream: tr("Soleil crème")
        case .aurora: tr("Aurore boréale")
        case .topography: tr("Courbes de niveau")
        case .synthwave: tr("Rétro néon")
        case .dunes: tr("Dunes")
        case .jade: tr("Mosaïque jade")
        case .pastel: tr("Brume pastel")
        case .graphite: tr("Graphite")
        case .paper: tr("Papier pointillé")
        case .bureau: tr("Art déco")
        case .bauhaus: tr("Formes")
        case .ocean: tr("Océan")
        case .forest: tr("Forêt de pins")
        case .sunset: tr("Crépuscule")
        case .terrazzo: tr("Terrazzo")
        case .nebula: tr("Nébuleuse")
        case .seventies: tr("Arcs seventies")
        }
    }
}

// MARK: - Catalog

enum HomeSetupCatalog {
    private static func small(_ kind: WidgetKind, _ theme: ThemeID, _ accent: String, _ template: String? = nil) -> SetupWidget {
        SetupWidget(kind: kind, family: .systemSmall, theme: theme, accent: accent, template: template)
    }

    private static func medium(_ kind: WidgetKind, _ theme: ThemeID, _ accent: String, _ template: String? = nil) -> SetupWidget {
        SetupWidget(kind: kind, family: .systemMedium, theme: theme, accent: accent, template: template)
    }

    private static func circular(_ kind: WidgetKind, _ template: String? = nil) -> SetupWidget {
        SetupWidget(kind: kind, family: .accessoryCircular, theme: .minimal, accent: Palette.defaultAccent, template: template)
    }

    private static func rectangular(_ kind: WidgetKind, _ template: String? = nil) -> SetupWidget {
        SetupWidget(kind: kind, family: .accessoryRectangular, theme: .minimal, accent: Palette.defaultAccent, template: template)
    }

    private static func inline(_ kind: WidgetKind) -> SetupWidget {
        SetupWidget(kind: kind, family: .accessoryInline, theme: .minimal, accent: Palette.defaultAccent)
    }

    /// The Home Screens of before the 2026-12-20, drawn in code: no longer in the Store (`all`, HomeSetupCollection.swift),
    /// kept for the ads made with them (`AdExport`).
    static let classics: [HomeSetup] = [
        HomeSetup(
            id: "creme", name: tr("Crème"), tagline: tr("Des tons chauds et l'essentiel de la journée, sans bruit."),
            tags: [.light, .minimal], wallpaper: .cream,
            icons: .solid(background: "FBF7EF", symbol: "8A6F55"),
            rows: [
                .widgets([medium(.progress, .light, "F2A33A", "progress-year")]),
                .widgets([small(.weekView, .light, "F2A33A"), small(.note, .light, "F2A33A", "note-quote")]),
                .widgetAndApps(small(.countdown, .light, "F2A33A", "countdown-holidays"), [.photos, .camera, .maps, .weather], widgetFirst: true),
            ],
            dock: [.phone, .messages, .web, .music],
            lock: SetupLock(widgets: [rectangular(.progress, "progress-year"), circular(.countdown, "countdown-holidays")])
        ),
        HomeSetup(
            id: "aurore", name: tr("Aurore"), tagline: tr("Des dégradés boréals pour les habitudes et la lune."),
            tags: [.colorful, .dark, .wellbeing], wallpaper: .aurora, icons: .glass,
            rows: [
                .widgets([medium(.now, .aurora, "3366FF")]),
                .widgets([small(.moonPhase, .glass, "8C6CFF"), small(.habitStreak, .aurora, "3366FF")]),
                .widgetAndApps(small(.habitStreak, .aurora, "3366FF"), [.health, .fitness, .music, .podcasts], widgetFirst: false),
            ],
            dock: [.phone, .messages, .web, .camera],
            lock: SetupLock(widgets: [circular(.moonPhase), circular(.habitStreak), circular(.progress, "progress-day")])
        ),
        HomeSetup(
            id: "graphite", name: tr("Graphite"), tagline: tr("Noir, blanc et rien d'autre. L'heure, la journée, la semaine."),
            tags: [.dark, .minimal], wallpaper: .graphite,
            icons: .solid(background: "1C1C1E", symbol: "FFFFFF"),
            rows: [
                .widgets([small(.clock, .monochrome, "6B7280"), small(.progress, .monochrome, "6B7280", "progress-day")]),
                .widgets([medium(.weekView, .monochrome, "6B7280")]),
                .widgetAndApps(small(.counter, .monochrome, "6B7280"), [.phone, .clock, .notes, .settings], widgetFirst: false),
            ],
            dock: [.messages, .mail, .web, .music],
            lock: SetupLock(widgets: [circular(.progress, "progress-day"), circular(.counter), circular(.countdown)], clockWeight: .light)
        ),
        HomeSetup(
            id: "neon", name: tr("Néon"), tagline: tr("Focus, échéances et fuseaux, en cyan électrique."),
            tags: [.dark, .colorful, .productivity], wallpaper: .synthwave, icons: .tinted("22E6FF"),
            rows: [
                .widgets([small(.focus, .futuristic, "3366FF", "focus-futuristic"), small(.deadline, .futuristic, "3366FF")]),
                .widgets([medium(.worldClock, .futuristic, "3366FF", "world-futuristic")]),
                .widgetAndApps(small(.crypto, .digital, "3366FF"), [.web, .settings, .calendar, .clock], widgetFirst: false),
            ],
            dock: [.phone, .messages, .music, .camera],
            lock: SetupLock(widgets: [circular(.focus), circular(.deadline), circular(.progress, "progress-day"), circular(.counter)],
                            clockDesign: .monospaced, clockWeight: .light)
        ),
        HomeSetup(
            id: "topographie", name: tr("Topographie"), tagline: tr("Lune et habitudes sur des courbes de niveau."),
            tags: [.light, .minimal, .wellbeing], wallpaper: .topography,
            icons: .solid(background: "F4F6EF", symbol: "5E7A3A"),
            rows: [
                .widgets([small(.progress, .light, "7FA33A", "progress-day"), small(.moonPhase, .light, "7FA33A")]),
                .widgets([medium(.calendar, .light, "7FA33A")]),
                .widgetAndApps(small(.habits, .light, "7FA33A"), [.maps, .weather, .camera, .notes], widgetFirst: true),
            ],
            dock: [.phone, .messages, .web, .photos],
            lock: SetupLock(widgets: [rectangular(.progress, "progress-day"), circular(.moonPhase)])
        ),
        HomeSetup(
            id: "minuit", name: tr("Minuit"), tagline: tr("Or et bleu nuit, serif et étoiles : ton agenda en élégance."),
            tags: [.dark], wallpaper: .midnight,
            icons: .solid(background: "13203A", symbol: "C8A15A"),
            rows: [
                .widgets([small(.clock, .elegant, "F2A33A"), small(.calendar, .elegant, "F2A33A")]),
                .widgets([medium(.upNext, .elegant, "F2A33A", "upnext-elegant")]),
                .widgetAndApps(small(.moonPhase, .elegant, "F2A33A"), [.notes, .books, .podcasts, .settings], widgetFirst: false),
            ],
            dock: [.phone, .messages, .web, .music],
            lock: SetupLock(widgets: [circular(.moonPhase), circular(.progress, "progress-day"), circular(.countdown)],
                            clockDesign: .serif, clockWeight: .regular)
        ),
        HomeSetup(
            id: "etudes", name: tr("Études"), tagline: tr("Cours, examens et priorités sur papier pointillé."),
            tags: [.light, .study, .productivity], wallpaper: .paper,
            icons: .solid(background: "FFFFFF", symbol: "3366FF"),
            rows: [
                .widgets([small(.nextClass, .light, "3366FF"), small(.nextExam, .light, "3366FF")]),
                .widgets([medium(.tasks, .light, "3366FF")]),
                .widgetAndApps(small(.semesterProgress, .light, "3366FF"), [.books, .notes, .calendar, .reminders], widgetFirst: true),
            ],
            dock: [.phone, .messages, .web, .files],
            lock: SetupLock(inline: inline(.nextClass), widgets: [rectangular(.tasks), circular(.nextExam), circular(.semesterProgress)])
        ),
        HomeSetup(
            id: "jade", name: tr("Jade"), tagline: tr("Calories, séance et régularité, aux couleurs d'Ardane."),
            tags: [.colorful, .fitness], wallpaper: .jade,
            icons: .gradient(["3FB39A", "1F6B5A"], symbol: "FFFFFF"),
            rows: [
                .widgets([small(.caloriesLeft, .colorful, "2F8F7A"), small(.macros, .dark, "2F8F7A")]),
                .widgets([medium(.todaysWorkout, .dark, "2F8F7A")]),
                .widgetAndApps(small(.trainingStreak, .colorful, "2F8F7A"), [.health, .fitness, .music, .tessera], widgetFirst: false),
            ],
            dock: [.phone, .messages, .web, .camera],
            lock: SetupLock(widgets: [circular(.caloriesLeft), circular(.trainingStreak), rectangular(.nextSet)], clockWeight: .bold)
        ),
        HomeSetup(
            id: "dune", name: tr("Dune"), tagline: tr("Le départ, le vol et l'heure sur place, au soleil couchant."),
            tags: [.light, .travel, .colorful], wallpaper: .dunes,
            icons: .solid(background: "F9E6D2", symbol: "B5532C"),
            rows: [
                .widgets([small(.tripCountdown, .retro, "F2A33A", "trip-aurora"), small(.localTime, .retro, "F2A33A")]),
                .widgets([medium(.flight, .retro, "F2A33A")]),
                .widgetAndApps(small(.currency, .retro, "F2A33A"), [.maps, .camera, .photos, .wallet], widgetFirst: true),
            ],
            dock: [.phone, .messages, .web, .music],
            lock: SetupLock(inline: inline(.localTime), widgets: [circular(.tripCountdown, "trip-aurora"), rectangular(.flight)],
                            clockDesign: .rounded, clockWeight: .bold)
        ),
        HomeSetup(
            id: "pastel", name: tr("Pastel"), tagline: tr("Une brume rose et lilas pour les dates qui comptent."),
            tags: [.pastel, .light], wallpaper: .pastel,
            icons: .gradient(["FFE1E8", "E6DDFF"], symbol: "A0567A"),
            rows: [
                .widgets([small(.countdown, .typography, "F2588F", "countdown-birthday"), small(.birthday, .glass, "F2588F")]),
                .widgets([medium(.note, .typography, "F2588F", "note-reminder")]),
                .widgetAndApps(small(.habitStreak, .glass, "F2588F"), [.photos, .messages, .music, .calendar], widgetFirst: true),
            ],
            dock: [.phone, .mail, .web, .camera],
            lock: SetupLock(widgets: [circular(.birthday), circular(.habitStreak), circular(.countdown, "countdown-birthday"), circular(.moonPhase)],
                            clockDesign: .serif, clockWeight: .medium)
        ),
        HomeSetup(
            id: "bureau", name: tr("Bureau"), tagline: tr("Ventes, MRR et portefeuille, façon art déco."),
            tags: [.dark, .money], wallpaper: .bureau, icons: .tinted("C8A15A"),
            rows: [
                .widgets([small(.revenueToday, .elegant, "F2A33A"), small(.mrr, .elegant, "F2A33A")]),
                .widgets([medium(.businessDashboard, .elegant, "F2A33A")]),
                .widgetAndApps(small(.portfolio, .elegant, "F2A33A"), [.mail, .calendar, .wallet, .files], widgetFirst: false),
            ],
            dock: [.phone, .messages, .web, .notes],
            lock: SetupLock(widgets: [rectangular(.revenueToday), rectangular(.portfolio)], clockDesign: .serif, clockWeight: .regular)
        ),
        HomeSetup(
            id: "corail", name: tr("Corail"), tagline: tr("Ton budget en grandes formes colorées."),
            tags: [.colorful, .light, .money], wallpaper: .bauhaus,
            icons: .solid(background: "FFFFFF", symbol: "FF6B57"),
            rows: [
                .widgets([small(.budgetLeft, .colorful, "FF6B57"), small(.savingsGoal, .light, "FF6B57")]),
                .widgets([medium(.spendingByCategory, .light, "FF6B57")]),
                .widgetAndApps(small(.quickExpense, .colorful, "FF6B57"), [.wallet, .maps, .messages, .photos], widgetFirst: true),
            ],
            dock: [.phone, .mail, .web, .camera],
            lock: SetupLock(widgets: [rectangular(.budgetLeft), rectangular(.billsUpcoming)], clockDesign: .rounded, clockWeight: .bold)
        ),
        HomeSetup(
            id: "ocean", name: tr("Océan"), tagline: tr("L'eau, le ciel et tes habitudes, en bleu profond."),
            tags: [.dark, .wellbeing], wallpaper: .ocean, icons: .glass,
            rows: [
                .widgets([small(.moonPhase, .glass, "3366FF"), small(.habitStreak, .glass, "3366FF")]),
                .widgets([medium(.habitWeek, .glass, "3366FF")]),
                .widgetAndApps(small(.moonPhase, .glass, "3366FF"), [.health, .music, .podcasts, .weather], widgetFirst: true),
            ],
            dock: [.phone, .messages, .web, .camera],
            lock: SetupLock(widgets: [circular(.habitStreak), circular(.moonPhase), rectangular(.progress, "progress-day")], clockDesign: .rounded, clockWeight: .medium)
        ),
        HomeSetup(
            id: "foret", name: tr("Forêt"), tagline: tr("Ton mois d'entraînement, à l'ombre des pins."),
            tags: [.dark, .fitness], wallpaper: .forest,
            icons: .solid(background: "1E3326", symbol: "A8D08D"),
            rows: [
                .widgets([medium(.workoutMonth, .dark, "7FA33A")]),
                .widgets([small(.trainingStreak, .dark, "7FA33A"), small(.caloriesBurned, .dark, "7FA33A")]),
                .widgetAndApps(small(.nextSet, .dark, "7FA33A"), [.fitness, .health, .maps, .music], widgetFirst: false),
            ],
            dock: [.phone, .messages, .web, .camera],
            lock: SetupLock(widgets: [circular(.trainingStreak), rectangular(.nextSet)], clockWeight: .bold)
        ),
        HomeSetup(
            id: "crepuscule", name: tr("Crépuscule"), tagline: tr("Le coucher du soleil, la semaine et ce qui t'attend."),
            tags: [.colorful, .dark, .travel], wallpaper: .sunset, icons: .glass,
            rows: [
                .widgets([small(.moonPhase, .glass, "F2588F"), small(.countdown, .glass, "F2588F", "countdown-holidays")]),
                .widgets([medium(.calendar, .glass, "F2588F")]),
                .widgetAndApps(small(.note, .glass, "F2588F", "note-quote"), [.photos, .camera, .maps, .music], widgetFirst: true),
            ],
            dock: [.phone, .messages, .web, .mail],
            lock: SetupLock(widgets: [rectangular(.progress, "progress-day"), circular(.countdown, "countdown-holidays")], clockDesign: .rounded)
        ),
        HomeSetup(
            id: "terrazzo", name: tr("Terrazzo"), tagline: tr("Tâches, priorités et focus sur des éclats de couleur."),
            tags: [.light, .colorful, .productivity], wallpaper: .terrazzo,
            icons: .solid(background: "FFFFFF", symbol: "E4533D"),
            rows: [
                .widgets([medium(.tasks, .light, "FF6B57")]),
                .widgets([small(.deadline, .light, "FF6B57"), small(.focus, .colorful, "FF6B57")]),
                .widgetAndApps(small(.counter, .light, "FF6B57"), [.notes, .calendar, .reminders, .files], widgetFirst: true),
            ],
            dock: [.phone, .messages, .web, .mail],
            lock: SetupLock(widgets: [rectangular(.tasks), circular(.focus), circular(.counter)], clockDesign: .rounded, clockWeight: .bold)
        ),
        HomeSetup(
            id: "nebuleuse", name: tr("Nébuleuse"), tagline: tr("Portefeuille, crypto et marché, sous les étoiles."),
            tags: [.dark, .money, .colorful], wallpaper: .nebula, icons: .tinted("B69CFF"),
            rows: [
                .widgets([small(.crypto, .futuristic, "8C6CFF"), small(.topMover, .futuristic, "8C6CFF")]),
                .widgets([medium(.portfolio, .futuristic, "8C6CFF")]),
                .widgetAndApps(small(.marketOverview, .futuristic, "8C6CFF"), [.web, .wallet, .notes, .settings], widgetFirst: false),
            ],
            dock: [.phone, .messages, .mail, .music],
            lock: SetupLock(widgets: [rectangular(.portfolio), rectangular(.crypto)], clockDesign: .monospaced, clockWeight: .light)
        ),
        HomeSetup(
            id: "seventies", name: tr("Seventies"), tagline: tr("Cours, fiches et heures d'étude, en arcs rétro."),
            tags: [.light, .study, .colorful], wallpaper: .seventies,
            icons: .solid(background: "FFF3E0", symbol: "C0602A"),
            rows: [
                .widgets([small(.nextClass, .retro, "F2A33A"), small(.flashcard, .retro, "F2A33A", "flashcard-retro")]),
                .widgets([medium(.studyHours, .retro, "F2A33A")]),
                .widgetAndApps(small(.gradeAverage, .retro, "F2A33A"), [.books, .notes, .calendar, .files], widgetFirst: true),
            ],
            dock: [.phone, .messages, .web, .music],
            lock: SetupLock(inline: inline(.nextClass), widgets: [rectangular(.nextClass), circular(.nextExam), circular(.semesterProgress)],
                            clockDesign: .rounded, clockWeight: .heavy)
        ),
        // The themed worlds: the Home Screen of each pack of « Packs thématiques ».
        HomeSetup(
            id: "espace", name: tr("Espace"), tagline: tr("Poussière d'étoiles, lune et fuseaux horaires, en argent lunaire."),
            tags: [.dark, .minimal], wallpaper: .midnight, icons: .tinted("E9ECF5"),
            rows: [
                .widgets([medium(.yearDots, .space, "8C6CFF")]),
                .widgets([small(.clock, .space, "8C6CFF"), small(.moonPhase, .space, "8C6CFF")]),
                .widgetAndApps(small(.worldClock, .space, "8C6CFF"), [.clock, .weather, .photos, .maps], widgetFirst: false),
            ],
            dock: [.phone, .messages, .web, .music],
            lock: SetupLock(widgets: [circular(.moonPhase), circular(.progress, "progress-day"), circular(.countdown)], clockWeight: .light)
        ),
        HomeSetup(
            id: "mars", name: tr("Mars"), tagline: tr("Rouille et poussière : l'heure, la lune et le compte à rebours de la planète rouge."),
            tags: [.dark, .colorful], wallpaper: .sunset, icons: .tinted("FFB27A"),
            rows: [
                .widgets([medium(.progress, .mars, "FF6B57", "progress-year")]),
                .widgets([small(.clock, .mars, "FF6B57"), small(.moonPhase, .mars, "FF6B57")]),
                .widgetAndApps(small(.countdown, .mars, "FF6B57"), [.maps, .camera, .photos, .weather], widgetFirst: true),
            ],
            dock: [.phone, .messages, .web, .music],
            lock: SetupLock(widgets: [circular(.countdown), circular(.focus), circular(.progress, "progress-day")], clockWeight: .bold)
        ),
        HomeSetup(
            id: "nature", name: tr("Nature"), tagline: tr("Feuillage et lumière verte : la lune, le calendrier et tes habitudes."),
            tags: [.dark, .wellbeing], wallpaper: .forest, icons: .tinted("B8E07A"),
            rows: [
                .widgets([medium(.calendar, .nature, "2F8F7A")]),
                .widgets([small(.moonPhase, .nature, "2F8F7A"), small(.progress, .nature, "2F8F7A", "progress-day")]),
                .widgetAndApps(small(.habits, .nature, "2F8F7A"), [.health, .fitness, .maps, .camera], widgetFirst: false),
            ],
            dock: [.phone, .messages, .web, .music],
            lock: SetupLock(widgets: [rectangular(.progress, "progress-day"), circular(.moonPhase)], clockDesign: .serif)
        ),
        HomeSetup(
            id: "botanique", name: tr("Botanique"), tagline: tr("Un carnet de serre : habitudes, eau, calendrier et notes."),
            tags: [.wellbeing, .minimal], wallpaper: .jade,
            icons: .solid(background: "EFF5E6", symbol: "3E7B4F"),
            rows: [
                .widgets([small(.habits, .botanical, "2F8F7A"), small(.habitStreak, .botanical, "2F8F7A")]),
                .widgets([medium(.calendar, .botanical, "2F8F7A")]),
                .widgetAndApps(small(.note, .botanical, "2F8F7A"), [.notes, .reminders, .health, .photos], widgetFirst: true),
            ],
            dock: [.phone, .messages, .web, .music],
            lock: SetupLock(widgets: [circular(.habitStreak), circular(.moonPhase)], clockDesign: .serif)
        ),
        HomeSetup(
            id: "vagues", name: tr("Océan profond"), tagline: tr("Bleu abyssal et vagues : les habitudes, le calendrier et la lune."),
            tags: [.dark, .wellbeing, .colorful], wallpaper: .ocean, icons: .tinted("8FE9FF"),
            rows: [
                .widgets([small(.habitStreak, .ocean, "3366FF"), small(.clock, .ocean, "3366FF")]),
                .widgets([medium(.calendar, .ocean, "3366FF")]),
                .widgetAndApps(small(.moonPhase, .ocean, "3366FF"), [.weather, .music, .podcasts, .photos], widgetFirst: false),
            ],
            dock: [.phone, .messages, .web, .camera],
            lock: SetupLock(widgets: [circular(.habitStreak), circular(.moonPhase), circular(.progress, "progress-day")], clockDesign: .rounded)
        ),
    ]

    static func setup(_ id: String) -> HomeSetup? {
        all.first { $0.id == id }
    }

    #if DEBUG
    private static func large(_ kind: WidgetKind, _ theme: ThemeID, _ accent: String) -> SetupWidget {
        SetupWidget(kind: kind, family: .systemLarge, theme: theme, accent: accent)
    }

    /// Test builds only: Home Screens drawn for the ads, not in the Store (scripts/ad_export.txt, `home … setup=<id>`).
    /// « planning » (TikTok ad, 2026-11-07): the week's timetable in large over two thirds of the screen and two rows of
    /// apps, in the style of « Forêt » (its pine wallpaper, its icons, a dark widget with its green accent; the courses
    /// in greens too with the export's `courses=forest`).
    static let adOnly: [HomeSetup] = [
        HomeSetup(
            id: "planning", name: tr("Forêt"), tagline: tr("Ton mois d'entraînement, à l'ombre des pins."),
            tags: [.dark, .study], wallpaper: .forest,
            icons: .solid(background: "1E3326", symbol: "A8D08D"),
            rows: [
                .widgets([large(.timetable, .dark, "7FA33A")]),
                .apps([.books, .notes, .calendar, .reminders]),
                .apps([.files, .photos, .music, .weather]),
            ],
            dock: [.phone, .messages, .web, .camera],
            lock: SetupLock(inline: inline(.nextClass), widgets: [rectangular(.nextClass), circular(.nextExam)])
        ),
    ] + planningHarmonies

    /// « planning » in other color harmonies (ad of 2026-11-10: « the same screen, only the colors change […] the place
    /// of the widget and the wallpaper change too, one common style per iPhone »): the same large timetable over two
    /// thirds of the screen, the same two rows of apps and dock, the same dark widget with its square blocks. Each one
    /// has its own wallpaper, its icons, its accent and (export's `courses=`) its courses, all in one harmony, and the
    /// widget sits at the top, in the middle or at the bottom (`place`: the row it takes among the three).
    private static var planningHarmonies: [HomeSetup] {
        let looks: [(id: String, name: String, wallpaper: SetupWallpaper, background: String, symbol: String, accent: String, place: Int)] = [
            ("planning-ocean", tr("Océan"), .ocean, "12304A", "8FD3F4", "4AA3D8", 1),
            ("planning-night", tr("Nuit étoilée"), .midnight, "13203A", "B8C4F0", "8C9EFF", 2),
            ("planning-rose", tr("Brume pastel"), .pastel, "5A2A45", "FFC2DB", "E0719B", 0),
            ("planning-sand", tr("Dunes"), .dunes, "4A2616", "F2C79A", "D08A4E", 1),
            ("planning-graphite", tr("Graphite"), .graphite, "1C1C1E", "E5E5EA", "AEAEB2", 2),
        ]
        return looks.map { look in
            var rows: [SetupRow] = [
                .apps([.books, .notes, .calendar, .reminders]),
                .apps([.files, .photos, .music, .weather]),
            ]
            rows.insert(.widgets([large(.timetable, .dark, look.accent)]), at: look.place)
            return HomeSetup(
                id: look.id, name: look.name, tagline: tr("Ton mois d'entraînement, à l'ombre des pins."),
                tags: [.dark, .study], wallpaper: look.wallpaper,
                icons: .solid(background: look.background, symbol: look.symbol),
                rows: rows,
                dock: [.phone, .messages, .web, .camera],
                lock: SetupLock(inline: inline(.nextClass), widgets: [rectangular(.nextClass), circular(.nextExam)])
            )
        }
    }
    #endif

    /// The Home Screens of the themed worlds, in the order of their packs.
    static var themed: [HomeSetup] {
        ["espace", "mars", "nature", "botanique", "vagues"].compactMap(setup)
    }

    /// The setup put forward in the Store this week: the same all week, a different one each week.
    static func weekly(now: Date = Date()) -> HomeSetup {
        let week = Calendar(identifier: .iso8601).component(.weekOfYear, from: now)
        return all[week % all.count]
    }
}

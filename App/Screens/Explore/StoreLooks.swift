import SwiftUI
import WidgetKit

// The Store in the styles of the Studio (PDG, 2026-12-20: « afficher tout le nouveau pour remplacer l'ancienne version ») :
// which styles suit a mini-app, which ones dress the ready-made widgets, and the « Styles » page by family (20 rows).

enum StoreLooks {
    /// Styles left to the Studio: their relief, glitch or transparency makes small figures hard to read in a thumbnail.
    static let avoided: Set<String> = [
        "aura-prisme", "aura-fievre", "aura-brume", "aura-eclipse", "luxe-calibre", "luxe-perle", "luxe-piste",
        "riche-ambre", "prime-voile", "prime-platine", "platine", "etain", "verre-depoli", "liquid-ios", "verre-teinte-ambre",
        "vitrail", "pixel-verre-sombre", "pixel-cartouche", "pixel-bit-mono", "cyber-hologramme", "cyber-glitch", "y2k-pop-neon",
        "y2k-autocollant", "vint-affiche", "vint-registre", "vint-tampon", "retro-mac-classic", "retro-memphis",
        "retro-gameboy", "retro-sunset80", "neon-motel", "neon-tokyo", "neon-miami", "neon-marquee", "neon-ultraviolet",
        "neon-cabaret", "mini-noir-pur", "mini-bauhaus", "mini-brut", "mini-sable", "brut-riso", "brut-anti", "brut-acide",
        "brut-pop", "brut-constructiviste", "nat-bauhaus", "ill-bd", "ill-pixel", "ill-foraine", "ill-croquis",
        "ill-verriere", "ill-manga", "sp-peloton", "sp-arene", "sp-podium", "tulle-etoile",
    ]

    /// The style families that suit the mini-app, in order of fit.
    static func families(for category: WidgetCategory) -> [String] {
        switch category {
        case .nutrition: ["nature", "rose", "aura", "minimal"]
        case .fitness: ["sport", "gaming", "brutal", "neon"]
        case .wellbeing: ["aura", "nature", "girl", "minimal"]
        case .finance: ["prime", "luxe", "verre", "minimal"]
        case .investing, .markets: ["chrome", "cyberpunk", "prime", "pixel"]
        case .business: ["prime", "riche", "chrome", "minimal"]
        case .productivity: ["minimal", "verre", "prime", "vintage"]
        case .student: ["illustration", "vintage", "y2k", "pixel"]
        case .time: ["minimal", "chrome", "aura", "retro"]
        case .travel: ["vintage", "retro", "nature", "verre"]
        default: ["verre", "aura", "luxe", "chrome"]
        }
    }

    private static let suited: [WidgetCategory: [StyleLook]] = Dictionary(uniqueKeysWithValues: WidgetCategory.allCases.map { category in
        let lists = families(for: category).map { family in
            StyleCatalog.looks(in: family).filter { !avoided.contains($0.id) }
        }
        var looks: [StyleLook] = []
        for index in 0..<25 {
            for list in lists where index < list.count { looks.append(list[index]) }
        }
        return (category, looks)
    })

    /// The (Premium) styles that suit the mini-app, its families turn by turn.
    static func looks(for category: WidgetCategory) -> [StyleLook] { suited[category] ?? [] }

    /// The style number `index` of a mini-app. The step (5 when it can) changes family and style at each turn.
    static func look(for category: WidgetCategory, at index: Int) -> StyleLook? {
        let looks = looks(for: category)
        guard !looks.isEmpty else { return nil }
        // A step that shares no divisor with the count, so that no style comes back before all have been used.
        let step = [5, 7, 11, 13].first { looks.count % $0 != 0 } ?? 1
        return looks[(index * step) % looks.count]
    }

    /// The style each ready-made widget is shown in: the first free one of every kind keeps its free style, the others
    /// each take a style of their mini-app.
    private static let templateLooks: [String: StyleLook] = {
        var result: [String: StyleLook] = [:]
        var free = Set<WidgetKind>()
        var counts: [WidgetCategory: Int] = [:]
        for template in TemplateCatalog.all {
            if !template.isPremium, free.insert(template.kind).inserted { continue }
            let category = template.kind.category
            let index = counts[category, default: 0]
            counts[category] = index + 1
            result[template.id] = look(for: category, at: index)
        }
        return result
    }()

    static func look(for template: WidgetTemplate) -> StyleLook? { templateLooks[template.id] }

    /// The kind shown in the rows of the « Styles » page: one per family, so that the page isn't the same widget 500 times.
    static func sampleKind(for family: String) -> WidgetKind {
        switch family {
        case "aura", "nature": .moonPhase
        case "prime": .budgetLeft
        case "luxe", "retro": .clock
        case "chrome", "minimal", "rose": .calendar
        case "verre": .habitStreak
        case "girl": .birthday
        case "pixel": .focus
        case "gaming": .nextSet
        case "cyberpunk": .crypto
        case "vintage": .note
        case "brutal": .deadline
        case "illustration": .nextExam
        case "sport": .trainingStreak
        default: .countdown
        }
    }

    /// The demonstration widget of a style.
    static func sample(_ look: StyleLook) -> WidgetDesign {
        SetupWidget(kind: sampleKind(for: look.family), family: .systemSmall, theme: look.themeID,
                    accent: look.accentHex ?? Palette.defaultAccent, look: look.id).makeDesign()
    }
}

// MARK: - The « Styles » page

/// Every style of the Studio by family, with the same filters: a row per family, « Voir tout » opens its grid.
/// The widgets are still pictures (`MosaicPicture`): 500 live ones would make the page lag.
struct StoreStylesSection: View {
    let isPremiumUser: Bool
    let open: (StyleLook) -> Void
    @State private var filter: StyleFilter = .all
    @State private var openFamily: String?

    /// Three styles and the start of the next one, as in the Studio.
    private let tileWidth: CGFloat = StudioRowWidth.tile(spacing: 12)

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            chips
            if let id = openFamily, let family = StyleCatalog.families.first(where: { $0.id == id }) {
                grid(family)
            } else {
                LazyVStack(alignment: .leading, spacing: 24) {
                    row(title: tr("Nouveaux styles gratuits"), looks: StyleCatalog.closedFree.filter(filter.includes), family: nil, copy: "free")
                    row(title: tr("Originaux"), looks: StyleCatalog.originals.filter(filter.includes), family: nil)
                    ForEach(StyleCatalog.families) { family in
                        row(title: family.name, looks: StyleCatalog.looks(in: family.id).filter(filter.includes), family: family.id)
                    }
                }
            }
        }
    }

    private var chips: some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(StyleFilter.allCases) { option in
                        FilterChip(title: option.title, isSelected: filter == option) {
                            withAnimation(.snappy) { filter = option }
                        }
                        .accessibilityIdentifier("store-style-filter-\(option.rawValue)")
                    }
                }
                .padding(.horizontal, 20)
            }
            // The families, to go straight to one.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    FilterChip(title: tr("Toutes les familles"), isSelected: openFamily == nil) {
                        withAnimation(.snappy) { openFamily = nil }
                    }
                    ForEach(StyleCatalog.families) { family in
                        FilterChip(title: family.name, isSelected: openFamily == family.id) {
                            withAnimation(.snappy) { openFamily = family.id }
                        }
                        .accessibilityIdentifier("store-style-family-\(family.id)")
                    }
                }
                .padding(.horizontal, 20)
            }
        }
    }

    @ViewBuilder private func row(title: String, looks: [StyleLook], family: String?, copy: String? = nil) -> some View {
        if !looks.isEmpty {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title)
                        .font(.title3.weight(.bold))
                        .accessibilityAddTraits(.isHeader)
                    Text(Fmt.plural(looks.count, tr("style"), tr("styles")))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    if let family {
                        Button {
                            withAnimation(.snappy) { openFamily = family }
                        } label: {
                            Text(tr("Voir tout"))
                                .font(.subheadline.weight(.semibold))
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .accessibilityIdentifier("store-style-all-\(family)")
                    }
                }
                .padding(.horizontal, 20)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 12) {
                        ForEach(looks) { tile($0, width: tileWidth, copy: copy) }
                    }
                    .padding(.horizontal, 20)
                    .padding(.vertical, 2)
                }
            }
        }
    }

    private func grid(_ family: StyleFamily) -> some View {
        let looks = StyleCatalog.looks(in: family.id).filter(filter.includes)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(family.name)
                    .font(.title2.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
                Text(Fmt.plural(looks.count, tr("style"), tr("styles")))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            if looks.isEmpty {
                Text(tr("Aucun style de cette famille avec ce filtre."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: 12, alignment: .top)], spacing: 16) {
                ForEach(looks) { tile($0, width: 100) }
            }
        }
        .padding(.horizontal, 20)
    }

    /// `copy`: the style is also in its family's row, its identifier must differ.
    private func tile(_ look: StyleLook, width: CGFloat, copy: String? = nil) -> some View {
        let locked = look.isPremium && !isPremiumUser
        let pick = MiniAppMosaic.Pick(id: "style-\(look.id)", design: StoreLooks.sample(look), family: .systemSmall,
                                      name: look.name, isPremium: look.isPremium)
        return Button { open(look) } label: {
            VStack(spacing: 6) {
                MosaicPicture(pick: pick, width: width)
                    .overlay(alignment: .topTrailing) {
                        if locked {
                            PremiumBadge(compact: true).padding(4)
                        } else if look.isClosed && !isPremiumUser {
                            StoreFreeBadge().padding(4)
                        }
                    }
                Text(look.name)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .frame(width: width)
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(tr("Style \(look.name)") + (locked ? tr(", Premium") : "")))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(copy.map { "store-style-\($0)-\(look.id)" } ?? "store-style-\(look.id)")
    }
}

/// « Gratuit » on a style of the library given with the free plan.
struct StoreFreeBadge: View {
    var body: some View {
        Text(tr("Gratuit"))
            .font(.caption2.weight(.bold))
            .foregroundStyle(.white)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Color(hex: "1E7A4C"), in: Capsule())
    }
}

// MARK: - Warm-up

/// The catalogs of the Store built away from the screen when the app starts (PDG, 2026-12-20: the Store froze about
/// 2 s when opened): the 504 styles, the styles of the ready-made widgets, the 50 Home Screens, the dressed packs,
/// combos and collections. Each is a `static let`, built once, whichever thread asks first.
enum StoreWarmUp {
    static func run() {
        _ = StyleCatalog.all.count
        _ = StyleCatalog.looks(in: "aura").count
        if let first = TemplateCatalog.all.first { _ = StoreLooks.look(for: first) }
        _ = HomeSetupCatalog.all.count
        _ = PackCatalog.all.count
        _ = StoreComboCatalog.all.count
        _ = StoreShowcase.collections.count
    }
}

import SwiftUI
import WidgetKit

/// What the Studio's panels share: the example or real data, the size shown, and the widget's content.
struct StudioInput {
    let payload: WidgetPayload
    /// The size used for the small previews in the choice grids.
    let family: WidgetFamily
    /// The widget's content, for the settings that depend on it (lines, chart). Nil for widgets with
    /// their own arrangement (clock, calendar…) and combined widgets.
    let tile: Tile?
    /// What the preview draws (nil until it has said it): the settings of the rest aren't offered.
    let drawn: Set<WidgetElement>?

    /// Whether the widget shows this part, so that its settings make sense.
    func draws(_ element: WidgetElement) -> Bool { drawn?.contains(element) ?? true }

    /// Whether the widget has figures to color (a note, a quote or photos have none).
    func hasFigures(_ design: WidgetDesign) -> Bool {
        if let tile { return !tile.value.isEmpty || tile.timer != nil || !tile.rows.isEmpty }
        return design.isCombo || ![.note, .quote, .photos].contains(design.kind)
    }

    var columns: Int { family == .systemMedium ? 2 : 3 }

    func previewWidth(in width: CGFloat) -> CGFloat {
        let spacing: CGFloat = 10
        return (width - spacing * CGFloat(columns - 1)) / CGFloat(columns) - 6
    }
}

/// A grid of live previews, each the widget with one change.
struct StudioPreviewGrid<Option: Identifiable>: View {
    let options: [Option]
    let input: StudioInput
    let variant: (Option) -> WidgetDesign
    let title: (Option) -> String
    var subtitle: (Option) -> String? = { _ in nil }
    let isSelected: (Option) -> Bool
    var showsLock: (Option) -> Bool = { _ in false }
    var identifier: (Option) -> String
    let select: (Option) -> Void
    @State private var width: CGFloat = 320

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10, alignment: .top), count: input.columns), spacing: 14) {
            ForEach(options) { option in
                Button {
                    Haptics.tap()
                    withAnimation(.easeInOut(duration: 0.25)) { select(option) }
                } label: {
                    StudioPreviewTile(
                        design: variant(option), family: input.family, payload: input.payload,
                        title: title(option), subtitle: subtitle(option), isSelected: isSelected(option),
                        showsLock: showsLock(option), width: input.previewWidth(in: width)
                    )
                }
                .buttonStyle(.pressable)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(title(option)))
                .accessibilityAddTraits(isSelected(option) ? [.isButton, .isSelected] : .isButton)
                .accessibilityIdentifier(identifier(option))
            }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

// MARK: - Contenu

/// What the widget shows: each part and each line can be hidden, and lines colored.
struct StudioElementsPanel: View {
    @Binding var design: WidgetDesign
    let tile: Tile?

    /// The widgets with their own arrangement whose title can be hidden.
    private static let titled: Set<WidgetKind> = [.clock, .calendar, .progress, .countdown, .yearDots, .tasks, .habits, .note, .moneyFlow]

    private var hasTitle: Bool { tile != nil || design.isCombo || Self.titled.contains(design.kind) }

    var body: some View {
        // Photos and quotes have no part to hide.
        if tile != nil || design.isCombo || ![.photos, .quote].contains(design.kind) { elements }
        linesAndParts
    }

    private var elements: some View {
        StudioGroup(title: tr("Éléments affichés")) {
            VStack(alignment: .leading, spacing: 12) {
                if hasTitle { Toggle(tr("Titre"), isOn: $design.showsTitle) }
                if let tile {
                    Toggle(tr("Icône"), isOn: shown("icon"))
                    if !tile.value.isEmpty || tile.timer != nil { Toggle(tr("Valeur principale"), isOn: shown("value")) }
                    if tile.caption != nil { Toggle(tr("Légende"), isOn: shown("caption")) }
                    if tile.detail != nil { Toggle(tr("Détails"), isOn: $design.showsDetails) }
                    if tile.visual != TileVisual.none { Toggle(tr("Graphique"), isOn: shown("visual")) }
                    if !tile.buttons.isEmpty || tile.headerButton != nil { Toggle(tr("Boutons"), isOn: shown("buttons")) }
                    if tile.footnote != nil { Toggle(tr("Source"), isOn: shown("footnote")) }
                    if !tile.rows.isEmpty { Toggle(tr("Lignes"), isOn: shown("rows")) }
                } else {
                    Toggle(tr("Détails"), isOn: $design.showsDetails)
                }
            }
            .font(.subheadline)
        }
    }

    @ViewBuilder private var linesAndParts: some View {
        if let tile {
            let lines = tile.rows.filter { UUID(uuidString: $0.id) == nil }
            if !lines.isEmpty && !design.style.isHidden("rows") {
                StudioGroup(title: tr("Lignes"), detail: "\(lines.count)") {
                    VStack(spacing: 10) {
                        ForEach(lines) { row in
                            line(id: row.id, key: "row:\(row.id)", title: row.title, colorHex: shownColor(of: row, in: tile.rows), colored: row.colorHex != nil || row.progress != nil)
                        }
                    }
                }
            }
            if case let .segments(segments) = tile.visual, !segments.isEmpty {
                StudioGroup(title: tr("Répartition"), detail: "\(segments.count)") {
                    VStack(spacing: 10) {
                        ForEach(Array(segments.enumerated()), id: \.offset) { pair in
                            let segment = pair.element
                            let series = ResolvedStyle(design: design)
                            line(id: "seg:\(segment.label)", key: "seg:\(segment.label)", title: segment.label,
                                 colorHex: series.series.isEmpty ? segment.colorHex : series.seriesColor(at: pair.offset), colored: true)
                        }
                    }
                }
            }
        }
    }

    private func line(id: String, key: String, title: String, colorHex: String?, colored: Bool) -> some View {
        let colorKey = key.hasPrefix("row:") ? String(key.dropFirst(4)) : key
        return HStack(spacing: 10) {
            Toggle(isOn: shown(key)) {
                Text(title).font(.subheadline).lineLimit(1)
            }
            if colored {
                ColorPicker(tr("Couleur de \(title)"), selection: Binding(
                    get: { Color(hex: design.style.rowColors[colorKey] ?? colorHex ?? design.accentHex) },
                    set: { design.style.rowColors[colorKey] = $0.hexString }
                ), supportsOpacity: false)
                .labelsHidden()
                .frame(width: 34)
            }
        }
    }

    /// The color a line is drawn in: its own, or the palette's (or main color's) when they color the lines.
    private func shownColor(of row: TileRow, in lines: [TileRow]) -> String? {
        guard row.colorHex != nil else { return nil }
        let style = ResolvedStyle(design: design)
        guard !style.series.isEmpty else { return row.colorHex }
        let colored = lines.filter { $0.colorHex != nil }
        return style.seriesColor(at: colored.firstIndex { $0.id == row.id } ?? 0)
    }

    /// A toggle that is on while the part is shown.
    private func shown(_ part: String) -> Binding<Bool> {
        Binding(
            get: { !design.style.hidden.contains(part) },
            set: { isOn in
                if isOn { design.style.hidden.remove(part) } else { design.style.hidden.insert(part) }
            }
        )
    }
}

/// The width of the tiles of a horizontal row.
enum StudioRowWidth {
    /// Three whole tiles, then 40 % of the fourth at the edge of the screen (20 points of margin on the left).
    @MainActor static func tile(spacing: CGFloat) -> CGFloat {
        ((UIScreen.main.bounds.width - 20 - 3 * spacing) / 3.4).rounded(.down)
    }
}

// MARK: - Style

/// Styles (« Thème » and « Style » until the 2026-11-26, now one tool): each one a complete look, the 4 originals
/// and 15 closed models free, every other one Premium. Only the look changes: the content, the lines and the parts hidden stay.
/// The Style tool: the 4 free originals, then one row per family that scrolls sideways, filters and « Au hasard ».
/// The previews stay small even for a medium widget, so more styles are in view.
struct StudioStylePanel: View {
    @Binding var design: WidgetDesign
    let input: StudioInput
    @Environment(AppModel.self) private var model
    @State private var filter: StyleFilter = .all
    /// The family opened with « Voir tout »; nil shows the rows.
    @State private var openFamily: String?

    /// Three styles and the start of the next one across the screen, so that the row visibly goes on (PDG, 2026-12-29).
    private let tileWidth: CGFloat = StudioRowWidth.tile(spacing: 10) - 6

    var body: some View {
        // One header for both cases (no swap between two views: they overlapped while changing style).
        let current = StyleCatalog.current(for: design)
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "swatchpalette")
                .font(.body)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                if let current {
                    Text(current.name).font(.headline)
                }
                Text(current?.summary ?? tr("Un style change tout l'aspect du widget : fond, police, formes, bordure et effets. Le contenu ne change pas. Ensuite, Couleurs repeint le style dans ta couleur."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .contentTransition(.opacity)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        if !model.isPremium, design.freeLook != nil {
            StudioNote(text: tr("Style gratuit : il est à toi en entier, dans la couleur gratuite de ton choix. Ses autres réglages s'ouvrent avec Premium."),
                       symbol: "lock.open")
        }
        filters
        if let id = openFamily, let family = StyleCatalog.families.first(where: { $0.id == id }) {
            familyGrid(family)
        } else {
            LazyVStack(alignment: .leading, spacing: 20) {
                row(title: tr("Originaux"), detail: tr("gratuits"), looks: StyleCatalog.originals.filter(filter.includes), family: nil)
                row(title: tr("Nouveaux styles gratuits"), detail: "\(StyleCatalog.closedFree.count)",
                    looks: StyleCatalog.closedFree.filter(filter.includes), family: nil, copy: "free")
                // The styles that suit this widget's mini-app, its families turn by turn (2026-12-20).
                row(title: tr("Pour ce widget"), detail: design.kind.category.title,
                    looks: Array(StoreLooks.looks(for: design.kind.category).filter(filter.includes).prefix(16)), family: nil,
                    copy: "suggested")
                ForEach(StyleCatalog.families) { family in
                    let looks = StyleCatalog.looks(in: family.id).filter(filter.includes)
                    row(title: family.name, detail: Fmt.plural(looks.count, tr("style"), tr("styles")), looks: looks, family: family.id)
                }
            }
        }
    }

    private var filters: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(StyleFilter.allCases) { option in
                    FilterChip(title: option.title, isSelected: filter == option) {
                        Haptics.tap()
                        withAnimation(.easeInOut(duration: 0.2)) { filter = option }
                    }
                    .accessibilityIdentifier("style-filter-\(option.rawValue)")
                }
                FilterChip(title: tr("Au hasard"), symbol: "dice", isSelected: false, action: surprise)
                    .accessibilityIdentifier("style-random")
            }
        }
        .contentMargins(.horizontal, 20, for: .scrollContent)
        .padding(.horizontal, -20)
    }

    @ViewBuilder private func row(title: String, detail: String, looks: [StyleLook], family: String?,
                                  copy: String? = nil) -> some View {
        if !looks.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(title).font(.title3.weight(.bold))
                    Text(detail).font(.subheadline).foregroundStyle(.secondary)
                    Spacer(minLength: 8)
                    if let family {
                        Button(tr("Voir tout")) {
                            withAnimation(.easeInOut(duration: 0.25)) { openFamily = family }
                        }
                        .font(.subheadline.weight(.semibold))
                        .accessibilityIdentifier("style-family-\(family)")
                    }
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(alignment: .top, spacing: 10) {
                        ForEach(looks) { tile($0, copy: copy) }
                    }
                    // Room above and below for the borders, glows and selection ring of the previews.
                    .padding(.vertical, 8)
                }
                // The previews' glows and shadows are drawn whole, not cut at the edges of the row.
                .scrollClipDisabled()
                .contentMargins(.horizontal, 20, for: .scrollContent)
                .padding(.horizontal, -20)
            }
        }
    }

    private func familyGrid(_ family: StyleFamily) -> some View {
        let looks = StyleCatalog.looks(in: family.id).filter(filter.includes)
        return VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.easeInOut(duration: 0.25)) { openFamily = nil }
            } label: {
                Label(tr("Toutes les familles"), systemImage: "chevron.left")
            }
            .font(.subheadline.weight(.semibold))
            .accessibilityIdentifier("style-families")
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(family.name).font(.title2.weight(.bold))
                Text(Fmt.plural(looks.count, tr("style"), tr("styles"))).font(.subheadline).foregroundStyle(.secondary)
            }
            if looks.isEmpty {
                Text(tr("Aucun style de cette famille avec ce filtre."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: tileWidth + 6), spacing: 10, alignment: .top)], spacing: 14) {
                ForEach(looks) { tile($0) }
            }
        }
    }

    /// `copy`: the style is also in its family's row, its identifier must differ (« style-free-… », « style-suggested-… »).
    private func tile(_ look: StyleLook, copy: String? = nil) -> some View {
        // A style given one of the free colors is still that style.
        let isSelected = look.matches(design) || (design.wornLook?.id == look.id && design.wornTint != nil)
        return Button {
            Haptics.tap()
            withAnimation(.easeInOut(duration: 0.25)) { design = look.applied(to: design) }
        } label: {
            StudioPreviewTile(
                design: look.applied(to: design), family: .systemSmall, payload: input.payload,
                title: look.name, isSelected: isSelected,
                showsLock: look.isPremium && !model.isPremium, width: tileWidth
            )
            .frame(width: tileWidth + 6)
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(look.isPremium && !model.isPremium ? "\(look.name), Premium" : look.name))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier(copy.map { "style-\($0)-\(look.id)" } ?? "style-\(look.id)")
    }

    /// A style picked at random among those the filter shows.
    private func surprise() {
        guard let look = StyleCatalog.all.filter({ filter.includes($0) && !$0.matches(design) }).randomElement() else { return }
        Haptics.tap()
        withAnimation(.easeInOut(duration: 0.25)) {
            design = look.applied(to: design)
            if openFamily != nil { openFamily = StyleCatalog.originals.contains(look) ? nil : look.family }
        }
    }
}

// MARK: - Couleurs

struct StudioColorsPanel: View {
    @Binding var design: WidgetDesign
    let input: StudioInput
    @Environment(AppModel.self) private var model
    /// The color picked by hand, and the accent it gave: a repainted style shifts it to stay readable, the picker keeps
    /// showing the one picked.
    @State private var picked: (hex: String, accent: String)?

    private var style: ResolvedStyle { ResolvedStyle(design: design) }

    /// The style of the library it wears: the main color repaints it from its own design.
    private var worn: StyleLook? { design.wornLook }

    /// Whether the colors are the style's own (no main color, palette or color picked one by one).
    private var usesStyleColors: Bool {
        if let worn { return worn.matches(design) }
        let s = design.style
        return !s.recolor && s.seriesHexes.isEmpty && s.panelHex == nil && s.textHex == nil && s.secondaryHex == nil
            && s.numberHex == nil && s.iconHex == nil && s.chartHex == nil && s.rowColors.isEmpty
    }

    /// What colors the widget now: the main color, a palette, colors picked one by one, or the style.
    private var colorsDetail: String {
        if let worn {
            if worn.matches(design) { return tr("Couleurs de \(worn.name)") }
            if let tint = design.wornTint { return Palette.name(for: tint) }
        }
        if design.style.recolor { return Palette.name(for: design.accentHex) }
        if let palette = ColorPalette.all.first(where: { $0.matches(design) }) { return tr("Palette \(palette.name)") }
        return usesStyleColors ? tr("Couleurs du style") : tr("Personnalisées")
    }

    var body: some View {
        let chosen = worn == nil ? (design.style.recolor ? design.accentHex : nil) : design.wornTint
        StudioGroup(title: tr("Couleur principale"), detail: colorsDetail) {
            VStack(alignment: .leading, spacing: 10) {
                Text(worn == nil ? tr("Elle repeint tout le widget : fond, cartes, texte, chiffres, icônes, graphiques et bordure.")
                     : tr("Elle repeint le style en harmonie : le fond, puis le texte, les chiffres et les graphiques. Ses matières, son or ou son argent restent."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], spacing: 6) {
                    ForEach(Palette.freeAccents) { swatch in
                        ColorDot(hex: swatch.hex, isSelected: chosen == swatch.hex) {
                            design = design.recolored(to: swatch.hex)
                            Haptics.tap()
                        }
                        .accessibilityLabel(Text(swatch.name))
                        .accessibilityIdentifier("main-\(swatch.hex)")
                    }
                    ColorPicker(tr("Couleur personnalisée"), selection: Binding(
                        get: {
                            if let picked, picked.accent == design.accentHex { return Color(hex: picked.hex) }
                            return Color(hex: chosen ?? design.accentHex)
                        },
                        set: {
                            let hex = $0.hexString
                            let repainted = design.recolored(to: hex)
                            picked = (hex, repainted.accentHex)
                            design = repainted
                        }
                    ), supportsOpacity: false)
                    .labelsHidden()
                    .frame(minWidth: 44, minHeight: 44)
                    // The free accents are free; a color picked by hand is Premium (saved through the offer).
                    .overlay(alignment: .topTrailing) {
                        if !model.isPremium {
                            PremiumBadge(compact: true)
                                .offset(x: 8, y: -6)
                                .allowsHitTesting(false)
                        }
                    }
                }
                if !usesStyleColors {
                    Button {
                        Haptics.tap()
                        withAnimation { design = design.withStyleColors() }
                    } label: {
                        Label(tr("Revenir aux couleurs du style"), systemImage: "arrow.uturn.backward")
                            .font(.subheadline.weight(.medium))
                    }
                    .accessibilityIdentifier("colors-reset")
                }
            }
        }
        StudioGroup(title: tr("Palettes"), detail: tr("Tout change d'un coup"), isPremium: !model.isPremium) {
            FlowLayout(spacing: 8) {
                ForEach(ColorPalette.all) { palette in
                    let isOn = palette.matches(design)
                    Button {
                        Haptics.tap()
                        withAnimation { design = palette.applied(to: design) }
                    } label: {
                        HStack(spacing: 6) {
                            HStack(spacing: -4) {
                                ForEach(Array(palette.swatches.enumerated()), id: \.offset) { _, hex in
                                    Circle().fill(Color(hex: hex)).frame(width: 14, height: 14)
                                        .overlay { Circle().strokeBorder(Color.primary.opacity(0.15), lineWidth: 1) }
                                }
                            }
                            Text(palette.name)
                        }
                        .font(.subheadline.weight(.medium))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 36)
                        .background(isOn ? AnyShapeStyle(Color.accentColor.opacity(0.18)) : AnyShapeStyle(.screenFill), in: Capsule())
                        .overlay { Capsule().strokeBorder(isOn ? Color.accentColor : .clear, lineWidth: 1.5) }
                    }
                    .buttonStyle(.pressable)
                    .accessibilityIdentifier("palette-\(palette.id)")
                    .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
                }
            }
        }
        StudioTextColors(design: $design, input: input)
        // Only what this widget draws.
        let hasIcons = input.draws(.icon) || input.draws(.iconColor)
        let hasCharts = input.draws(.chart) || input.draws(.chartColor)
        if hasIcons || hasCharts || input.draws(.surface) {
            StudioGroup(title: tr("Autres couleurs"), isPremium: !model.isPremium) {
                VStack(spacing: 10) {
                    if hasIcons { StudioColorRow(title: tr("Icônes"), hex: $design.style.iconHex, fallback: style.icon) }
                    if hasCharts { StudioColorRow(title: tr("Graphiques"), hex: $design.style.chartHex, fallback: style.chart) }
                    if input.draws(.surface) { StudioColorRow(title: tr("Cartes et surfaces"), hex: $design.style.panelHex, fallback: style.panel) }
                }
            }
        }
        if input.tile.map({ !$0.rows.isEmpty }) == true {
            StudioNote(text: tr("La couleur de chaque ligne (protéines, glucides, catégories…) se règle aussi dans Contenu."))
        }
    }
}

// MARK: - Taille

/// « Taille » (at the top of « Contenu »): the size shown (and, for a widget not saved yet, the size it is made at).
/// A combined widget offers Petit, Moyen and Grand: the Studio plans its widgets again at the size chosen, or says
/// why that size can't hold them. Widgets are reunited with « + », no longer from here.
struct StudioSizePanel: View {
    @Binding var design: WidgetDesign
    @Binding var family: WidgetFamily
    /// A saved widget only previews its other sizes; a new one really changes size.
    let isNew: Bool
    /// A combined widget: the size chosen goes to the Studio, which plans its widgets again (nil for a widget alone).
    var onFormat: ((WidgetFormat) -> Void)?

    /// A combined widget has one size, but can be planned again at another; a widget alone shows its own.
    private var choices: [WidgetFamily] {
        design.isCombo ? WidgetFormat.allCases.map(\.family) : design.families
    }

    var body: some View {
        StudioGroup(title: tr("Taille")) {
            VStack(alignment: .leading, spacing: 10) {
                FlowLayout(spacing: 8) {
                    ForEach(choices, id: \.self) { item in
                        FilterChip(title: item.shortTitle, symbol: item.isAccessory ? "lock.iphone" : nil, isSelected: family == item) {
                            choose(item)
                        }
                    }
                }
                if isNew, let format = WidgetFormat(family) {
                    Text(format.hint)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func choose(_ item: WidgetFamily) {
        Haptics.tap()
        if let onFormat, design.isCombo, let format = WidgetFormat(item) {
            if item != family { onFormat(format) }
            return
        }
        family = item
        if isNew, !design.isCombo, let format = WidgetFormat(item) { design.format = format }
    }
}

// MARK: - Bordure

struct StudioBorderPanel: View {
    @Binding var design: WidgetDesign
    @Environment(AppModel.self) private var model

    var body: some View {
        StudioGroup(title: tr("Bordure"), isPremium: !model.isPremium) {
            VStack(alignment: .leading, spacing: 14) {
                StudioChoices(options: BorderKind.allCases, selection: $design.style.border, title: \.title, identifier: { "border-\($0.rawValue)" })
                if design.effectiveStyle.border != .none {
                    StudioSlider(title: tr("Épaisseur"), value: $design.style.borderWidth, range: 0.5...6, step: 0.5, format: { String(format: "%.1f pt", $0) })
                    StudioSlider(title: tr("Opacité"), value: $design.style.borderOpacity, range: 0.1...1)
                    StudioColorRow(title: tr("Couleur"), hex: $design.style.borderHex, fallback: ResolvedStyle(design: design).borderColor)
                }
            }
        }
        StudioNote(text: tr("La bordure suit exactement le contour du widget, que iOS dessine lui-même."))
    }
}

// MARK: - Graphique

struct StudioChartPanel: View {
    @Binding var design: WidgetDesign
    let input: StudioInput
    @Environment(AppModel.self) private var model

    private var family: ChartFamily { input.tile?.visual.chartFamily ?? .none }
    /// A free style in the free plan: every setting of its look is locked.
    private var isLocked: Bool { !model.isPremium && design.freeLook != nil }

    var body: some View {
        if isLocked { StudioLockedNote() }
        if family != .none {
            StudioPreviewGrid(
                options: ChartKind.options(for: family),
                input: input,
                variant: { kind in
                    var copy = design
                    copy.style.chart = kind
                    return copy
                },
                title: \.title,
                isSelected: { $0 == design.effectiveStyle.chart },
                identifier: { "chart-\($0.rawValue)" },
                select: { design.style.chart = $0 }
            )
        }
        StudioGroup(title: tr("Apparence du graphique"), isPremium: isLocked) {
            VStack(spacing: 12) {
                StudioSlider(title: tr("Épaisseur"), value: $design.style.chartThickness, range: 0.5...2.5, step: 0.1, format: { String(format: "×%.1f", $0) })
                Toggle(tr("Remplissage"), isOn: $design.style.chartFill)
                Toggle(tr("Afficher les valeurs"), isOn: $design.style.chartValues)
                StudioColorRow(title: tr("Couleur"), hex: $design.style.chartHex, fallback: ResolvedStyle(design: design).chart)
            }
            .font(.subheadline)
        }
    }
}

// MARK: - Densité

struct StudioDensityPanel: View {
    @Binding var design: WidgetDesign
    let input: StudioInput
    @Environment(AppModel.self) private var model

    var body: some View {
        if !model.isPremium, design.freeLook != nil { StudioLockedNote() }
        StudioPreviewGrid(
            options: Density.allCases,
            input: input,
            variant: { density in
                var copy = design
                copy.style.density = density
                return copy
            },
            title: \.title,
            subtitle: { _ in nil },
            isSelected: { $0 == design.effectiveStyle.density },
            identifier: { "density-\($0.rawValue)" },
            select: { design.style.density = $0 }
        )
        StudioNote(text: design.effectiveStyle.density.summary + tr(" Les marges, l'espacement et le nombre de lignes s'adaptent."))
    }
}

// MARK: - Texte

/// « Texte »: the colors of the text (also in « Couleurs »), then the font of the whole widget, picked in a list of the fonts iOS brings (each name shown in its own
/// font), by kind. The weight of the numbers and the titles follows the style: a font with a bold face uses it.
struct StudioTextPanel: View {
    @Binding var design: WidgetDesign
    let input: StudioInput
    @Environment(AppModel.self) private var model
    @State private var category: FontCategory?

    private var selectedID: String? { FontCatalog.entry(for: design.effectiveStyle.fontName)?.id }

    var body: some View {
        StudioTextColors(design: $design, input: input)
        StudioGroup(title: tr("Police"), detail: "\(FontCatalog.available.count)", isPremium: !model.isPremium) {
            VStack(alignment: .leading, spacing: 12) {
                FlowLayout(spacing: 8) {
                    FilterChip(title: tr("Toutes"), isSelected: category == nil) {
                        Haptics.tap()
                        withAnimation(.easeInOut(duration: 0.2)) { category = nil }
                    }
                    .accessibilityIdentifier("font-kind-all")
                    ForEach(FontCategory.allCases) { kind in
                        FilterChip(title: kind.title, isSelected: category == kind) {
                            Haptics.tap()
                            withAnimation(.easeInOut(duration: 0.2)) { category = kind }
                        }
                        .accessibilityIdentifier("font-kind-\(kind.rawValue)")
                    }
                }
                LazyVStack(spacing: 0) {
                    styleRow
                    ForEach(FontCatalog.fonts(in: category)) { entry in
                        Divider()
                        fontRow(entry)
                    }
                }
            }
        }
        StudioNote(text: tr("La police change tout le texte du widget : titres, chiffres et détails. Seules les polices déjà présentes sur l'iPhone sont proposées, elles s'affichent donc aussi sur l'écran d'accueil et l'écran verrouillé."), symbol: "textformat")
    }

    /// Back to the font the style brings.
    private var styleRow: some View {
        Button {
            Haptics.tap()
            design.style.fontName = nil
        } label: {
            HStack {
                Text(tr("Police du style"))
                    .font(.body.weight(.semibold))
                Spacer(minLength: 8)
                if selectedID == nil {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                }
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("font-style")
        .accessibilityAddTraits(selectedID == nil ? .isSelected : [])
    }

    private func fontRow(_ entry: FontEntry) -> some View {
        let isSelected = selectedID == entry.id
        return Button {
            Haptics.tap()
            design.style.fontName = entry.id
        } label: {
            HStack(spacing: 10) {
                Text(entry.name)
                    .font(.custom(entry.id, size: 21))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                if isSelected {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(Color.accentColor)
                }
            }
            .frame(minHeight: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(entry.name))
        .accessibilityIdentifier("font-\(entry.id)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Mes styles

struct StudioMyStylesPanel: View {
    @Binding var design: WidgetDesign
    let input: StudioInput
    @Environment(AppModel.self) private var model
    @State private var newName = ""
    @State private var applying: SavedStyle?
    @State private var renaming: SavedStyle?
    @State private var renameText = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            content
        }
        .sheet(item: $applying) { style in
            ApplyStyleSheet(style: style)
        }
        .alert(tr("Renommer le style"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(tr("Nom"), text: $renameText)
            Button(tr("Annuler"), role: .cancel) { renaming = nil }
            Button(tr("Renommer")) {
                if let renaming { model.renameStyle(renaming.id, to: renameText) }
                renaming = nil
            }
        }
    }

    @ViewBuilder private var content: some View {
        StudioGroup(title: tr("Enregistrer ce look")) {
            VStack(alignment: .leading, spacing: 10) {
                Text(tr("Garde les couleurs, le fond, la bordure, le texte, les icônes et la disposition de ce widget sous un nom, pour les donner à d'autres widgets."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    TextField(tr("Mon thème"), text: $newName)
                        .textInputAutocapitalization(.sentences)
                        .submitLabel(.done)
                        .padding(10)
                        .background(.screenFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .accessibilityIdentifier("style-name")
                    Button {
                        Haptics.success()
                        model.saveStyle(named: newName, from: design)
                        newName = ""
                    } label: {
                        Text(tr("Enregistrer")).foregroundStyle(.onAccent)
                    }
                    .buttonStyle(.borderedProminent)
                    .accessibilityIdentifier("style-save")
                }
            }
        }
        if model.savedStyles.isEmpty {
            StudioNote(text: tr("Tes styles apparaîtront ici. Un même style sur la nutrition, le budget et la forme donne un écran d'accueil cohérent."), symbol: "bookmark")
        } else {
            StudioGroup(title: tr("Mes styles"), detail: "\(model.savedStyles.count)") {
                VStack(spacing: 0) {
                    ForEach(Array(model.savedStyles.enumerated()), id: \.element.id) { index, saved in
                        savedRow(saved)
                        if index < model.savedStyles.count - 1 { Divider().padding(.vertical, 8) }
                    }
                }
            }
        }
    }

    private func savedRow(_ saved: SavedStyle) -> some View {
        let preview = saved.applied(to: design)
        let isApplied = saved.matches(design)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                WidgetPreview(design: preview, family: input.family, payload: input.payload, width: input.family == .systemMedium ? 110 : 64)
                    .allowsHitTesting(false)
                VStack(alignment: .leading, spacing: 3) {
                    Text(saved.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text("\(ThemeCatalog.theme(saved.themeID).name) · \(saved.style.look.isDefault ? tr("réglages du style") : tr("personnalisé"))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
                Spacer(minLength: 0)
                Menu {
                    Button(tr("Renommer"), systemImage: "pencil") {
                        renameText = saved.name
                        renaming = saved
                    }
                    Button(tr("Supprimer"), systemImage: "trash", role: .destructive) {
                        withAnimation { model.deleteStyle(saved.id) }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.title3)
                        .foregroundStyle(.secondary)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel(Text(tr("Options de \(saved.name)")))
            }
            HStack(spacing: 8) {
                Button {
                    Haptics.tap()
                    withAnimation { design = saved.applied(to: design) }
                } label: {
                    Label(isApplied ? tr("Appliqué") : tr("Appliquer"), systemImage: isApplied ? "checkmark" : "paintbrush")
                        .lineLimit(1)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .disabled(isApplied)
                .accessibilityIdentifier("style-apply-\(saved.name)")
                if !model.designs.isEmpty {
                    Button {
                        applying = saved
                    } label: {
                        Label(tr("Autres widgets"), systemImage: "square.stack")
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .font(.subheadline.weight(.medium))
        }
    }
}

/// Gives a saved look to several saved widgets at once: their content stays, only the look changes.
struct ApplyStyleSheet: View {
    let style: SavedStyle
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var selection: Set<UUID> = []
    @State private var paywall: PaywallContext?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(model.designs) { design in
                        Button {
                            if selection.contains(design.id) { selection.remove(design.id) } else { selection.insert(design.id) }
                        } label: {
                            HStack(spacing: 12) {
                                Image(systemName: selection.contains(design.id) ? "checkmark.circle.fill" : "circle")
                                    .font(.title3)
                                    .foregroundStyle(selection.contains(design.id) ? Color.accentColor : .secondary)
                                let family = design.displayFormat.family
                                WidgetPreview(design: style.applied(to: design), family: family, payload: model.previewPayload(for: design), width: family == .systemSmall ? 52 : 100)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(design.name).font(.subheadline.weight(.medium)).foregroundStyle(.primary)
                                    Text(design.kindTitle).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer(minLength: 0)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.pressable)
                    }
                } footer: {
                    Text(tr("Le contenu de chaque widget ne change pas : seuls les couleurs, le fond, la bordure, le texte, les icônes et la disposition changent. Une photo de fond est gardée."))
                }
            }
            .navigationTitle(tr("Appliquer « \(style.name) »"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Annuler")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(tr("Appliquer (\(selection.count))")) {
                        switch model.applyOrAskPremium(style, to: selection) {
                        case .applied(let count):
                            if count > 0 { Haptics.success() }
                            dismiss()
                        case .needsPremium(let restyled):
                            // A Premium look on a free plan: nothing changed, the paywall shows the widgets as they would look.
                            paywall = PaywallContext.designs(restyled)
                        }
                    }
                    .disabled(selection.isEmpty)
                }
            }
            .sheet(item: $paywall) { PaywallView(context: $0) }
        }
    }
}

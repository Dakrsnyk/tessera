import SwiftUI
import WidgetKit

// The preview of the Studio as a way in (PDG, 2026-12-29): a touch on the icon, the text, the chart, the border or the
// background of the widget opens its tool.

/// What can be touched on the Studio's preview.
enum StudioElement: String {
    case background, border, text, chart, icon

    init(_ element: WidgetElement) {
        switch element {
        case .icon: self = .icon
        case .text: self = .text
        case .chart: self = .chart
        }
    }

    /// The tool that changes it.
    var section: StudioSection {
        switch self {
        case .background: .background
        case .border: .border
        case .text: .text
        case .chart: .chart
        case .icon: .icon
        }
    }
}

/// The touch zones over the preview, the smallest things on top: background, border, text, chart, icon. The one touched
/// is ringed for a moment.
struct StudioElementZones: View {
    let marks: [WidgetElementMark]
    /// The background and the border can be touched too (not on a combined widget, whose background opens the widget touched).
    let showsSurface: Bool
    let hasBorder: Bool
    /// A widget with its own arrangement (clock, calendar…) is one block of text.
    let isOneBlock: Bool
    /// A combined widget: the widget inside whose elements can be touched.
    var part: (parts: [ComboPart], family: WidgetFamily, index: Int)?
    let onElement: (StudioElement) -> Void
    @State private var touched: String?

    private struct Zone: Identifiable {
        let id: String
        let element: StudioElement
        let frame: CGRect
        /// The first zone of its element: the only one VoiceOver reads.
        let isFirst: Bool
    }

    var body: some View {
        GeometryReader { geo in
            ForEach(zones(in: geo)) { zone in
                button(zone)
                    .frame(width: zone.frame.width, height: zone.frame.height)
                    .position(x: zone.frame.midX, y: zone.frame.midY)
            }
        }
        .task(id: touched) {
            guard touched != nil else { return }
            try? await Task.sleep(for: .seconds(0.6))
            if !Task.isCancelled { withAnimation(.easeOut(duration: 0.25)) { touched = nil } }
        }
    }

    private func zones(in geo: GeometryProxy) -> [Zone] {
        let whole = CGRect(origin: .zero, size: geo.size)
        var limits = whole
        if let part {
            let frames = StudioStageZones.frames(part.parts, family: part.family, in: geo.size)
            guard let frame = frames.first(where: { $0.index == part.index })?.frame else { return [] }
            limits = frame
        }
        var result: [Zone] = []
        func add(_ element: StudioElement, _ frame: CGRect) {
            let inside = frame.intersection(limits)
            guard !inside.isNull, inside.width > 4, inside.height > 4 else { return }
            let count = result.filter { $0.element == element }.count
            result.append(Zone(id: "\(element.rawValue)-\(count)", element: element, frame: inside, isFirst: count == 0))
        }
        if showsSurface {
            add(.background, whole)
            if hasBorder { add(.border, whole) }
        }
        if isOneBlock { add(.text, whole.insetBy(dx: whole.width * 0.12, dy: whole.height * 0.12)) }
        // A finger is about 40 points wide: small parts get a zone a little larger than they are.
        let sizes: [(element: WidgetElement, margin: CGFloat, least: CGFloat)] = [(.text, 3, 24), (.chart, 4, 28), (.icon, 6, 34)]
        for (element, margin, least) in sizes {
            for mark in marks where mark.element == element {
                let bounds = geo[mark.bounds]
                // Centered in the widget touched: a neighbour's title must not reach over the edge.
                guard bounds.width > 0, bounds.height > 0, limits.contains(CGPoint(x: bounds.midX, y: bounds.midY)) else { continue }
                let width = max(least, bounds.width + margin * 2), height = max(least, bounds.height + margin * 2)
                add(StudioElement(element), CGRect(x: bounds.midX - width / 2, y: bounds.midY - height / 2, width: width, height: height))
            }
        }
        return result
    }

    private func button(_ zone: Zone) -> some View {
        Button {
            Haptics.tap()
            touched = zone.id
            onElement(zone.element)
        } label: {
            let radius: CGFloat = zone.element == .background || zone.element == .border ? 20 : 8
            RoundedRectangle(cornerRadius: radius, style: .continuous)
                .strokeBorder(touched == zone.id ? Color.accentColor : Color.clear, lineWidth: 2.5)
                .contentShape(ZoneShape(isEdge: zone.element == .border), eoFill: true)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(tr("Changer : \(zone.element.section.title)")))
        .accessibilityIdentifier("stage-element-\(zone.id)")
        .accessibilityHidden(!zone.isFirst)
    }

    /// The whole zone, or a band of 12 points along its edge (the border).
    private struct ZoneShape: Shape {
        let isEdge: Bool

        func path(in rect: CGRect) -> Path {
            var path = Path(rect)
            if isEdge { path.addRect(rect.insetBy(dx: 12, dy: 12)) }
            return path
        }
    }
}

// MARK: - Icône

/// « Icône »: which icon the widget shows, how it is drawn and its color.
struct StudioIconPanel: View {
    @Binding var design: WidgetDesign
    /// A combined widget: the widget inside whose icon changes.
    let part: Int
    @Environment(AppModel.self) private var model

    static let symbols: [String] = [
        "star.fill", "heart.fill", "bolt.fill", "flame.fill", "leaf.fill", "drop.fill", "moon.stars.fill", "sun.max.fill",
        "cloud.fill", "snowflake", "sparkles", "crown.fill", "diamond.fill", "trophy.fill", "flag.fill", "target",
        "dumbbell.fill", "figure.run", "bicycle", "fork.knife", "cup.and.saucer.fill", "carrot.fill", "pills.fill", "bed.double.fill",
        "dollarsign.circle.fill", "creditcard.fill", "cart.fill", "bag.fill", "chart.line.uptrend.xyaxis", "chart.pie.fill", "briefcase.fill", "building.2.fill",
        "book.fill", "graduationcap.fill", "pencil", "brain.head.profile", "checkmark.circle.fill", "calendar", "clock.fill", "timer",
        "house.fill", "airplane", "car.fill", "map.fill", "music.note", "camera.fill", "gamecontroller.fill", "pawprint.fill",
        "gift.fill", "bell.fill", "globe", "lightbulb.fill",
    ]

    /// A free style in the free plan: every setting of its look is locked.
    private var isLocked: Bool { !model.isPremium && design.freeLook != nil }

    /// A combined widget: which widget inside the icon is on.
    private var partName: String? {
        design.isCombo && design.options.parts.indices.contains(part) ? design.options.parts[part].name : nil
    }

    private var symbol: String? {
        design.isCombo
            ? (design.options.parts.indices.contains(part) ? design.options.parts[part].options.iconSymbol : nil)
            : design.options.iconSymbol
    }

    private var isShown: Bool {
        design.showsTitle && !design.style.isHidden("icon") && !design.style.isHidden("title") && design.effectiveStyle.iconStyle != .none
    }

    /// Shows the icon in a style that has none, or when it was hidden.
    private func show() {
        design.showsTitle = true
        design.style.hidden.subtract(["icon", "title"])
        if design.effectiveStyle.iconStyle == .none { design.style.iconStyle = .plain }
    }

    private func pick(_ symbol: String?) {
        Haptics.tap()
        if design.isCombo {
            guard design.options.parts.indices.contains(part) else { return }
            design.options.parts[part].options.iconSymbol = symbol
        } else {
            design.options.iconSymbol = symbol
        }
        if symbol != nil && !isShown { show() }
    }

    var body: some View {
        if !isShown {
            HStack(spacing: 12) {
                StudioNote(text: tr("L'icône est masquée sur ce widget."), symbol: "eye.slash")
                Spacer(minLength: 0)
                Button(tr("Afficher")) {
                    Haptics.tap()
                    withAnimation { show() }
                }
                .font(.subheadline.weight(.semibold))
                .accessibilityIdentifier("icon-show")
            }
        }
        StudioGroup(title: tr("Icône"), detail: partName, isPremium: !model.isPremium) {
            VStack(alignment: .leading, spacing: 12) {
                FilterChip(title: tr("Icône d'origine"), symbol: "arrow.uturn.backward", isSelected: symbol == nil) { pick(nil) }
                    .accessibilityIdentifier("icon-original")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 6)], spacing: 6) {
                    ForEach(Self.symbols, id: \.self) { name in
                        let isOn = symbol == name
                        Button { pick(name) } label: {
                            Image(systemName: name)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(isOn ? Color.accentColor : Color.primary)
                                .frame(width: 44, height: 44)
                                .background(isOn ? AnyShapeStyle(Color.accentColor.opacity(0.18)) : AnyShapeStyle(.screenFill),
                                            in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.pressable)
                        .accessibilityIdentifier("icon-\(name)")
                        .accessibilityAddTraits(isOn ? [.isButton, .isSelected] : .isButton)
                    }
                }
            }
        }
        StudioGroup(title: tr("Couleur de l'icône"), isPremium: !model.isPremium) {
            StudioColorRow(title: tr("Icônes"), hex: $design.style.iconHex, fallback: ResolvedStyle(design: design).icon)
        }
        StudioGroup(title: tr("Apparence de l'icône"), isPremium: isLocked) {
            VStack(alignment: .leading, spacing: 14) {
                StudioChoices(options: IconStyle.allCases.filter { $0 != .none }, selection: $design.style.iconStyle, title: \.title,
                              identifier: { "icon-style-\($0.rawValue)" })
                StudioChoices(options: IconPosition.allCases, selection: $design.style.iconPosition, title: \.title,
                              identifier: { "icon-position-\($0.rawValue)" })
                StudioSlider(title: tr("Taille"), value: $design.style.iconScale, range: 0.7...1.8, step: 0.1,
                             format: { String(format: "×%.1f", $0) })
            }
        }
    }
}

// MARK: - Shared by « Texte », « Couleurs »

/// The colors of the text, the same in « Texte » and in « Couleurs ».
struct StudioTextColors: View {
    @Binding var design: WidgetDesign
    @Environment(AppModel.self) private var model

    var body: some View {
        let style = ResolvedStyle(design: design)
        StudioGroup(title: tr("Couleur du texte"), isPremium: !model.isPremium) {
            VStack(spacing: 6) {
                StudioColorRow(title: tr("Texte"), hex: $design.style.textHex, fallback: style.primary)
                Divider()
                StudioColorRow(title: tr("Texte secondaire"), hex: $design.style.secondaryHex, fallback: style.secondary)
                Divider()
                StudioColorRow(title: tr("Chiffres"), hex: $design.style.numberHex, fallback: style.numberColor)
            }
        }
    }
}

/// Over the settings a free style keeps for Premium (its chart, its density): they can be tried, not saved.
struct StudioLockedNote: View {
    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            PremiumBadge(compact: true)
            Text(tr("Tu peux essayer ce réglage. Pour l'enregistrer sur un style gratuit, il faut Premium."))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

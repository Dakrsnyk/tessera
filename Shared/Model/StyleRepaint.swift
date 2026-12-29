import Foundation

// A style of the library in another color (PDG, 2026-12-29: « ça doit modifier harmonieusement la couleur de ce widget »,
// the background first, for every style of the app). The style keeps its mood, its textures, its shapes and its gold or
// silver; its background takes the color, and the text, figures and charts follow in shades that go with it and stay as
// readable. Always computed from the style as it was designed, so going from one color to another never wears it out.

extension StyleLook {
    /// The style repainted in this color. Without a color of its own (the original styles), or on glass, it isn't
    /// repainted here: `WidgetDesign.recolored` tints them as a whole.
    func tinted(_ hex: String) -> StyleLook {
        let former = surfaces
        guard let accentHex, !former.isEmpty else { return self }
        // The two colors of a gradient stay a little apart, as they were.
        var shift = 0.0
        if former.count == 2 {
            let start = ColorMath.hsl(former[0]), end = ColorMath.hsl(former[1])
            if start.s > 0.2, end.s > 0.2 { shift = min(max(Self.turn(from: start.h, to: end.h), -0.05), 0.05) }
        }
        let ground = former.enumerated().map { ColorMath.surface($1, in: hex, shift: $0 == 0 ? 0 : shift) }
        let isDark = former.allSatisfy { ColorMath.light($0) < 0.18 }
        let number = style.numberHex ?? style.textHex ?? accentHex
        let chart = style.chartHex ?? accentHex

        /// Gold on a dark background, black, white and silver stay.
        func isKept(_ color: String) -> Bool { ColorMath.isNeutral(color) || (isDark && ColorMath.isGold(color)) }
        let numberHue = ColorMath.hsl(number).h
        func isApart(_ color: String) -> Bool { abs(Self.turn(from: numberHue, to: ColorMath.hsl(color).h)) > 0.12 }
        // A style in two colors (cyan and pink) stays in two colors, neighbours of the one chosen.
        let hasTwoColors = !isKept(number) && !isKept(chart) && isApart(chart) && ColorMath.hsl(hex).s > 0.2
        func ink(_ color: String) -> String {
            let wanted = isKept(color) ? color : hasTwoColors && isApart(color) ? ColorMath.companion(of: hex) : hex
            return ColorMath.tint(wanted, like: color, from: former, on: ground)
        }

        var options = style
        if let gradient = style.gradient, ground.count == 2 {
            options.gradient = GradientSpec(startHex: ground[0], endHex: ground[1], direction: gradient.direction, intensity: gradient.intensity)
        }
        if let text = style.textHex { options.textHex = ColorMath.text(text, in: hex, from: former, on: ground) }
        if let text = style.secondaryHex { options.secondaryHex = ColorMath.text(text, in: hex, from: former, on: ground) }
        options.numberHex = ink(number)
        options.iconHex = ink(style.iconHex ?? accentHex)
        options.chartHex = ink(chart)
        if style.border != .none { options.borderHex = ink(style.borderHex ?? accentHex) }
        if style.depth == .glow {
            // A glow is light of the charts' color.
            options.shadowHex = options.chartHex
        } else if let shadow = style.shadowHex, !isKept(shadow) {
            options.shadowHex = ColorMath.recolor(shadow, to: hex)
        }
        // Lines and parts of a whole (macros, categories): shades of the same family instead of the usual colors.
        let family = ColorMath.isNeutral(chart) ? hex : options.chartHex ?? hex
        options.seriesHexes = ColorMath.series(from: family).map { ColorMath.tint($0, like: chart, from: former, on: ground, limit: 3) }
        // On a bright flat color, green and red would not be read: the sign carries the meaning.
        if former.contains(where: ColorMath.isVividSurface), let text = options.textHex {
            options.positiveHex = text
            options.negativeHex = text
        }
        let painted: BackgroundStyle
        if case .color = background { painted = .color(ground[0]) } else { painted = background }
        return StyleLook(id: id, name: name, summary: summary, family: self.family, themeID: themeID, accentHex: ink(accentHex),
                         background: painted, font: font, style: options)
    }

    /// The colors behind the text: one, or the two of a gradient. Empty for glass and for the original styles.
    private var surfaces: [String] {
        switch background {
        case let .color(hex): [hex]
        case .gradient: style.gradient.map { [$0.startHex, $0.endHex] } ?? []
        default: []
        }
    }

    /// The shortest way from one hue to another (−0.5…0.5).
    private static func turn(from start: Double, to end: Double) -> Double {
        let way = end - start
        return way > 0.5 ? way - 1 : way < -0.5 ? way + 1 : way
    }

    /// Everything of the style but its colors: no two styles of the library share it.
    fileprivate var shape: StyleShape? {
        accentHex == nil || surfaces.isEmpty ? nil : StyleShape(themeID: themeID, font: font, background: background, style: style)
    }
}

/// A look without its colors: tells which style of the library a widget wears, whatever its colors.
struct StyleShape: Hashable {
    private let themeID: ThemeID
    private let font: FontChoice
    private let isGradient: Bool
    private let style: StyleOptions

    /// Nil for a photo, glass or the background of a theme: nothing to repaint there.
    init?(themeID: ThemeID, font: FontChoice, background: BackgroundStyle, style: StyleOptions) {
        switch background {
        case .color: isGradient = false
        case .gradient: isGradient = true
        default: return nil
        }
        var bare = style.look
        bare.textHex = nil
        bare.secondaryHex = nil
        bare.numberHex = nil
        bare.iconHex = nil
        bare.chartHex = nil
        bare.positiveHex = nil
        bare.negativeHex = nil
        bare.panelHex = nil
        bare.borderHex = nil
        bare.shadowHex = nil
        bare.seriesHexes = []
        bare.rowColors = [:]
        bare.recolor = false
        bare.gradient = style.gradient.map { GradientSpec(startHex: "", endHex: "", direction: $0.direction, intensity: $0.intensity) }
        self.themeID = themeID
        self.font = font
        self.style = bare
    }
}

extension StyleCatalog {
    fileprivate static let byShape: [StyleShape: StyleLook] = Dictionary(
        all.compactMap { look in look.shape.map { ($0, look) } }, uniquingKeysWith: { first, _ in first }
    )
    /// How many styles can be told by their shape (all of them, checked by a test).
    static var shapeCount: Int { byShape.count }
}

extension WidgetDesign {
    /// The style of the library this widget wears, in its colors or any others. Nil once another setting was changed, and
    /// for the original styles, glass and photos.
    var wornLook: StyleLook? {
        StyleShape(themeID: themeID, font: font, background: background, style: style).flatMap { StyleCatalog.byShape[$0] }
    }

    /// The free color its style was repainted in, nil in the style's own colors or any others.
    var wornTint: String? {
        guard let look = wornLook, !look.matches(self) else { return nil }
        return Palette.freeAccents.first { look.tinted($0.hex).matches(self) }?.hex
    }
}

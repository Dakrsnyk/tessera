import Foundation

enum BackgroundStyle: Codable, Hashable {
    /// The theme's own background.
    case theme
    /// A flat color picked by the user.
    case color(String)
    /// A soft gradient built from the accent color, or the person's own (`StyleOptions.gradient`).
    case gradient
    /// A photo stored in the shared container, identified by file name.
    case photo(String)
    /// Frosted glass tinted with the accent. Widgets can't blur the wallpaper behind them:
    /// the frost, the tint and the reflections are drawn.
    case glass

    var isPremium: Bool { self != .theme }

    var title: String {
        switch self {
        case .theme: tr("Thème")
        case .color: tr("Couleur")
        case .gradient: tr("Dégradé")
        case .photo: tr("Photo")
        case .glass: tr("Verre")
        }
    }
}

enum FontChoice: String, Codable, CaseIterable, Identifiable {
    case theme, standard, rounded, serif, mono
    var id: String { rawValue }

    var title: String {
        switch self {
        case .theme: tr("Thème")
        case .standard: tr("Standard")
        case .rounded: tr("Arrondie")
        case .serif: tr("Serif")
        case .mono: tr("Mono")
        }
    }

    var isPremium: Bool { self == .serif || self == .mono }
}

enum ContentAlignment: String, Codable, CaseIterable, Identifiable {
    case leading, center
    var id: String { rawValue }

    var title: String {
        switch self {
        case .leading: tr("À gauche")
        case .center: tr("Centré")
        }
    }
}

/// A widget the user has designed in the app. Widgets on the Home Screen point to one of these.
struct WidgetDesign: Codable, Identifiable, Hashable {
    var id: UUID
    var name: String
    var kind: WidgetKind
    var themeID: ThemeID
    var accentHex: String
    var background: BackgroundStyle
    var font: FontChoice
    var showsTitle: Bool
    var showsDetails: Bool
    var alignment: ContentAlignment
    var options: DesignOptions
    var isFavorite: Bool
    var createdAt: Date
    var updatedAt: Date
    var lastUsedAt: Date?
    /// The size the widget was created for (small, medium or large). Nil for widgets made before sizes
    /// were chosen: they show at their smallest size.
    var format: WidgetFormat?
    /// Everything the Studio changes beyond the style (theme): colors, border, depth, shapes, text,
    /// icons, layout, chart, density and hidden parts. Left at its defaults, the style decides.
    var style: StyleOptions

    init(
        id: UUID = UUID(),
        name: String? = nil,
        kind: WidgetKind,
        themeID: ThemeID = .minimal,
        accentHex: String = Palette.defaultAccent,
        background: BackgroundStyle = .theme,
        font: FontChoice = .theme,
        showsTitle: Bool = true,
        showsDetails: Bool = true,
        alignment: ContentAlignment = .leading,
        options: DesignOptions = DesignOptions(),
        isFavorite: Bool = false,
        format: WidgetFormat? = nil,
        style: StyleOptions = StyleOptions()
    ) {
        self.id = id
        self.name = name ?? kind.title
        self.kind = kind
        self.themeID = themeID
        self.accentHex = accentHex
        self.background = background
        self.font = font
        self.showsTitle = showsTitle
        self.showsDetails = showsDetails
        self.alignment = alignment
        self.options = options
        self.isFavorite = isFavorite
        self.format = format
        self.style = style
        self.createdAt = Date()
        self.updatedAt = Date()
        self.lastUsedAt = nil
    }

    enum CodingKeys: String, CodingKey {
        case id, name, kind, themeID, accentHex, background, font, showsTitle, showsDetails
        case alignment, options, isFavorite, createdAt, updatedAt, lastUsedAt, format, style
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        if let decoded = try? c.decode(WidgetKind.self, forKey: .kind) {
            kind = decoded
        } else if let first = (try? c.decodeIfPresent(DesignOptions.self, forKey: .options))?.parts.first {
            // A combination led by a widget of a removed kind (the weather) takes its first remaining widget's kind.
            kind = first.kind
        } else {
            kind = try c.decode(WidgetKind.self, forKey: .kind)
        }
        name = (try? c.decodeIfPresent(String.self, forKey: .name)) ?? kind.title
        themeID = (try? c.decodeIfPresent(ThemeID.self, forKey: .themeID)) ?? .minimal
        accentHex = (try? c.decodeIfPresent(String.self, forKey: .accentHex)) ?? Palette.defaultAccent
        background = (try? c.decodeIfPresent(BackgroundStyle.self, forKey: .background)) ?? .theme
        font = (try? c.decodeIfPresent(FontChoice.self, forKey: .font)) ?? .theme
        showsTitle = (try? c.decodeIfPresent(Bool.self, forKey: .showsTitle)) ?? true
        showsDetails = (try? c.decodeIfPresent(Bool.self, forKey: .showsDetails)) ?? true
        alignment = (try? c.decodeIfPresent(ContentAlignment.self, forKey: .alignment)) ?? .leading
        options = (try? c.decodeIfPresent(DesignOptions.self, forKey: .options)) ?? DesignOptions()
        isFavorite = (try? c.decodeIfPresent(Bool.self, forKey: .isFavorite)) ?? false
        createdAt = (try? c.decodeIfPresent(Date.self, forKey: .createdAt)) ?? Date()
        updatedAt = (try? c.decodeIfPresent(Date.self, forKey: .updatedAt)) ?? Date()
        lastUsedAt = try? c.decodeIfPresent(Date.self, forKey: .lastUsedAt)
        format = try? c.decodeIfPresent(WidgetFormat.self, forKey: .format)
        style = (try? c.decodeIfPresent(StyleOptions.self, forKey: .style)) ?? StyleOptions()
    }

    var theme: WidgetTheme { ThemeCatalog.theme(themeID) }

    /// The style actually drawn: the person's settings over the style's own starting values.
    var effectiveStyle: StyleOptions { style.over(theme.preset) }

    /// The Premium features this design relies on, used to explain what a save would unlock.
    var premiumFeatures: [String] {
        var features: [String] = []
        // A combined widget needs Premium as soon as one of the widgets inside does.
        for part in partDesigns where part.kind.isPremium {
            features.append(tr("Widget \(part.kind.title)"))
        }
        if usesCustomIcon { features.append(tr("Icône personnalisée")) }
        // A free style of the library, whole (in its colors or a free one): nothing in its look needs Premium.
        if usesPremiumLook, freeLook != nil { return features }
        if theme.isPremium { features.append(tr("Style \(theme.name)")) }
        if background.isPremium { features.append(tr("Fond \(background.title.lowercased())")) }
        if font.isPremium { features.append(tr("Police \(font.title)")) }
        if !Palette.freeAccents.contains(where: { $0.hex == accentHex }) { features.append(tr("Couleur personnalisée")) }
        for feature in style.premiumFeatures where !features.contains(feature) { features.append(feature) }
        return features
    }

    var usesPremiumFeatures: Bool { !premiumFeatures.isEmpty }

    /// Whether something in the look needs Premium, taken setting by setting. Quick: asked before the closed free styles
    /// (`freeLook`) are looked through, which the free widgets of the original styles never need.
    private var usesPremiumLook: Bool {
        theme.isPremium || background.isPremium || font.isPremium
            || !Palette.freeAccents.contains { $0.hex == accentHex } || !style.premiumFeatures.isEmpty
    }

    /// Whether the person picked the icon of the widget, or of one of the widgets inside.
    private var usesCustomIcon: Bool {
        isCombo ? options.parts.contains { $0.options.iconSymbol != nil } : options.iconSymbol != nil
    }

    /// What a free user sees when a design uses Premium styling: same content, free look. A closed free style stays whole.
    func downgradedForFree() -> WidgetDesign {
        var copy = self
        copy.options.iconSymbol = nil
        for index in copy.options.parts.indices { copy.options.parts[index].options.iconSymbol = nil }
        if usesPremiumLook, freeLook != nil { return copy }
        if theme.isPremium { copy.themeID = .minimal }
        if background.isPremium { copy.background = .theme }
        if font.isPremium { copy.font = .theme }
        if !Palette.freeAccents.contains(where: { $0.hex == accentHex }) { copy.accentHex = Palette.defaultAccent }
        copy.style = style.withoutPremium()
        return copy
    }

    static func starter(for kind: WidgetKind) -> WidgetDesign {
        WidgetDesign(kind: kind)
    }
}

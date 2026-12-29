import Foundation

// The styles of the library given with the free plan (PDG, 2026-12-29), as closed models: the whole style, exactly as it
// was designed, in its own colors or repainted in one of the 8 free colors (`StyleLook.tinted`, StyleRepaint.swift).
// A single other setting changed and the widget is an ordinary Premium one again, so a free style never lends its
// texture, font or border to a mix.
//
// The rule lives in one place, `WidgetDesign.freeLook`: `premiumFeatures` (the Studio's save, « Mes styles », merged
// widgets, the Store) and `downgradedForFree` (the widget on the Home Screen) both ask it. Nothing is stored in the widget
// but its look: it is compared with the official model each time.
//
// Careful: changing one of these styles in the library (or `tinted`, or the `ColorMath` functions it uses) turns the free widgets already placed in it into
// Premium ones. See docs/memoire/Pieges-connus.md.

extension StyleCatalog {
    /// The closed free styles, in the order of their row.
    static let closedFreeIDs: [String] = [
        "aura-halo", "prime-carte-noire", "luxe-noir-or", "riche-velours", "coquette-ruban", "pixel-8bit", "jeu-hud",
        "cyber-neon-pluie", "y2k-mp3", "brut-jaune", "nat-ocean", "nat-foret", "nat-desert", "sp-salle", "sp-montre",
    ]

    static let closedFree: [StyleLook] = closedFreeIDs.compactMap { look($0) }

    /// Each closed style as designed, then in each free color.
    struct ClosedVariant {
        let look: StyleLook
        /// The free color it was given, nil in its own colors.
        let tint: String?
        /// The model the widget must be equal to.
        let model: StyleLook
    }

    static let closedVariants: [ClosedVariant] = closedFree.flatMap { look in
        [ClosedVariant(look: look, tint: nil, model: look)]
            + Palette.freeAccents.map { ClosedVariant(look: look, tint: $0.hex, model: look.tinted($0.hex)) }
    }
}

extension StyleLook {
    /// A free style that only comes whole: its color changes, nothing else.
    var isClosed: Bool { isFree && accentHex != nil }
}

extension WidgetDesign {
    private var closedVariant: StyleCatalog.ClosedVariant? {
        // `matches` lets a person's photo stand for the background of the style: not here, a photo is Premium.
        StyleCatalog.closedVariants.first { $0.model.background == background && $0.model.matches(self) }
    }

    /// The closed free style this widget wears, untouched but for its free color. Nil for every other look, the 4
    /// original styles included (their settings stay open, as before).
    var freeLook: StyleLook? { closedVariant?.look }

    /// The free color given to its closed style (nil: the style's own colors, or another look).
    var freeTint: String? { closedVariant?.tint }
}

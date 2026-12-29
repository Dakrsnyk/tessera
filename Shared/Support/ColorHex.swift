import SwiftUI
import UIKit

extension Color {
    /// Accepts "RRGGBB" or "RRGGBBAA", with or without a leading "#".
    init(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if value.hasPrefix("#") { value.removeFirst() }
        let number = UInt64(value, radix: 16) ?? 0
        let r, g, b, a: Double
        if value.count == 8 {
            r = Double((number >> 24) & 0xFF) / 255
            g = Double((number >> 16) & 0xFF) / 255
            b = Double((number >> 8) & 0xFF) / 255
            a = Double(number & 0xFF) / 255
        } else {
            r = Double((number >> 16) & 0xFF) / 255
            g = Double((number >> 8) & 0xFF) / 255
            b = Double(number & 0xFF) / 255
            a = 1
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: a)
    }

    /// A color that switches with the system appearance.
    init(light: String, dark: String) {
        self.init(uiColor: UIColor { traits in
            UIColor(Color(hex: traits.userInterfaceStyle == .dark ? dark : light))
        })
    }

    var hexString: String {
        let color = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        let clamp = { (v: CGFloat) in Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "%02X%02X%02X", clamp(r), clamp(g), clamp(b))
    }
}

enum ColorMath {
    /// Relative luminance of an sRGB hex color (0 = black, 1 = white).
    static func luminance(_ hex: String) -> Double {
        let color = UIColor(Color(hex: hex))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        func channel(_ c: CGFloat) -> Double {
            let v = Double(c)
            return v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }

    static func isLight(_ hex: String) -> Bool {
        luminance(hex) > 0.42
    }

    /// The color between `from` (t = 0) and `to` (t = 1).
    static func mix(_ from: String, _ to: String, _ t: Double) -> String {
        let a = UIColor(Color(hex: from)), b = UIColor(Color(hex: to))
        var r1: CGFloat = 0, g1: CGFloat = 0, b1: CGFloat = 0, a1: CGFloat = 0
        var r2: CGFloat = 0, g2: CGFloat = 0, b2: CGFloat = 0, a2: CGFloat = 0
        a.getRed(&r1, green: &g1, blue: &b1, alpha: &a1)
        b.getRed(&r2, green: &g2, blue: &b2, alpha: &a2)
        let k = CGFloat(min(max(t, 0), 1))
        let clamp = { (v: CGFloat) in Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "%02X%02X%02X", clamp(r1 + (r2 - r1) * k), clamp(g1 + (g2 - g1) * k), clamp(b1 + (b2 - b1) * k))
    }

    // MARK: Recoloring a style

    /// Red, green and blue (0…1) of a "RRGGBB" hex (an alpha pair, if any, is ignored).
    static func rgb(_ hex: String) -> (r: Double, g: Double, b: Double) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if value.hasPrefix("#") { value.removeFirst() }
        let number = UInt64(value.prefix(6), radix: 16) ?? 0
        return (Double((number >> 16) & 0xFF) / 255, Double((number >> 8) & 0xFF) / 255, Double(number & 0xFF) / 255)
    }

    static func hex(_ r: Double, _ g: Double, _ b: Double) -> String {
        let clamp = { (v: Double) in Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "%02X%02X%02X", clamp(r), clamp(g), clamp(b))
    }

    /// Hue (0…1), saturation and lightness of a hex color.
    static func hsl(_ hex: String) -> (h: Double, s: Double, l: Double) {
        let (r, g, b) = rgb(hex)
        let high = max(r, g, b), low = min(r, g, b)
        let l = (high + low) / 2
        guard high - low > 0.0001 else { return (0, 0, l) }
        let d = high - low
        let s = l > 0.5 ? d / (2 - high - low) : d / (high + low)
        var h: Double
        if high == r {
            h = (g - b) / d + (g < b ? 6 : 0)
        } else if high == g {
            h = (b - r) / d + 2
        } else {
            h = (r - g) / d + 4
        }
        h /= 6
        return (h, s, l)
    }

    static func fromHSL(_ h: Double, _ s: Double, _ l: Double) -> (r: Double, g: Double, b: Double) {
        guard s > 0.0001 else { return (l, l, l) }
        func channel(_ p: Double, _ q: Double, _ t0: Double) -> Double {
            var t = t0
            if t < 0 { t += 1 }
            if t > 1 { t -= 1 }
            if t < 1.0 / 6 { return p + (q - p) * 6 * t }
            if t < 0.5 { return q }
            if t < 2.0 / 3 { return p + (q - p) * (2.0 / 3 - t) * 6 }
            return p
        }
        let q = l < 0.5 ? l * (1 + s) : l + s - l * s
        let p = 2 * l - q
        return (channel(p, q, h + 1.0 / 3), channel(p, q, h), channel(p, q, h - 1.0 / 3))
    }

    /// Relative luminance computed without UIKit (same formula as `luminance`).
    static func relativeLuminance(_ r: Double, _ g: Double, _ b: Double) -> Double {
        func channel(_ v: Double) -> Double { v <= 0.03928 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }

    /// A style's color in the hue of the main color: it keeps its brightness (so text stays readable
    /// on its background), takes the main color's hue, and grays or whites take a tint of it.
    /// `surface`: backgrounds and panels, which never stay pure white or pure black.
    static func recolor(_ hex: String, to main: String, surface: Bool = false) -> String {
        let (r, g, b) = rgb(hex)
        let original = hsl(hex)
        let target = hsl(main)
        var goal = relativeLuminance(r, g, b)
        if surface { goal = min(max(goal, 0.008), 0.8) }
        let isNeutral = original.s < 0.14 || original.l > 0.95 || original.l < 0.05
        var saturation: Double
        if isNeutral {
            // Surfaces take a clear tint, text a light one.
            let strength = surface || original.l > 0.85 || original.l < 0.15 ? 0.55 : 0.32
            saturation = target.s * strength
        } else {
            saturation = (original.s + target.s) / 2
        }
        // A gray main color gives a gray style.
        if target.s < 0.08 { saturation = target.s }
        // The lightness that gives the same brightness in the new hue.
        var low = 0.0, high = 1.0
        for _ in 0..<16 {
            let mid = (low + high) / 2
            let c = fromHSL(target.h, saturation, mid)
            if relativeLuminance(c.r, c.g, c.b) < goal { low = mid } else { high = mid }
        }
        let c = fromHSL(target.h, saturation, (low + high) / 2)
        return self.hex(c.r, c.g, c.b)
    }

    /// The contrast of WCAG between two relative luminances.
    static func contrast(_ a: Double, _ b: Double) -> Double { (max(a, b) + 0.05) / (min(a, b) + 0.05) }

    /// Relative luminance of a hex color, without UIKit.
    static func light(_ hex: String) -> Double {
        let (r, g, b) = rgb(hex)
        return relativeLuminance(r, g, b)
    }

    /// The color of this hue and saturation that has this luminance (`lighter`: the end just above it).
    private static func color(hue: Double, saturation: Double, luminance goal: Double, lighter: Bool = true) -> String {
        var bottom = 0.0, top = 1.0
        for _ in 0..<18 {
            let mid = (bottom + top) / 2
            let c = fromHSL(hue, saturation, mid)
            if relativeLuminance(c.r, c.g, c.b) < goal { bottom = mid } else { top = mid }
        }
        let c = fromHSL(hue, saturation, lighter ? top : bottom)
        return hex(c.r, c.g, c.b)
    }

    /// A color for an element of a style whose surfaces went from `former` to `surfaces`: the color itself when it reads as
    /// well there as the style's own color did (`limit` at most is asked), else the same hue, just lighter or darker, on the
    /// same side of the surface.
    static func tint(_ main: String, like original: String, from former: [String], on surfaces: [String], limit: Double = 4.5) -> String {
        let before = former.map(light), now = surfaces.map(light)
        guard let low = before.min(), let high = before.max(), let nowLow = now.min(), let nowHigh = now.max() else { return main }
        let own = light(original), wanted = light(main)
        let isLighter = own >= (low + high) / 2
        let needed = min(limit, contrast(own, isLighter ? high : low))
        let goal = isLighter ? max(wanted, needed * (nowHigh + 0.05) - 0.05) : min(wanted, (nowLow + 0.05) / needed - 0.05)
        guard abs(goal - wanted) > 0.0001 else { return main }
        let target = hsl(main)
        // The end on the readable side, so that rounding never loses the contrast.
        return color(hue: target.h, saturation: target.s, luminance: min(max(goal, 0), 1), lighter: isLighter)
    }

    /// Whites, blacks, grays and silver: they go with every color.
    static func isNeutral(_ hex: String) -> Bool {
        let c = hsl(hex)
        return c.s < 0.08 || c.l > 0.95 || c.l < 0.06 || (c.l > 0.72 && c.s < 0.2)
    }

    /// Gold, brass and bronze (not a fluo yellow).
    static func isGold(_ hex: String) -> Bool {
        let c = hsl(hex)
        return c.h >= 0.083 && c.h <= 0.142 && c.s >= 0.3 && c.l >= 0.45 && (c.s <= 0.86 || (c.h > 0.11 && c.l > 0.6))
    }

    /// A flat, bright background (a poster yellow), which stays as bright in another color.
    static func isVividSurface(_ hex: String) -> Bool {
        let c = hsl(hex)
        return c.s > 0.8 && c.l < 0.75 && light(hex) > 0.42
    }

    /// The background of a style in another color: as dark or as light as it was, so that the style keeps its mood, but
    /// clearly of that color, blacks and whites included. `shift` moves the hue a little (the second color of a gradient).
    static func surface(_ hex: String, in main: String, shift: Double = 0) -> String {
        let own = hsl(hex), target = hsl(main), luminance = light(hex)
        let isGray = target.s < 0.2
        var goal = luminance
        var saturation: Double
        if luminance < 0.18 {
            goal = max(luminance, 0.014)
            saturation = own.s > 0.14 && own.l > 0.05 ? min(max((own.s + target.s) / 2, 0.55), 0.8) : 0.55
        } else if isVividSurface(hex) {
            goal = max(light(main), 0.34)
            saturation = target.s
        } else {
            goal = min(luminance, 0.8)
            saturation = own.s < 0.14 ? target.s * 0.45 : max(own.s * 0.6, 0.6) * target.s.squareRoot()
        }
        if isGray { saturation = target.s }
        let hue = isGray ? target.h : (target.h + shift + 1).truncatingRemainder(dividingBy: 1)
        return color(hue: hue, saturation: saturation, luminance: goal)
    }

    /// The text of a style whose background took another color: as light as it was, with a touch of that color.
    static func text(_ hex: String, in main: String, from former: [String], on surfaces: [String]) -> String {
        let own = hsl(hex), target = hsl(main)
        var ink = hex
        if own.l > 0.001, own.l < 0.999 {
            let saturation = target.s * (own.l > 0.85 || own.l < 0.2 ? 0.55 : 0.3)
            ink = color(hue: target.h, saturation: saturation, luminance: light(hex))
        }
        return tint(ink, like: hex, from: former, on: surfaces, limit: 7)
    }

    /// The hue that goes with the main color, for the second color of a two-color style: its neighbour, never a clash.
    static func companion(of main: String) -> String {
        let c = hsl(main)
        let isWarm = c.h < 0.17 || c.h > 0.97
        let hue = (c.h + (isWarm ? -0.09 : 0.11) + 1).truncatingRemainder(dividingBy: 1)
        let color = fromHSL(hue, c.s, c.l)
        return hex(color.r, color.g, color.b)
    }

    /// Colors for lines and parts of a whole (macros, categories) drawn from one main color:
    /// the color itself, then neighbouring hues and shades, all in the same family.
    static func series(from main: String, count: Int = 6) -> [String] {
        let base = hsl(main)
        let s = max(base.s, 0.35)
        let steps: [(Double, Double)] = [(0, 0), (0.08, 0.12), (-0.08, -0.1), (0.16, 0.2), (-0.14, 0.05), (0.04, -0.2)]
        return steps.prefix(count).enumerated().map { index, step in
            if index == 0 { return main.uppercased() }
            var h = base.h + step.0
            if h < 0 { h += 1 }
            if h > 1 { h -= 1 }
            let l = min(max(base.l + step.1, 0.28), 0.78)
            let c = fromHSL(h, base.s < 0.08 ? base.s : s, l)
            return hex(c.r, c.g, c.b)
        }
    }

    /// Mixes a hex color toward black (negative amount) or white (positive amount).
    static func shade(_ hex: String, _ amount: Double) -> String {
        let color = UIColor(Color(hex: hex))
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getRed(&r, green: &g, blue: &b, alpha: &a)
        let target: CGFloat = amount >= 0 ? 1 : 0
        let t = CGFloat(min(abs(amount), 1))
        let mix = { (c: CGFloat) in c + (target - c) * t }
        let clamp = { (v: CGFloat) in Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "%02X%02X%02X", clamp(mix(r)), clamp(mix(g)), clamp(mix(b)))
    }
}

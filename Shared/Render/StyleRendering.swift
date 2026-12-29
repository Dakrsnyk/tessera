import SwiftUI
import UIKit
import WidgetKit

// MARK: - Icons

/// Picks the variant of an SF Symbol that matches an icon family (filled, outlined, in a circle, in a
/// square), so every icon of a widget looks alike. A variant that doesn't exist keeps the original.
enum SymbolFamily {
    private static var cache: [String: String] = [:]
    private static let lock = NSLock()

    static func resolve(_ name: String, family: IconFamily) -> String {
        guard family != .theme else { return name }
        let key = "\(family.rawValue)|\(name)"
        lock.lock()
        if let cached = cache[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()
        let base = baseName(name)
        let candidates: [String]
        switch family {
        case .theme: candidates = [name]
        case .filled: candidates = [base + ".fill", name]
        case .outlined: candidates = [base, name]
        case .circled: candidates = [base + ".circle.fill", base + ".circle", name]
        case .squared: candidates = [base + ".square.fill", base + ".square", name]
        }
        let found = candidates.first { UIImage(systemName: $0) != nil } ?? name
        lock.lock()
        cache[key] = found
        lock.unlock()
        return found
    }

    /// "flame.circle.fill" → "flame".
    static func baseName(_ name: String) -> String {
        var result = name
        var changed = true
        while changed {
            changed = false
            for suffix in [".fill", ".circle", ".square"] where result.hasSuffix(suffix) && result.count > suffix.count {
                result.removeLast(suffix.count)
                changed = true
            }
        }
        return result
    }
}

/// An icon drawn with the widget's icon style: plain, in a colored circle or square, outlined, or hidden.
struct StyledIcon: View {
    let symbol: String
    let style: ResolvedStyle
    var size: CGFloat = 11
    var color: Color?

    var body: some View {
        icon.widgetAccentable().marksElement(.icon)
    }

    @ViewBuilder private var icon: some View {
        let points = size * CGFloat(style.options.iconScale)
        let name = style.symbol(symbol)
        let tint = color ?? style.icon
        switch style.iconStyle {
        case .none:
            EmptyView()
        case .plain, .theme:
            Image(systemName: name)
                .font(.system(size: points, weight: .semibold))
                .foregroundStyle(tint)
        case .circle:
            Image(systemName: name)
                .font(.system(size: points * 0.9, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: points * 2, height: points * 2)
                .background(tint.opacity(0.18), in: Circle())
        case .square:
            Image(systemName: name)
                .font(.system(size: points * 0.9, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: points * 2, height: points * 2)
                .background(tint.opacity(0.18), in: RoundedRectangle(cornerRadius: style.radius(points * 0.55), style: .continuous))
        case .outline:
            Image(systemName: name)
                .font(.system(size: points * 0.85, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: points * 2, height: points * 2)
                .overlay { Circle().strokeBorder(tint.opacity(0.75), lineWidth: 1) }
        }
    }
}

// MARK: - Depth

/// Shadows, glow and relief, drawn inside the widget: iOS draws the widget's own edge and doesn't
/// let an app shade it, so depth goes on the numbers, charts and cards.
struct StyleDepth: ViewModifier {
    let style: ResolvedStyle

    @ViewBuilder func body(content: Content) -> some View {
        let o = style.options
        let radius = CGFloat(o.shadowRadius)
        let opacity = o.shadowOpacity
        let offset = CGFloat(o.shadowOffset)
        switch o.depth {
        case .none:
            content
        case .soft:
            content.shadow(color: style.shadowColor.opacity(opacity * 0.7), radius: radius * 0.5, x: 0, y: offset * 0.6)
        case .strong:
            content.shadow(color: style.shadowColor.opacity(min(1, opacity * 1.6)), radius: radius * 0.8, x: 0, y: offset * 1.3)
        case .glow:
            content
                .shadow(color: style.shadowColor.opacity(min(1, opacity * 2.2)), radius: radius * 0.9)
                .shadow(color: style.shadowColor.opacity(min(1, opacity * 1.2)), radius: radius * 0.3)
        case .floating:
            content.shadow(color: style.shadowColor.opacity(opacity), radius: radius * 1.5, x: 0, y: offset * 2.5)
        case .embossed:
            content
                .shadow(color: Color.white.opacity(style.isDarkSurface ? 0.16 : 0.85), radius: 0, x: -0.8, y: -0.8)
                .shadow(color: Color.black.opacity(style.isDarkSurface ? 0.6 : 0.25), radius: 0.6, x: 0.8, y: 0.9)
        case .hardShadow:
            let shift = max(2, offset)
            content.shadow(color: style.shadowColor.opacity(min(1, opacity * 2.5)), radius: 0, x: shift, y: shift)
        case .longShadow:
            // Each shadow casts the previous ones: offsets 1, 3, 7 then 13 points, in one flat 45 degree streak.
            let tone = style.shadowColor.opacity(min(1, max(0.35, opacity * 2.5)))
            content
                .shadow(color: tone, radius: 0, x: 1, y: 1)
                .shadow(color: tone, radius: 0, x: 2, y: 2)
                .shadow(color: tone, radius: 0, x: 4, y: 4)
                .shadow(color: tone, radius: 0, x: 6, y: 6)
        }
    }
}

extension View {
    func styleDepth(_ style: ResolvedStyle) -> some View {
        modifier(StyleDepth(style: style))
    }
}

// MARK: - Border

/// The border follows the widget's own outline (ContainerRelativeShape), whatever size iOS gives it.
struct StyleBorder: View {
    let style: ResolvedStyle

    var body: some View {
        let o = style.options
        let width = CGFloat(o.borderWidth)
        let color = style.borderColor
        switch o.border {
        case .none:
            EmptyView()
        case .solid:
            ContainerRelativeShape().strokeBorder(color, lineWidth: width)
        case .dashed:
            ContainerRelativeShape().strokeBorder(color, style: StrokeStyle(lineWidth: width, dash: [width * 4 + 2, width * 2.5 + 2]))
        case .dotted:
            ContainerRelativeShape().strokeBorder(color, style: StrokeStyle(lineWidth: width, lineCap: .round, dash: [0.1, width * 2.4 + 2]))
        case .double:
            ZStack {
                ContainerRelativeShape().strokeBorder(color, lineWidth: width)
                ContainerRelativeShape().inset(by: width * 2.5 + 1.5).strokeBorder(color, lineWidth: max(0.5, width * 0.6))
            }
        case .glow:
            ZStack {
                ContainerRelativeShape().strokeBorder(color, lineWidth: width * 2.5).blur(radius: width * 3 + 2)
                ContainerRelativeShape().strokeBorder(color, lineWidth: width)
            }
        case .gradient:
            ContainerRelativeShape().strokeBorder(
                AngularGradient(
                    colors: [color, style.primary.opacity(0.3 * o.borderOpacity), color, style.secondary.opacity(0.5 * o.borderOpacity), color],
                    center: .center
                ),
                lineWidth: width
            )
        case .pixel:
            let block = max(3, width * 2)
            PixelFrame(block: block).stroke(color, style: StrokeStyle(lineWidth: block, lineCap: .square, lineJoin: .miter))
        case .ticket:
            ZStack {
                ContainerRelativeShape().strokeBorder(color, lineWidth: width)
                TicketNotches().stroke(color, lineWidth: max(1, width))
            }
        case .stitched:
            let inset = width * 2 + 4
            let dash = [width * 3 + 3, width * 2 + 2]
            ZStack {
                ContainerRelativeShape().inset(by: inset)
                    .strokeBorder(Color.black.opacity(0.22), style: StrokeStyle(lineWidth: width, dash: dash))
                    .offset(x: 0.7, y: 0.7)
                ContainerRelativeShape().inset(by: inset)
                    .strokeBorder(color, style: StrokeStyle(lineWidth: width, dash: dash))
            }
        case .bevel:
            let edge = max(2, width)
            let dark = style.isDarkSurface
            ZStack {
                BevelFrame(edge: edge, light: true).fill(Color.white.opacity((dark ? 0.35 : 0.9) * o.borderOpacity))
                BevelFrame(edge: edge, light: false).fill(Color.black.opacity((dark ? 0.7 : 0.4) * o.borderOpacity))
            }
        case .inset:
            ContainerRelativeShape().inset(by: 7 + width).strokeBorder(color, lineWidth: max(0.5, width * 0.5))
        }
    }
}

/// The widget's outline drawn in blocks: the rounded corners become staircases, kept inside the corner
/// radius iOS gives the widget so that nothing is cut off.
struct PixelFrame: Shape {
    let block: CGFloat
    var radius: CGFloat = 22

    func path(in rect: CGRect) -> Path {
        let inner = rect.insetBy(dx: block / 2, dy: block / 2)
        guard inner.width > radius * 2, inner.height > radius * 2 else { return Path(inner) }
        let steps = max(2, Int((radius / block).rounded()))
        let step = radius / CGFloat(steps)
        // The top left corner, from the left edge up to the top edge, as distances from the two sides:
        // one horizontal band per step, from the lowest (against the side) to the highest.
        var topLeft: [CGPoint] = []
        for band in 0..<steps {
            let bottom = radius - CGFloat(band) * step
            let middle = bottom - step / 2
            let away = radius - middle
            let curve = radius - (radius * radius - away * away).squareRoot()
            let x = (curve / step).rounded() * step
            topLeft.append(CGPoint(x: x, y: bottom))
            topLeft.append(CGPoint(x: x, y: bottom - step))
        }
        topLeft.append(CGPoint(x: radius, y: 0))
        var points: [CGPoint] = topLeft.map { CGPoint(x: inner.minX + $0.x, y: inner.minY + $0.y) }
        points += topLeft.reversed().map { CGPoint(x: inner.maxX - $0.x, y: inner.minY + $0.y) }
        points += topLeft.map { CGPoint(x: inner.maxX - $0.x, y: inner.maxY - $0.y) }
        points += topLeft.reversed().map { CGPoint(x: inner.minX + $0.x, y: inner.maxY - $0.y) }
        var path = Path()
        path.addLines(points)
        path.closeSubpath()
        return path
    }
}

/// Half circles cut into the left and right sides, like the stubs of a ticket.
struct TicketNotches: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius: CGFloat = 5
        var y = rect.minY + 30
        while y < rect.maxY - 30 {
            path.move(to: CGPoint(x: rect.minX, y: y - radius))
            path.addArc(center: CGPoint(x: rect.minX, y: y), radius: radius, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: false)
            path.move(to: CGPoint(x: rect.maxX, y: y - radius))
            path.addArc(center: CGPoint(x: rect.maxX, y: y), radius: radius, startAngle: .degrees(-90), endAngle: .degrees(90), clockwise: true)
            y += 18
        }
        return path
    }
}

/// Two sides of a frame in mitered strips: the top and left ones (light), or the bottom and right ones (dark).
struct BevelFrame: Shape {
    let edge: CGFloat
    let light: Bool

    func path(in rect: CGRect) -> Path {
        let t = edge
        var path = Path()
        if light {
            path.addLines([
                CGPoint(x: rect.minX, y: rect.minY), CGPoint(x: rect.maxX, y: rect.minY),
                CGPoint(x: rect.maxX - t, y: rect.minY + t), CGPoint(x: rect.minX + t, y: rect.minY + t),
                CGPoint(x: rect.minX + t, y: rect.maxY - t), CGPoint(x: rect.minX, y: rect.maxY)
            ])
        } else {
            path.addLines([
                CGPoint(x: rect.maxX, y: rect.maxY), CGPoint(x: rect.minX, y: rect.maxY),
                CGPoint(x: rect.minX + t, y: rect.maxY - t), CGPoint(x: rect.maxX - t, y: rect.maxY - t),
                CGPoint(x: rect.maxX - t, y: rect.minY + t), CGPoint(x: rect.maxX, y: rect.minY)
            ])
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - Texture

/// A fine pattern over the background: grain, paper, dots, grid, lines, stripes, noise, or the
/// motifs of the themed styles (stars, snow, waves, a web, foliage).
struct TextureView: View {
    let kind: TextureKind
    let color: Color
    let opacity: Double

    var body: some View {
        TexturePattern(kind: kind)
            .fill(color.opacity(opacity * strength))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private var strength: Double {
        switch kind {
        case .none: 0
        case .grain: 0.3
        case .paper: 0.22
        case .dots: 0.28
        case .grid: 0.2
        case .lines: 0.16
        case .diagonal: 0.12
        case .noise: 0.35
        case .stars: 0.75
        case .snow: 0.6
        case .waves: 0.3
        case .web: 0.4
        case .leaves: 0.22
        case .scanlines: 0.26
        case .halftone: 0.24
        case .pixels: 0.1
        case .guilloche: 0.35
        case .marble: 0.35
        case .terrazzo: 0.3
        case .linen: 0.28
        case .topo: 0.35
        case .brushed: 0.2
        case .sunburst: 0.14
        }
    }
}

struct TexturePattern: Shape {
    let kind: TextureKind

    func path(in rect: CGRect) -> Path {
        var path = Path()
        switch kind {
        case .none:
            break
        case .scanlines:
            var y = rect.minY
            while y < rect.maxY {
                path.addRect(CGRect(x: rect.minX, y: y, width: rect.width, height: 2))
                y += 5
            }
        case .halftone:
            // Staggered dots, growing toward the bottom right corner.
            let step: CGFloat = 7
            var y = rect.minY + step / 2
            var row = 0
            while y < rect.maxY {
                var x = rect.minX + (row.isMultiple(of: 2) ? step / 2 : step)
                while x < rect.maxX {
                    let progress = (x - rect.minX + y - rect.minY) / max(1, rect.width + rect.height)
                    let size = 0.6 + progress * 4.4
                    path.addEllipse(in: CGRect(x: x - size / 2, y: y - size / 2, width: size, height: size))
                    x += step
                }
                y += step
                row += 1
            }
        case .pixels:
            let side: CGFloat = 6
            var y = rect.minY
            var row = 0
            while y < rect.maxY {
                var x = rect.minX + (row.isMultiple(of: 2) ? 0 : side)
                while x < rect.maxX {
                    path.addRect(CGRect(x: x, y: y, width: side, height: side))
                    x += side * 2
                }
                y += side
                row += 1
            }
        case .guilloche:
            // A rosette of 36 interlaced circles around the center, as on a watch dial.
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let big = max(rect.width, rect.height) * 0.5
            let ring = big * 0.45
            var rosette = Path()
            for index in 0..<36 {
                let angle = CGFloat(index) / 36 * .pi * 2
                let middle = CGPoint(x: center.x + cos(angle) * ring, y: center.y + sin(angle) * ring)
                rosette.addEllipse(in: CGRect(x: middle.x - big * 0.55, y: middle.y - big * 0.55, width: big * 1.1, height: big * 1.1))
            }
            path.addPath(rosette.strokedPath(StrokeStyle(lineWidth: 0.5)))
        case .marble:
            // Veins that drift downward, each step turning a little (fixed seed: always the same stone).
            var generator = TextureRandom(seed: 89)
            var veins = Path()
            for _ in 0..<7 {
                var point = CGPoint(x: rect.minX + CGFloat(generator.next()) * rect.width, y: rect.minY - 4)
                var angle = CGFloat.pi / 2 + (CGFloat(generator.next()) - 0.5) * 1.2
                veins.move(to: point)
                for _ in 0..<80 {
                    angle += (CGFloat(generator.next()) - 0.5) * 0.7
                    angle = min(max(angle, 0.3), CGFloat.pi - 0.3)
                    point = CGPoint(x: point.x + cos(angle) * 5, y: point.y + sin(angle) * 5)
                    veins.addLine(to: point)
                    if point.y > rect.maxY + 4 { break }
                }
            }
            path.addPath(veins.strokedPath(StrokeStyle(lineWidth: 0.9, lineCap: .round, lineJoin: .round)))
        case .terrazzo:
            // Irregular chips of stone, scattered.
            var generator = TextureRandom(seed: 144)
            for _ in 0..<min(Int(rect.width * rect.height / 700), 160) {
                let cx = rect.minX + CGFloat(generator.next()) * rect.width
                let cy = rect.minY + CGFloat(generator.next()) * rect.height
                let size = 2 + CGFloat(generator.next()) * 4
                var chip = Path()
                for corner in 0..<5 {
                    let angle = (CGFloat(corner) + CGFloat(generator.next()) * 0.6) / 5 * .pi * 2
                    let reach = size * (0.6 + CGFloat(generator.next()) * 0.6)
                    let spot = CGPoint(x: cx + cos(angle) * reach, y: cy + sin(angle) * reach)
                    if corner == 0 { chip.move(to: spot) } else { chip.addLine(to: spot) }
                }
                chip.closeSubpath()
                path.addPath(chip)
            }
        case .linen:
            // Two sets of fine threads crossing.
            var y = rect.minY
            while y < rect.maxY {
                path.addRect(CGRect(x: rect.minX, y: y, width: rect.width, height: 0.5))
                y += 3
            }
            var x = rect.minX + 1.5
            while x < rect.maxX {
                path.addRect(CGRect(x: x, y: rect.minY, width: 0.4, height: rect.height))
                x += 3
            }
        case .topo:
            // Contour lines: wobbly closed curves around a point near the top left.
            let center = CGPoint(x: rect.minX + rect.width * 0.3, y: rect.minY + rect.height * 0.4)
            let reach = hypot(rect.width, rect.height)
            var contours = Path()
            var radius: CGFloat = 8
            while radius < reach {
                var angle: CGFloat = 0
                var first = true
                while angle <= CGFloat.pi * 2 {
                    let wobble = 4 * sin(3 * angle + radius / 10) + 3 * sin(5 * angle - radius / 7)
                    let spot = CGPoint(x: center.x + cos(angle) * (radius + wobble), y: center.y + sin(angle) * (radius + wobble))
                    if first { contours.move(to: spot); first = false } else { contours.addLine(to: spot) }
                    angle += 0.15
                }
                contours.closeSubpath()
                radius += 9
            }
            path.addPath(contours.strokedPath(StrokeStyle(lineWidth: 0.7, lineJoin: .round)))
        case .brushed:
            // Fine horizontal strokes of varying thickness, some missing.
            var generator = TextureRandom(seed: 233)
            var y = rect.minY
            while y < rect.maxY {
                if generator.next() > 0.35 {
                    path.addRect(CGRect(x: rect.minX, y: y, width: rect.width, height: 0.3 + CGFloat(generator.next()) * 0.5))
                }
                y += 1.3
            }
        case .sunburst:
            // Alternate wedges from the center, as on a satin dial.
            let center = CGPoint(x: rect.midX, y: rect.midY)
            let reach = hypot(rect.width, rect.height)
            let wedges = 48
            for index in stride(from: 0, to: wedges, by: 2) {
                let a = CGFloat(index) / CGFloat(wedges) * .pi * 2
                let b = CGFloat(index + 1) / CGFloat(wedges) * .pi * 2
                path.move(to: center)
                path.addLine(to: CGPoint(x: center.x + cos(a) * reach, y: center.y + sin(a) * reach))
                path.addLine(to: CGPoint(x: center.x + cos(b) * reach, y: center.y + sin(b) * reach))
                path.closeSubpath()
            }
        case .dots:
            let step: CGFloat = 9
            var y = rect.minY + step / 2
            while y < rect.maxY {
                var x = rect.minX + step / 2
                while x < rect.maxX {
                    path.addEllipse(in: CGRect(x: x - 0.9, y: y - 0.9, width: 1.8, height: 1.8))
                    x += step
                }
                y += step
            }
        case .grid:
            let step: CGFloat = 14
            var x = rect.minX
            while x < rect.maxX {
                path.addRect(CGRect(x: x, y: rect.minY, width: 0.6, height: rect.height))
                x += step
            }
            var y = rect.minY
            while y < rect.maxY {
                path.addRect(CGRect(x: rect.minX, y: y, width: rect.width, height: 0.6))
                y += step
            }
        case .lines:
            var y = rect.minY
            while y < rect.maxY {
                path.addRect(CGRect(x: rect.minX, y: y, width: rect.width, height: 1))
                y += 3
            }
        case .diagonal:
            let step: CGFloat = 7
            var x = rect.minX - rect.height
            while x < rect.maxX {
                path.move(to: CGPoint(x: x, y: rect.maxY))
                path.addLine(to: CGPoint(x: x + rect.height, y: rect.minY))
                path.addLine(to: CGPoint(x: x + rect.height + 2, y: rect.minY))
                path.addLine(to: CGPoint(x: x + 2, y: rect.maxY))
                path.closeSubpath()
                x += step
            }
        case .grain, .noise, .paper:
            var generator = TextureRandom(seed: kind == .paper ? 7 : (kind == .noise ? 13 : 3))
            let area = rect.width * rect.height
            let count = Int(area / (kind == .noise ? 22 : 38))
            let size: CGFloat = kind == .noise ? 1.4 : 1
            for _ in 0..<min(count, 6_000) {
                let x = rect.minX + CGFloat(generator.next()) * rect.width
                let y = rect.minY + CGFloat(generator.next()) * rect.height
                path.addRect(CGRect(x: x, y: y, width: size, height: size))
            }
            if kind == .paper {
                // Fibers: short, thin, slightly slanted strokes.
                for _ in 0..<Int(area / 900) {
                    let x = rect.minX + CGFloat(generator.next()) * rect.width
                    let y = rect.minY + CGFloat(generator.next()) * rect.height
                    let length = 6 + CGFloat(generator.next()) * 10
                    let slant = (CGFloat(generator.next()) - 0.5) * 4
                    path.move(to: CGPoint(x: x, y: y))
                    path.addLine(to: CGPoint(x: x + length, y: y + slant))
                    path.addLine(to: CGPoint(x: x + length, y: y + slant + 0.5))
                    path.addLine(to: CGPoint(x: x, y: y + 0.5))
                    path.closeSubpath()
                }
            }
        case .stars:
            // Star dust of every size, and a few bright stars with four rays.
            var generator = TextureRandom(seed: 21)
            let area = rect.width * rect.height
            for _ in 0..<min(Int(area / 160), 1_500) {
                let x = rect.minX + CGFloat(generator.next()) * rect.width
                let y = rect.minY + CGFloat(generator.next()) * rect.height
                let size = 0.6 + CGFloat(generator.next() * generator.next()) * 1.8
                path.addEllipse(in: CGRect(x: x, y: y, width: size, height: size))
            }
            for _ in 0..<max(2, Int(area / 6_000)) {
                let x = rect.minX + CGFloat(generator.next()) * rect.width
                let y = rect.minY + CGFloat(generator.next()) * rect.height
                let ray = 3 + CGFloat(generator.next()) * 4
                path.addRect(CGRect(x: x - ray, y: y - 0.4, width: ray * 2, height: 0.8))
                path.addRect(CGRect(x: x - 0.4, y: y - ray, width: 0.8, height: ray * 2))
                path.addEllipse(in: CGRect(x: x - 1.2, y: y - 1.2, width: 2.4, height: 2.4))
            }
        case .snow:
            // Round flakes, small far away and bigger close by.
            var generator = TextureRandom(seed: 34)
            for _ in 0..<min(Int(rect.width * rect.height / 260), 900) {
                let x = rect.minX + CGFloat(generator.next()) * rect.width
                let y = rect.minY + CGFloat(generator.next()) * rect.height
                let size = 1.2 + CGFloat(generator.next() * generator.next()) * 3.6
                path.addEllipse(in: CGRect(x: x, y: y, width: size, height: size))
            }
        case .waves:
            // Swell lines, each a little offset from the one above.
            var line = Path()
            var y = rect.minY + 6
            var row = 0
            while y < rect.maxY + 6 {
                let phase = CGFloat(row) * 1.3
                line.move(to: CGPoint(x: rect.minX, y: y + sin(phase) * 3))
                var x = rect.minX
                while x <= rect.maxX {
                    x += 3
                    line.addLine(to: CGPoint(x: x, y: y + sin(x / 11 + phase) * 3))
                }
                y += 11
                row += 1
            }
            path.addPath(line.strokedPath(StrokeStyle(lineWidth: 1, lineCap: .round)))
        case .web:
            // A web spun from the top corner: rays, then threads that sag between them.
            let center = CGPoint(x: rect.minX, y: rect.minY)
            let reach = hypot(rect.width, rect.height)
            let rays = 8
            var web = Path()
            let angles = (0...rays).map { CGFloat($0) / CGFloat(rays) * .pi / 2 }
            for angle in angles {
                web.move(to: center)
                web.addLine(to: CGPoint(x: center.x + cos(angle) * reach, y: center.y + sin(angle) * reach))
            }
            var radius: CGFloat = 14
            while radius < reach {
                for index in 0..<rays {
                    let a = angles[index], b = angles[index + 1]
                    let start = CGPoint(x: center.x + cos(a) * radius, y: center.y + sin(a) * radius)
                    let end = CGPoint(x: center.x + cos(b) * radius, y: center.y + sin(b) * radius)
                    let middle = (a + b) / 2
                    let control = CGPoint(x: center.x + cos(middle) * radius * 0.86, y: center.y + sin(middle) * radius * 0.86)
                    if index == 0 { web.move(to: start) }
                    web.addQuadCurve(to: end, control: control)
                }
                radius *= 1.32
            }
            path.addPath(web.strokedPath(StrokeStyle(lineWidth: 0.8, lineCap: .round, lineJoin: .round)))
        case .leaves:
            // Leaves scattered on a loose grid, each turned its own way.
            var generator = TextureRandom(seed: 55)
            let step: CGFloat = 26
            var y = rect.minY + step / 2
            while y < rect.maxY + step / 2 {
                var x = rect.minX + step / 2
                while x < rect.maxX + step / 2 {
                    let cx = x + (CGFloat(generator.next()) - 0.5) * step * 0.7
                    let cy = y + (CGFloat(generator.next()) - 0.5) * step * 0.7
                    let length = 9 + CGFloat(generator.next()) * 8
                    let width = length * 0.42
                    let angle = CGFloat(generator.next()) * .pi * 2
                    var leaf = Path()
                    leaf.move(to: CGPoint(x: -length / 2, y: 0))
                    leaf.addQuadCurve(to: CGPoint(x: length / 2, y: 0), control: CGPoint(x: 0, y: -width))
                    leaf.addQuadCurve(to: CGPoint(x: -length / 2, y: 0), control: CGPoint(x: 0, y: width))
                    leaf.closeSubpath()
                    let turn = CGAffineTransform(translationX: cx, y: cy).rotated(by: angle)
                    path.addPath(leaf, transform: turn)
                    x += step
                }
                y += step
            }
        }
        return path
    }
}

/// The same "random" pattern every time, so a texture never flickers between refreshes.
struct TextureRandom {
    private var state: UInt64

    init(seed: UInt64) { state = seed &* 2_862_933_555_777_941_757 &+ 3_037_000_493 }

    mutating func next() -> Double {
        state = state &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
        return Double((state >> 33) & 0x7FFF_FFFF) / Double(0x7FFF_FFFF)
    }
}

// MARK: - Content

extension ResolvedStyle {
    /// The tile without the parts the person hid, with the colors they picked for its lines.
    func filtered(_ tile: Tile) -> Tile {
        let o = options
        guard !o.hidden.isEmpty || !o.rowColors.isEmpty || !series.isEmpty else { return tile }
        var t = tile
        // A palette or the main color gives the lines and parts their colors, in turn.
        if !series.isEmpty {
            var index = 0
            t.rows = t.rows.map { row in
                guard row.colorHex != nil else { return row }
                var copy = row
                copy.colorHex = seriesColor(at: index)
                index += 1
                return copy
            }
            switch t.visual {
            case let .segments(segments):
                t.visual = .segments(segments.enumerated().map { pair in
                    var copy = pair.element
                    copy.colorHex = seriesColor(at: pair.offset)
                    return copy
                })
            case let .grid(names, rows, colors):
                t.visual = .grid(names: names, rows: rows, colors: colors.indices.map { seriesColor(at: $0) })
            default:
                break
            }
        }
        if o.isHidden("value") {
            t.value = ""
            t.unit = nil
            t.timer = nil
        }
        if o.isHidden("caption") { t.caption = nil }
        if o.isHidden("detail") { t.detail = nil }
        if o.isHidden("visual") { t.visual = .none }
        if o.isHidden("buttons") {
            t.buttons = []
            t.headerButton = nil
        }
        if o.isHidden("footnote") { t.footnote = nil }
        if o.isHidden("rows") {
            t.rows = []
        } else {
            t.rows = t.rows
                .filter { !o.isHidden(tr("row:\($0.id)")) }
                .map { row in
                    var copy = row
                    if let hex = o.rowColors[row.id] { copy.colorHex = hex }
                    return copy
                }
        }
        if case let .segments(segments) = t.visual {
            t.visual = .segments(segments
                .filter { !o.isHidden(tr("seg:\($0.label)")) }
                .map { segment in
                    var copy = segment
                    if let hex = o.rowColors[tr("seg:\(segment.label)")] { copy.colorHex = hex }
                    return copy
                })
        }
        return t
    }
}

extension ResolvedStyle {
    /// The color of the n-th line or part when a palette or the main color colors them.
    func seriesColor(at index: Int) -> String {
        series.isEmpty ? "" : series[index % series.count]
    }
}

extension TileVisual {
    var chartFamily: ChartFamily {
        switch self {
        case .bars, .line: .series
        case .ring, .bar: .progress
        case .segments: .segments
        default: .none
        }
    }

    var seriesValues: [Double]? {
        switch self {
        case let .bars(values, _, _): values
        case let .line(values): values
        default: nil
        }
    }

    var progressValue: Double? {
        switch self {
        case let .ring(progress), let .bar(progress): progress
        default: nil
        }
    }
}

enum ChartText {
    /// A short number for chart labels: 1 234 → "1,2k", 12.5 → "12,5".
    static func short(_ value: Double) -> String {
        let magnitude = abs(value)
        if magnitude >= 1_000_000_000 { return decimal(value / 1_000_000_000) + "G" }
        if magnitude >= 1_000_000 { return decimal(value / 1_000_000) + "M" }
        if magnitude >= 1_000 { return decimal(value / 1_000) + "k" }
        if magnitude >= 100 || value == value.rounded() { return String(Int(value.rounded())) }
        return decimal(value)
    }

    /// About how wide a label is, estimated and never measured: a Japanese sign is as wide as its size, a letter or a
    /// figure a little over half of it, a point or a space less.
    static func width(_ text: String, size: CGFloat) -> CGFloat {
        text.unicodeScalars.reduce(0) { total, scalar in
            let share: CGFloat = scalar.value >= 0x2E80 ? 1 : (".,' \u{00A0}\u{202F}".unicodeScalars.contains(scalar) ? 0.3 : 0.56)
            return total + share * size
        }
    }

    private static func decimal(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Fmt.locale
        // « 125G », not « 124,6G »: three figures say enough above a bar.
        formatter.maximumFractionDigits = abs(value) >= 100 ? 0 : 1
        formatter.minimumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.1f", value)
    }
}

// MARK: - Charts

/// A series drawn as a line, an area, a sparkline or an evolution.
struct SeriesLineChart: View {
    let values: [Double]
    let style: ResolvedStyle
    /// 0: no fill.
    var fillOpacity: Double = 0.28
    var lineWidth: CGFloat = 2
    var showsEndDot = false
    var showsEndValue = false
    /// The first value written at the start of the line: with the last one, the curve has two marks to read it by.
    var showsStartValue = false
    var showsChange = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            if showsChange, let first = values.first, let last = changeEnd {
                let change = first == 0 ? 0 : (last - first) / abs(first)
                HStack(spacing: 4) {
                    Image(systemName: change >= 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.system(size: 9, weight: .bold))
                    Text("\(change >= 0 ? "+" : "")\(Fmt.percent(change))")
                        .font(style.text(10, .semibold).monospacedDigit())
                    Spacer(minLength: 0)
                    Text("\(ChartText.short(first)) → \(ChartText.short(last))")
                        .font(style.text(10).monospacedDigit())
                        .foregroundStyle(style.secondary)
                }
                .foregroundStyle(change >= 0 ? style.positive : style.negative)
                .lineLimit(1)
            }
            GeometryReader { geo in
                let rect = CGRect(origin: .zero, size: geo.size).insetBy(dx: showsEndDot || showsEndValue ? 4 : 0, dy: lineWidth)
                let firstText = showsStartValue ? values.first.map { ChartText.short($0) } : nil
                let lastText = showsEndValue ? values.last.map { ChartText.short($0) } : nil
                let places = Self.labelPlaces(values, first: firstText, last: lastText, in: rect, height: geo.size.height)
                ZStack(alignment: .topLeading) {
                    if fillOpacity > 0 {
                        SparklineShape(values: values, closed: true)
                            .fill(LinearGradient(colors: [style.chart.opacity(fillOpacity), style.chart.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                            .frame(width: rect.width, height: rect.height)
                            .offset(x: rect.minX, y: rect.minY)
                    }
                    SparklineShape(values: values)
                        .stroke(style.chart, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round))
                        .frame(width: rect.width, height: rect.height)
                        .offset(x: rect.minX, y: rect.minY)
                    if showsEndDot || showsEndValue, let end = endPoint(in: rect) {
                        Circle()
                            .fill(style.chart)
                            .frame(width: lineWidth * 2.6, height: lineWidth * 2.6)
                            .position(end)
                    }
                    // Beside the ends of the line, never on the line itself nor on each other; not written without such a place.
                    if let last = lastText, let place = places.last {
                        Text(last)
                            .font(style.text(9, .bold).monospacedDigit())
                            .foregroundStyle(style.primary)
                            .fixedSize()
                            .position(place)
                    }
                    if let first = firstText, let place = places.first {
                        Text(first)
                            .font(style.text(9, .medium).monospacedDigit())
                            .foregroundStyle(style.secondary)
                            .fixedSize()
                            .position(place)
                    }
                }
            }
        }
    }

    /// The value the change is read up to: a last point at 0 is a day not started, so the last day with data counts
    /// (« 95 → 0 » was a « −100 % » that meant nothing).
    private var changeEnd: Double? {
        guard let last = values.last else { return nil }
        if last == 0, values.count > 2, let lastData = values.dropLast().last(where: { $0 != 0 }) { return lastData }
        return last
    }

    /// The places of the first and the last value: clear of the line and of each other, nil when there is no such place.
    static func labelPlaces(_ values: [Double], first: String?, last: String?, in rect: CGRect, height: CGFloat) -> (first: CGPoint?, last: CGPoint?) {
        guard values.count > 1, rect.width > 0, rect.height > 0, let low = values.min(), let high = values.max() else { return (nil, nil) }
        let range = max(high - low, 0.000_001)
        let spacing = rect.width / CGFloat(values.count - 1)
        let heights = values.map { rect.maxY - CGFloat(($0 - low) / range) * rect.height }

        /// The height of the line at an abscissa, straight between its points.
        func line(at x: CGFloat) -> CGFloat {
            let position = min(max(0, (x - rect.minX) / spacing), CGFloat(values.count - 1))
            let index = min(Int(position), values.count - 2)
            return heights[index] + (heights[index + 1] - heights[index]) * (position - CGFloat(index))
        }

        /// Above or under the end, else a little further (`side`: 1 to the right, −1 to the left) where the line has moved away.
        func place(_ text: String, from end: CGPoint, side: CGFloat, avoiding other: CGRect?) -> CGPoint? {
            let half = ChartText.width(text, size: 9) / 2 + 1
            for step in 0...9 {
                let x = end.x + side * (half + CGFloat(step) * 4)
                guard x - half >= rect.minX - 4, x + half <= rect.maxX + 4 else { return nil }
                // Straight between its points, the line is highest and lowest at the sides of the text or at a point between them.
                let between = heights.indices.filter { abs(rect.minX + CGFloat($0) * spacing - x) < half }.map { heights[$0] }
                let under = between + [line(at: x - half), line(at: x + half)]
                guard let top = under.min(), let bottom = under.max() else { return nil }
                let free = [top - 7, bottom + 7].filter { y in
                    y >= 6 && y <= max(6, height - 6) && !(other?.intersects(labelBox(text, at: CGPoint(x: x, y: y))) ?? false)
                }
                if let y = free.min(by: { abs($0 - end.y) < abs($1 - end.y) }) { return CGPoint(x: x, y: y) }
            }
            return nil
        }

        let lastPlace = last.flatMap { place($0, from: CGPoint(x: rect.maxX, y: heights[heights.count - 1]), side: -1, avoiding: nil) }
        var taken: CGRect?
        if let last, let lastPlace { taken = labelBox(last, at: lastPlace) }
        let firstPlace = first.flatMap { place($0, from: CGPoint(x: rect.minX, y: heights[0]), side: 1, avoiding: taken) }
        return (firstPlace, lastPlace)
    }

    /// The room a value takes around its center.
    static func labelBox(_ text: String, at center: CGPoint) -> CGRect {
        let width = ChartText.width(text, size: 9) + 2
        return CGRect(x: center.x - width / 2, y: center.y - 5.5, width: width, height: 11)
    }

    private func endPoint(in rect: CGRect) -> CGPoint? {
        guard values.count > 1, let low = values.min(), let high = values.max(), let last = values.last else { return nil }
        let range = max(high - low, 0.000_001)
        return CGPoint(x: rect.maxX, y: rect.maxY - CGFloat((last - low) / range) * rect.height)
    }
}

/// A series as dots joined by a faint line.
struct SeriesDotsChart: View {
    let values: [Double]
    let style: ResolvedStyle
    var dotSize: CGFloat = 5

    var body: some View {
        GeometryReader { geo in
            let rect = CGRect(origin: .zero, size: geo.size).insetBy(dx: dotSize, dy: dotSize)
            let points = positions(in: rect)
            ZStack(alignment: .topLeading) {
                Path { path in
                    guard let first = points.first else { return }
                    path.move(to: first)
                    for point in points.dropFirst() { path.addLine(to: point) }
                }
                .stroke(style.chart.opacity(0.3), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
                ForEach(Array(points.enumerated()), id: \.offset) { pair in
                    Circle()
                        .fill(pair.offset == points.count - 1 ? style.chart : style.chart.opacity(0.6))
                        .frame(width: dotSize, height: dotSize)
                        .position(pair.element)
                }
            }
        }
    }

    private func positions(in rect: CGRect) -> [CGPoint] {
        guard let low = values.min(), let high = values.max() else { return [] }
        let range = max(high - low, 0.000_001)
        let step = values.count > 1 ? rect.width / CGFloat(values.count - 1) : 0
        return values.enumerated().map { index, value in
            CGPoint(x: rect.minX + CGFloat(index) * step, y: rect.maxY - CGFloat((value - low) / range) * rect.height)
        }
    }
}

/// Two horizontal bars side by side: now against a reference (the average, the goal).
struct ComparisonChart: View {
    let current: Double
    let reference: Double
    let currentLabel: String
    let referenceLabel: String
    let style: ResolvedStyle
    var asPercent = false

    var body: some View {
        let top = max(current, reference, 0.000_1)
        VStack(alignment: .leading, spacing: 6) {
            bar(currentLabel, value: current, ratio: current / top, color: style.chart)
            bar(referenceLabel, value: reference, ratio: reference / top, color: style.secondary.opacity(0.5))
        }
        .frame(maxHeight: .infinity)
    }

    private func bar(_ label: String, value: Double, ratio: Double, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(label).font(style.text(10, .medium)).foregroundStyle(style.secondary)
                Spacer(minLength: 2)
                Text(asPercent ? Fmt.percent(value) : ChartText.short(value))
                    .font(style.text(10, .semibold).monospacedDigit())
                    .foregroundStyle(style.primary)
            }
            .lineLimit(1)
            BarView(progress: ratio, color: color, track: style.track, height: 6 * CGFloat(style.options.chartThickness), radius: style.radius(3 * CGFloat(style.options.chartThickness)))
        }
    }
}

/// A half-circle gauge.
struct GaugeArcChart: View {
    let progress: Double
    let style: ResolvedStyle
    var lineWidth: CGFloat = 10
    var showsValue = false

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height * 2)
            ZStack {
                ArcShape(progress: 1)
                    .stroke(style.options.chartFill ? style.track : Color.clear, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                ArcShape(progress: min(1, max(0, progress)))
                    .stroke(style.chart, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                if showsValue {
                    Text(Fmt.percent(progress))
                        .font(style.number(max(11, side * 0.16)))
                        .foregroundStyle(style.numberColor)
                        .offset(y: side * 0.12)
                }
            }
            .frame(width: side, height: side / 2 + lineWidth / 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

struct ArcShape: Shape {
    let progress: Double

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = min(rect.width / 2, rect.height) - 6
        let center = CGPoint(x: rect.midX, y: rect.maxY - 3)
        path.addArc(center: center, radius: max(radius, 1), startAngle: .degrees(180), endAngle: .degrees(180 + 180 * progress), clockwise: false)
        return path
    }
}

struct PieSlice: Shape {
    let start: Double
    let end: Double
    /// 0: a full pie, otherwise the hole as a fraction of the radius.
    var hole: CGFloat = 0

    func path(in rect: CGRect) -> Path {
        var path = Path()
        let radius = min(rect.width, rect.height) / 2
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let startAngle = Angle.degrees(-90 + 360 * start)
        let endAngle = Angle.degrees(-90 + 360 * end)
        if hole > 0 {
            path.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
            path.addArc(center: center, radius: radius * hole, startAngle: endAngle, endAngle: startAngle, clockwise: true)
        } else {
            path.move(to: center)
            path.addArc(center: center, radius: radius, startAngle: startAngle, endAngle: endAngle, clockwise: false)
        }
        path.closeSubpath()
        return path
    }
}

/// One value as a filled pie.
struct ProgressPieChart: View {
    let progress: Double
    let style: ResolvedStyle
    var showsValue = false

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let slice = PieSlice(start: 0, end: min(1, max(0.001, progress)))
            ZStack {
                Circle().fill(style.options.chartFill ? style.track : Color.clear)
                Circle().strokeBorder(style.chart.opacity(0.35), lineWidth: 1)
                // Without colors, the value written on the slice needs a light slice, drawn by its outline.
                slice.fill(style.chart.opacity(AccentedStyle.fillOpacity(isMonochrome: style.isAccented, carriesText: showsValue, isProminent: true)))
                if AccentedStyle.outlines(isMonochrome: style.isAccented, carriesText: showsValue) {
                    slice.stroke(style.chart, lineWidth: 1.5)
                }
                if showsValue {
                    Text(Fmt.percent(progress))
                        .font(style.number(max(10, side * 0.2)))
                        .foregroundStyle(style.onAccent)
                        .shadow(color: .black.opacity(style.isAccented ? 0 : 0.25), radius: 2)
                }
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// Parts of a whole as a donut or a pie.
struct SegmentsRoundChart: View {
    let segments: [TileSegment]
    let style: ResolvedStyle
    var hole: CGFloat = 0.6
    var showsLegend = false
    var legendLimit = 5
    /// The largest side of the chart, when its names need the width.
    var largest: CGFloat?

    var body: some View {
        let total = max(segments.reduce(0) { $0 + max(0, $1.value) }, 0.000_1)
        let bounds = segments.reduce(into: [(Double, Double)]()) { result, segment in
            let start = result.last?.1 ?? 0
            result.append((start, start + max(0, segment.value) / total))
        }
        HStack(spacing: 12) {
            GeometryReader { geo in
                let side = min(geo.size.width, geo.size.height)
                ZStack {
                    ForEach(Array(segments.enumerated()), id: \.offset) { pair in
                        PieSlice(start: bounds[pair.offset].0, end: bounds[pair.offset].1, hole: hole)
                            .fill(style.partColor(pair.element.colorHex, at: pair.offset))
                    }
                }
                .frame(width: side, height: side)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .aspectRatio(1, contentMode: .fit)
            .frame(maxWidth: largest, maxHeight: largest)
            if showsLegend {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(segments.prefix(legendLimit).enumerated()), id: \.offset) { pair in
                        HStack(spacing: 5) {
                            Circle().fill(style.partColor(pair.element.colorHex, at: pair.offset)).frame(width: 7, height: 7)
                            Text(pair.element.label)
                                .font(style.text(10))
                                .foregroundStyle(style.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Spacer(minLength: 2)
                            // The share is always written: a donut without it explains nothing.
                            Text(Fmt.percent(max(0, pair.element.value) / total))
                                .font(style.text(10, .semibold).monospacedDigit())
                                .foregroundStyle(style.secondary)
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }
                }
            }
        }
    }
}

/// Parts of a whole as vertical bars, each in its own color.
struct SegmentsBarsChart: View {
    let segments: [TileSegment]
    let style: ResolvedStyle
    /// Each bar's name under it.
    var showsNames = false

    var body: some View {
        let top = max(segments.map(\.value).max() ?? 0, 0.000_1)
        GeometryReader { geo in
            HStack(alignment: .bottom, spacing: 6) {
                ForEach(Array(segments.enumerated()), id: \.offset) { pair in
                    VStack(spacing: 2) {
                        if style.options.chartValues {
                            Text(ChartText.short(pair.element.value))
                                .font(style.text(9, .semibold).monospacedDigit())
                                .foregroundStyle(style.secondary)
                                .fixedSize()
                        }
                        RoundedRectangle(cornerRadius: style.radius(3), style: .continuous)
                            .fill(style.partColor(pair.element.colorHex, at: pair.offset))
                            .frame(height: max(3, (geo.size.height - (style.options.chartValues ? 14 : 0) - (showsNames ? 14 : 0)) * CGFloat(max(0, pair.element.value) / top)))
                        if showsNames {
                            Text(pair.element.label)
                                .font(style.text(9))
                                .foregroundStyle(style.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
    }
}

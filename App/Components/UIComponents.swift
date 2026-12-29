import SwiftUI
import WidgetKit

/// Real point sizes of widgets on a 6.1" iPhone, used to draw previews at true proportions.
enum WidgetMetrics {
    static func size(_ family: WidgetFamily) -> CGSize {
        switch family {
        case .systemSmall: CGSize(width: 170, height: 170)
        case .systemMedium: CGSize(width: 364, height: 170)
        case .systemLarge, .systemExtraLarge: CGSize(width: 364, height: 382)
        case .accessoryCircular: CGSize(width: 72, height: 72)
        case .accessoryRectangular: CGSize(width: 172, height: 76)
        case .accessoryInline: CGSize(width: 250, height: 24)
        @unknown default: CGSize(width: 170, height: 170)
        }
    }

    static let cornerRadius: CGFloat = 22
}

/// Draws a design exactly as WidgetKit would, scaled to the width available.
struct WidgetPreview: View {
    let design: WidgetDesign
    let family: WidgetFamily
    let payload: WidgetPayload
    var width: CGFloat?
    var date = Date()
    /// Lock Screen widgets take the color of the clock: white, or dark on a light wallpaper.
    var lockInk: Color = .white
    var lockInkIsDark = false

    var body: some View {
        let size = WidgetMetrics.size(family)
        Group {
            if let width {
                scaled(size: size, scale: width / size.width)
            } else {
                // Fills the width offered by the parent while keeping the widget's proportions.
                Color.clear
                    .aspectRatio(size.width / size.height, contentMode: .fit)
                    .overlay(alignment: .topLeading) {
                        GeometryReader { geo in
                            scaled(size: size, scale: geo.size.width / size.width)
                        }
                    }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(tr("Aperçu du widget \(design.name)")))
    }

    private func scaled(size: CGSize, scale: CGFloat) -> some View {
        canvas
            .frame(width: size.width, height: size.height)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: size.width * scale, height: size.height * scale, alignment: .topLeading)
    }

    @ViewBuilder private var canvas: some View {
        let size = WidgetMetrics.size(family)
        // Lock Screen previews get an inner margin that stays inside the widget's own size.
        let inset: CGFloat = family.isAccessory && family != .accessoryInline ? 6 : 0
        let widget = WidgetCanvas(design: design, family: family, date: date, payload: payload, isPremium: true, isInteractive: false)
            .frame(width: size.width - inset * 2, height: size.height - inset * 2)
        if family.isAccessory {
            widget
                .foregroundStyle(lockInk)
                .tint(lockInk)
                .environment(\.colorScheme, lockInkIsDark ? .light : .dark)
                .padding(inset)
                .background {
                    if family == .accessoryCircular {
                        Circle().fill(lockInk.opacity(lockInkIsDark ? 0.1 : 0.16))
                    } else if family == .accessoryRectangular {
                        RoundedRectangle(cornerRadius: 14, style: .continuous).fill(lockInk.opacity(lockInkIsDark ? 0.1 : 0.16))
                    }
                }
                .fontDesign(nil)
        } else {
            widget
                // Borders and inner cards follow the widget's outline, as on the Home Screen.
                .containerShape(RoundedRectangle(cornerRadius: WidgetMetrics.cornerRadius, style: .continuous))
                .background(DesignBackground(design: design))
                .clipShape(RoundedRectangle(cornerRadius: WidgetMetrics.cornerRadius, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: WidgetMetrics.cornerRadius, style: .continuous)
                        .strokeBorder(Color.primary.opacity(0.06), lineWidth: 1)
                }
                // Widgets use the system font unless their own style says otherwise, whatever the app style.
                .fontDesign(nil)
        }
    }
}

/// The sign of Premium: the Ardane A, dark brown on gold (CEO, 2026-11-24: the logo in place of the stars, in the
/// style of the gold « Premium » of Home).
struct PremiumBadge: View {
    var compact = false
    @Environment(\.showsPremiumSigns) private var isShown

    var body: some View {
        if isShown {
            badge
        } else {
            // Not there at all until the first tour ends, even for VoiceOver; its room is kept: nothing moves after.
            Color.clear.frame(width: compact ? 21 : 70, height: 19).accessibilityHidden(true)
        }
    }

    private var badge: some View {
        HStack(spacing: 3) {
            ArdaneGlyph(size: 11)
            if !compact { Text(tr("Premium")) }
        }
        .font(.caption2.weight(.bold))
        .foregroundStyle(Color.premiumGoldInk)
        .padding(.horizontal, compact ? 5 : 7)
        .padding(.vertical, 3)
        .background(Color.premiumGold, in: Capsule())
        .accessibilityLabel(Text(tr("Premium")))
    }
}

private struct ShowsPremiumSignsKey: EnvironmentKey {
    static let defaultValue = true
}

extension EnvironmentValues {
    /// False during the first tour of the app: Premium is only presented after it (PDG, 2026-12-29).
    var showsPremiumSigns: Bool {
        get { self[ShowsPremiumSignsKey.self] }
        set { self[ShowsPremiumSignsKey.self] = newValue }
    }
}

/// The Ardane A as a sign in one color, without its ground: the two halves of the logo (`ArdaneHalf`), the right one
/// a little lighter as on the icon. Dark brown by default, the color of Premium's gold signs.
struct ArdaneGlyph: View {
    var size: CGFloat = 14
    var color: Color = .premiumGoldInk

    var body: some View {
        ZStack {
            ArdaneHalf(side: .left).fill(color)
            ArdaneHalf(side: .right).fill(color.opacity(0.72))
        }
        .frame(width: size, height: size)
        // The A takes two thirds of the logo's square: drawn larger, it reads at the size of the text beside it.
        .scaleEffect(1.4)
        .accessibilityHidden(true)
    }
}

/// The Ardane A on a gold disc: Premium's sign inside a button (« Découvrir Premium »).
struct PremiumMark: View {
    var size: CGFloat = 20

    var body: some View {
        ArdaneGlyph(size: size * 0.5)
            .frame(width: size, height: size)
            .background(Color.premiumGold, in: Circle())
    }
}

extension Color {
    static let premiumFill = Color(light: "F6E7B8", dark: "4A3B12")
    static let premiumInk = Color(light: "7A5500", dark: "F2D27A")
    /// The gold of Premium's signs and the dark brown drawn on it, readable in light and dark mode.
    static let premiumGoldInk = Color(hex: "3D2A00")
    static let premiumGold = LinearGradient(colors: [Color(hex: "FCE9A8"), Color(hex: "E8BE55"), Color(hex: "D3A23C")],
                                            startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct CardBackground: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cristalPanel()
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View {
        modifier(CardBackground(padding: padding))
    }
}

struct SectionHeader: View {
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.title3.weight(.semibold))
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.subheadline.weight(.medium))
            }
        }
    }
}

struct EmptyStateView: View {
    let symbol: String
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(.tint)
                .frame(width: 84, height: 84)
                .cristalGlass(in: Circle())
                .padding(.bottom, 6)
            Text(title)
                .font(.title3.weight(.semibold))
            Text(message)
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle).foregroundStyle(.onAccent)
                }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                    .padding(.top, 4)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 40)
        .padding(.horizontal, 24)
    }
}

/// Tappable preview of a catalog template.
struct TemplateCard: View {
    let template: WidgetTemplate
    /// The width of a small widget: a medium one is as tall and about twice as wide.
    var width: CGFloat?
    var isPremiumUser: Bool
    /// Small by default, medium for widgets that have no small size.
    var family: WidgetFamily?
    /// A style of the Studio over the template's own (the Store's « Tout voir », 2026-12-20).
    var look: StyleLook?

    private var resolvedFamily: WidgetFamily {
        family ?? (template.kind.families.contains(.systemSmall) ? .systemSmall : .systemMedium)
    }

    private var cardWidth: CGFloat? {
        width.map { $0 * resolvedFamily.aspectRatio }
    }

    var body: some View {
        let base = template.makeDesign()
        let design = look?.applied(to: base) ?? base
        VStack(alignment: .leading, spacing: 8) {
            WidgetPreview(design: design, family: resolvedFamily, payload: SamplePayload.make(for: design), width: cardWidth)
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(template.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    // The kind is only worth repeating when the template has its own name.
                    Text(template.name == template.kind.title ? template.kind.category.title : template.kind.title)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if template.kind.isInteractive {
                    InteractiveBadge()
                }
                if (template.isPremium || look?.isPremium == true) && !isPremiumUser {
                    PremiumBadge(compact: true)
                }
            }
        }
        .frame(width: cardWidth)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(tr("Ouvre l'éditeur")))
    }
}

/// Card for a saved design in "Mes widgets".
struct DesignCard: View {
    let design: WidgetDesign
    let payload: WidgetPayload
    /// The width of a small widget: a medium or large one is shown at its own size, at the same height.
    var width: CGFloat?
    let isPremiumUser: Bool

    private var family: WidgetFamily { design.displayFormat.family }
    private var cardWidth: CGFloat? { width.map { $0 * family.aspectRatio } }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                WidgetPreview(design: design, family: family, payload: payload, width: cardWidth)
                if design.isFavorite {
                    Image(systemName: "heart.fill")
                        .font(.caption)
                        .foregroundStyle(.white)
                        .padding(6)
                        .background(.black.opacity(0.35), in: Circle())
                        .padding(8)
                }
            }
            HStack(spacing: 6) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(design.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text("\(design.kindTitle) · \(design.displayFormat.title)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if design.usesPremiumFeatures && !isPremiumUser {
                    PremiumBadge(compact: true)
                }
            }
        }
        .frame(width: cardWidth)
        .contentShape(Rectangle())
    }
}

enum Haptics {
    static func tap() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    static func success() {
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }
}

/// Lays out widgets side by side at the same height, filling the width: each child gets a width
/// proportional to its aspect ratio (1 for a small widget, about 2.14 for a medium one).
struct EqualHeightRow: Layout {
    var ratios: [CGFloat]
    var spacing: CGFloat = 10

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 340
        return CGSize(width: width, height: height(for: width, count: subviews.count))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let height = height(for: bounds.width, count: subviews.count)
        var x = bounds.minX
        for (index, subview) in subviews.enumerated() {
            let width = ratio(at: index) * height
            subview.place(at: CGPoint(x: x, y: bounds.minY), anchor: .topLeading, proposal: ProposedViewSize(width: width, height: height))
            x += width + spacing
        }
    }

    private func ratio(at index: Int) -> CGFloat {
        index < ratios.count ? ratios[index] : 1
    }

    private func height(for width: CGFloat, count: Int) -> CGFloat {
        guard count > 0 else { return 0 }
        let total = (0..<count).reduce(CGFloat(0)) { $0 + ratio(at: $1) }
        return max(0, (width - spacing * CGFloat(count - 1)) / max(total, 0.01))
    }
}

extension WidgetFamily {
    /// Width over height of a Home Screen widget of this size.
    var aspectRatio: CGFloat {
        let size = WidgetMetrics.size(self)
        return size.width / size.height
    }
}

/// Marks a widget that can be used without opening the app (a button, a toggle, the scanner).
struct InteractiveBadge: View {
    var showsText = false
    @Environment(\.appStyle) private var style

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "hand.tap.fill")
                .font(.system(size: 9, weight: .bold))
            if showsText {
                Text(tr("Interactif"))
                    .font(.system(size: 10, weight: .bold))
            }
        }
        .foregroundStyle(Color.accentColor)
        .padding(.horizontal, showsText ? 7 : 5)
        .padding(.vertical, 3)
        .background(CristalPalette.of(style.id).tintColor, in: Capsule())
        .accessibilityElement()
        .accessibilityLabel(Text(tr("Interactif")))
    }
}

import SwiftUI
import WidgetKit

/// The two « luxe » looks of the paywall (PDG 2026-12-02): black and gold in dark mode, white and gold in light mode,
/// a thin gold rule inside each widget. Kept here, not in `StyleCatalog`: the catalog is generated from
/// `scripts/styles/library/*.json` (500 styles, 25 per family, counted by the tests), so a hand-made addition would be
/// lost at the next generation.
enum LuxeGoldLooks {
    static let blackAndGold: StyleLook = {
        var o = StyleOptions()
        o.gradient = GradientSpec(startHex: "1C1C1C", endHex: "0B0B0C", direction: .down, intensity: 1.0)
        o.textHex = "F4F4F2"
        o.secondaryHex = "9A9A98"
        o.numberHex = "F4F4F2"
        o.chartHex = "F4F4F2"
        o.border = .inset
        o.borderHex = "C9A45C"
        o.borderWidth = 2
        o.titleCase = .upper
        o.tracking = 1.2
        return StyleLook(id: "luxe-noir-or", name: tr("Noir et or"), summary: tr("Noir graphite, chiffres blancs, filet intérieur doré"),
                         family: "luxe", themeID: .dark, accentHex: "C9A45C", background: .gradient, font: .theme, style: o)
    }()

    static let whiteAndGold: StyleLook = {
        var o = StyleOptions()
        o.textHex = "141414"
        o.secondaryHex = "6B6B69"
        o.numberHex = "141414"
        o.chartHex = "141414"
        o.border = .inset
        o.borderHex = "B8913F"
        o.borderWidth = 2
        o.titleCase = .upper
        o.tracking = 1.2
        return StyleLook(id: "luxe-blanc-or", name: tr("Blanc et or"), summary: tr("Blanc cassé, chiffres noirs, filet intérieur doré"),
                         family: "luxe", themeID: .light, accentHex: "B8913F", background: .color("F5F4F1"), font: .theme, style: o)
    }()
}

/// « Avant / Après » (PDG 2026-12-02): one Home Screen cut in two by a slider. Left, a plain iPhone; right, the same
/// iPhone with real Ardane widgets. Only the top of the screen is shown (75 % on the Premium page), so the screen can be drawn larger; the
/// bottom of the frame fades into the page. The slider glides on its own once when the view appears (never with
/// Reduce Motion), then follows the finger.
struct BeforeAfterShowcase: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var split: CGFloat = 0.85
    @State private var didIntro = false
    @State private var userMoved = false
    @State private var dragStart: CGFloat?

    private let screenWidth: CGFloat
    private let visibleShare: CGFloat
    private let bezel: CGFloat = 6
    /// The small still version of the header card of the offer (PDG 2026-12-12): no label, no slider to move, no intro,
    /// no fade nor shadow; the card cuts the phone off at its bottom.
    private let compact: Bool

    /// `screenWidth`: the width of the miniature's screen, `visibleShare`: the share of its height that is shown. 218 and
    /// 75 % on the Premium page; smaller in the offer of the first launch, which must fit on one screen without a scroll
    /// (PDG 2026-12-09).
    init(screenWidth: CGFloat = 218, visibleShare: CGFloat = 0.75, compact: Bool = false) {
        self.screenWidth = screenWidth
        self.visibleShare = visibleShare
        self.compact = compact
        _split = State(initialValue: compact ? 0.2 : 0.85)
    }
    private static let limits: ClosedRange<CGFloat> = 0.06...0.94

    private var scale: CGFloat { screenWidth / SetupScreen.size.width }
    private var screenHeight: CGFloat { SetupScreen.size.height * scale * visibleShare }
    private var corner: CGFloat { screenWidth * 0.12 }
    private var isDark: Bool { scheme == .dark }
    private var gold: Color { Color(hex: isDark ? "C9A45C" : "A8842F") }

    var body: some View {
        if compact {
            face
        } else {
            VStack(spacing: 12) {
                phone
                labels
            }
            .frame(maxWidth: .infinity)
            .task {
                guard !didIntro else { return }
                didIntro = true
                if reduceMotion {
                    split = 0.45
                    return
                }
                try? await Task.sleep(nanoseconds: 450_000_000)
                guard !userMoved else { return }
                withAnimation(.easeInOut(duration: 1.2)) { split = 0.28 }
            }
        }
    }

    // MARK: Parts

    private var phone: some View {
        face
            .overlay(alignment: .topLeading) { handleStrip }
    }

    /// The cut screen in its black frame, fading out at the bottom.
    private var face: some View {
        let frameShape = UnevenRoundedRectangle(
            topLeadingRadius: corner + bezel, bottomLeadingRadius: 0,
            bottomTrailingRadius: 0, topTrailingRadius: corner + bezel, style: .continuous
        )
        return screen
            .padding(.top, bezel)
            .padding(.horizontal, bezel)
            .background(Color.black, in: frameShape)
            .overlay { frameShape.strokeBorder(Color.white.opacity(0.16), lineWidth: 1) }
            .mask {
                LinearGradient(
                    stops: [.init(color: .black, location: 0), .init(color: .black, location: compact ? 0.999 : 0.74), .init(color: .clear, location: 1)],
                    startPoint: .top, endPoint: .bottom
                )
            }
            .shadow(color: .black.opacity(compact ? 0 : (isDark ? 0.5 : 0.25)), radius: 18, y: 10)
            .accessibilityHidden(true)
    }

    private var screen: some View {
        let screenShape = UnevenRoundedRectangle(
            topLeadingRadius: corner, bottomLeadingRadius: 0,
            bottomTrailingRadius: 0, topTrailingRadius: corner, style: .continuous
        )
        return ZStack(alignment: .topLeading) {
            scaled(AfterScreen(dark: isDark))
            scaled(BeforeScreen())
                .frame(width: screenWidth * split, alignment: .leading)
                .clipped()
            Rectangle()
                .fill(Color.white)
                .frame(width: 2, height: screenHeight)
                .shadow(color: .black.opacity(0.4), radius: 4)
                .offset(x: screenWidth * split - 1)
            Image(systemName: "arrow.left.and.right")
                .font(.system(size: compact ? 7 : 11, weight: .heavy))
                .foregroundStyle(Color.black)
                .frame(width: compact ? 18 : 30, height: compact ? 18 : 30)
                .background(Color.white, in: Circle())
                .shadow(color: .black.opacity(0.35), radius: 5, y: 2)
                .offset(x: screenWidth * split - (compact ? 9 : 15), y: screenHeight / 2 - (compact ? 9 : 15))
        }
        .frame(width: screenWidth, height: screenHeight, alignment: .topLeading)
        .clipShape(screenShape)
    }

    /// A screen drawn at the real iPhone size, then reduced to the width of the miniature.
    private func scaled<Content: View>(_ content: Content) -> some View {
        content
            .frame(width: SetupScreen.size.width, height: SetupScreen.size.height)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: screenWidth, height: SetupScreen.size.height * scale, alignment: .topLeading)
    }

    /// The only part that answers to VoiceOver and to the finger: a strip around the slider line.
    private var handleStrip: some View {
        Color.clear
            .frame(width: 44, height: screenHeight)
            .contentShape(Rectangle())
            .gesture(
                // Starts after 10 pt and only for a sideways move: a vertical swipe on the strip still scrolls the page.
                DragGesture(minimumDistance: 10, coordinateSpace: .global)
                    .onChanged { value in
                        guard dragStart != nil || abs(value.translation.width) > abs(value.translation.height) else { return }
                        let start = dragStart ?? split
                        dragStart = start
                        userMoved = true
                        split = min(max(start + value.translation.width / screenWidth, Self.limits.lowerBound), Self.limits.upperBound)
                    }
                    .onEnded { _ in dragStart = nil }
            )
            .offset(x: bezel + screenWidth * split - 22, y: bezel)
            .accessibilityElement()
            .accessibilityLabel(Text(tr("Comparer avant et après")))
            .accessibilityValue(Text(verbatim: "\(Int((split * 100).rounded())) %"))
            .accessibilityAdjustableAction { direction in
                userMoved = true
                switch direction {
                case .increment: split = min(split + 0.1, Self.limits.upperBound)
                case .decrement: split = max(split - 0.1, Self.limits.lowerBound)
                @unknown default: break
                }
            }
    }

    /// The two chips side by side under the phone, centered: at the phone's width they did not fit under the small
    /// phone of the first launch's offer, and « Avec Ardane ✦ » broke on two lines (run 764, 2026-12-09).
    private var labels: some View {
        HStack(spacing: 8) {
            chip(tr("Avant"), fill: Color.black.opacity(0.5), ink: .white)
            chip(tr("Avec Ardane ✦"), fill: gold, ink: Color(hex: "0A0A0A"))
        }
        .accessibilityHidden(true)
    }

    private func chip(_ text: String, fill: Color, ink: Color) -> some View {
        Text(text)
            .font(.caption.weight(.heavy))
            .lineLimit(1)
            .fixedSize()
            .foregroundStyle(ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(fill, in: Capsule())
    }
}

// MARK: - The two screens (402 × 874 pt, like the setups of the Store)

/// A plain iPhone: blue wallpaper, nothing but app icons (never the Calendar).
private struct BeforeScreen: View {
    private static let apps: [(app: SetupApp, color: String)] = [
        (.photos, "F2A33A"), (.camera, "6B7280"), (.maps, "34C759"), (.weather, "3B82F6"),
        (.clock, "1C1C1E"), (.notes, "F5C84C"), (.reminders, "FF5A4F"), (.health, "FF4D6D"),
        (.fitness, "1C1C1E"), (.wallet, "2B2B30"), (.books, "FF9F2E"), (.podcasts, "A855F7"),
        (.files, "3B82F6"), (.music, "FF3B5C"), (.settings, "8E8E93"), (.mail, "3B82F6"),
    ]

    var body: some View {
        ZStack(alignment: .top) {
            LinearGradient(colors: [Color(hex: "8FC6FF"), Color(hex: "3D7BFF"), Color(hex: "1B3FAE")],
                           startPoint: .topLeading, endPoint: .bottomTrailing)
            VStack(spacing: 16) {
                ForEach(0..<4, id: \.self) { rowIndex in
                    HStack(spacing: 0) {
                        ForEach(0..<4, id: \.self) { column in
                            let entry = Self.apps[rowIndex * 4 + column]
                            AppCell(app: entry.app, style: .solid(background: entry.color, symbol: "FFFFFF"))
                                .frame(width: 91)
                        }
                    }
                }
            }
            .padding(.top, 74)
            SetupStatusBar(ink: .white)
        }
        .frame(width: SetupScreen.size.width, height: SetupScreen.size.height, alignment: .top)
        .clipped()
    }
}

/// The same iPhone with Ardane: the cloud photo of the app (« Noir et blanc 3 »), and real widgets in the « luxe » look.
private struct AfterScreen: View {
    let dark: Bool

    private var look: StyleLook { dark ? LuxeGoldLooks.blackAndGold : LuxeGoldLooks.whiteAndGold }

    var body: some View {
        ZStack(alignment: .top) {
            Image("wp-photo-nuages-nb-1")
                .resizable()
                .interpolation(.high)
                .scaledToFill()
                .frame(width: SetupScreen.size.width, height: SetupScreen.size.height)
                .clipped()
            VStack(spacing: 14) {
                HStack(alignment: .top, spacing: 12) {
                    widget(.caloriesLeft, .systemSmall)
                    VStack(spacing: 16) {
                        HStack(spacing: 0) {
                            icon(.photos).frame(width: 91)
                            icon(.maps).frame(width: 91)
                        }
                        HStack(spacing: 0) {
                            icon(.health).frame(width: 91)
                            icon(.wallet).frame(width: 91)
                        }
                    }
                    .frame(width: 182)
                }
                .frame(width: 364)
                widget(.habits, .systemMedium)
                HStack(alignment: .top, spacing: 24) {
                    widget(.budgetLeft, .systemSmall)
                    widget(.upNext, .systemSmall)
                }
                .frame(width: 364)
                HStack(spacing: 0) {
                    icon(.fitness).frame(width: 91)
                    icon(.reminders).frame(width: 91)
                    icon(.notes).frame(width: 91)
                    icon(.files).frame(width: 91)
                }
            }
            .padding(.top, 68)
            SetupStatusBar(ink: .white)
        }
        .frame(width: SetupScreen.size.width, height: SetupScreen.size.height, alignment: .top)
        .clipped()
    }

    private func icon(_ app: SetupApp) -> some View {
        AppCell(app: app, style: .glass)
    }

    private func widget(_ kind: WidgetKind, _ family: WidgetFamily) -> some View {
        let base = SetupWidget(kind: kind, family: family, theme: look.themeID, accent: look.accentHex ?? Palette.defaultAccent).makeDesign()
        let design = look.applied(to: base)
        return WidgetPreview(design: design, family: family, payload: SamplePayload.make(for: design),
                             width: WidgetMetrics.size(family).width)
            .shadow(color: .black.opacity(0.3), radius: 8, y: 4)
    }
}

/// An app icon with its name under it, white on the wallpaper.
private struct AppCell: View {
    let app: SetupApp
    let style: SetupIconStyle

    var body: some View {
        VStack(spacing: 5) {
            SetupAppIcon(app: app, style: style)
            Text(app.name)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.white.opacity(0.95))
                .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                .lineLimit(1)
        }
    }
}

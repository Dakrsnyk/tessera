import StoreKit
import SwiftUI
import WidgetKit

/// The offer after the first tour of the app, finished or skipped (PDG, 2026-12-29; before, at the end of the questions), in the « modèle A » look chosen by the PDG on 2026-12-12 (mockup in
/// docs/design/2026-12-12-paywall-essai/; before, the « Avant / Après » of 2026-12-02 laid out again on 2026-12-09): a gold
/// header card (« Premium », the promise, a small still Avant / Après iPhone), the yearly and the monthly plan side by
/// side with their amount billed as the biggest price, « Premium t'aide à : » and three advantages, then a bar fixed at the
/// bottom: a capsule button (« Commencer l'essai gratuit de 7 jours » when the trial is available, « Continuer » if not),
/// the short terms, and Restaurer · Code promo · Conditions · Confidentialité (App Review 3.1.2(c), refusal of 2026-12-08).
/// The pieces under the header (`OfferPalette`, `OfferHeaderCard`, `OfferPlanCards`, `OfferBenefits`, `OfferPurchaseBar`) are
/// shared with the Premium page (`PaywallView`). Black and gold (dark mode) or white and gold (light mode). Shown after the
/// tour, never blocking: « Plus tard » enters the app. It comes back once, three days later, for someone still
/// without Premium (`WelcomeOfferReturn`, PDG 2026-11-27).
struct OnboardingOffer: View {
    /// Called once: « Plus tard », a purchase, or Premium found by « Restaurer ».
    let onDone: () -> Void
    @Environment(PremiumStore.self) private var store
    @Environment(\.colorScheme) private var scheme
    @State private var selectedID = Self.initialPlan
    @State private var message: String?
    @State private var finishesAfterMessage = false
    /// Apple's sheet to type an offer code (« Code promo », PDG 2026-12-10).
    @State private var showsOfferCode = false

    /// The yearly plan; in Debug, the plan of `screenshotPlan` (« monthly »), for the review screenshot of each
    /// subscription in App Store Connect (2026-12-08).
    private static var initialPlan: String {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "screenshotPlan") == "monthly" { return PremiumConfiguration.monthlyID }
        #endif
        return PremiumConfiguration.yearlyID
    }

    private var plans: [Product] { [store.yearly, store.monthly].compactMap { $0 } }
    private var selected: Product? { plans.first { $0.id == selectedID } }
    private var palette: OfferPalette { OfferPalette(scheme: scheme) }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack {
                    Spacer(minLength: 0)
                    laterButton
                }
                .frame(minHeight: 40)
                OfferHeaderCard(palette: palette)
                planRows
                    .padding(.top, 16)
                OfferBenefits(palette: palette)
                    .padding(.top, 22)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .screenshotScroll()
        .safeAreaInset(edge: .bottom, spacing: 0) { purchaseBar }
        .foregroundStyle(palette.ink)
        .background { palette.pageBackground }
        // `.contain` first: an identifier set on the whole screen would replace the buttons' own ones.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding-offer")
        .offerCodeRedemption(isPresented: $showsOfferCode) { result in
            Task { await offerCodeClosed(result) }
        }
        .alert(tr("Achat"), isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
            Button(tr("OK"), role: .cancel) {
                if finishesAfterMessage { onDone() }
            }
        } message: {
            Text(message ?? "")
        }
        .task {
            if store.products.isEmpty {
                await store.loadProducts()
            } else {
                await store.refreshIntroEligibility()
            }
        }
        // The yearly plan first; the monthly one when the App Store does not give the yearly (yet).
        .onChange(of: plans.map(\.id), initial: true) { _, ids in
            if !ids.contains(selectedID), let first = ids.first { selectedID = first }
        }
    }

    // MARK: Parts

    private var laterButton: some View {
        Button {
            Haptics.tap()
            onDone()
        } label: {
            Text(tr("Plus tard"))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(palette.ink2)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        // Past this size it would take the width of the row for itself.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityIdentifier("onboarding-offer-later")
    }

    @ViewBuilder private var planRows: some View {
        switch store.loadState {
        case .idle, .loading:
            ProgressView(tr("Chargement des offres…"))
                .tint(palette.ink2)
                .frame(maxWidth: .infinity, minHeight: 116)
        case let .failed(reason):
            VStack(spacing: 10) {
                Text(reason)
                    .font(.subheadline)
                    .foregroundStyle(palette.ink2)
                    .multilineTextAlignment(.center)
                Button(tr("Réessayer")) { Task { await store.loadProducts() } }
                    .buttonStyle(.bordered)
                    .tint(palette.gold)
            }
            .frame(maxWidth: .infinity, minHeight: 116)
        case .loaded:
            OfferPlanCards(products: plans, selectedID: $selectedID, palette: palette, idPrefix: "onboarding-offer")
        }
    }

    private var purchaseBar: some View {
        OfferPurchaseBar(
            product: selected, palette: palette, idPrefix: "onboarding-offer",
            onBuy: {
                guard let selected else { return }
                Task { await buy(selected) }
            },
            onRestore: {
                Task {
                    let outcome = await store.restore()
                    finishesAfterMessage = outcome == .restored
                    message = PremiumStore.message(for: outcome)
                }
            },
            onOfferCode: { showsOfferCode = true }
        )
    }

    /// Apple's sheet closed: a code that gave Premium (a trial or a reduced price) enters the app like a purchase;
    /// nothing is said when no code was used.
    private func offerCodeClosed(_ result: Result<Void, Error>) async {
        if case .failure = result {
            message = tr("L'App Store n'a pas pu être joint. Vérifie ta connexion, puis réessaie.")
            return
        }
        guard await store.premiumAfterOfferCode() else { return }
        Haptics.success()
        finishesAfterMessage = true
        message = tr("Bienvenue dans Ardane Premium !")
    }

    private func buy(_ product: Product) async {
        switch await store.purchase(product) {
        case .success:
            Haptics.success()
            finishesAfterMessage = true
            message = tr("Bienvenue dans Ardane Premium !")
        case .pending:
            finishesAfterMessage = true
            message = tr("Ton achat est en attente d'approbation. Premium s'activera dès qu'il sera validé.")
        case .cancelled:
            break
        case let .failed(reason):
            message = reason
        }
    }
}

// MARK: - Pieces shared with the Premium page

/// The colors of the offer, from the mockup: black and gold in dark mode, white and gold in light mode.
struct OfferPalette {
    let isDark: Bool

    init(scheme: ColorScheme) {
        isDark = scheme == .dark
    }

    var ink: Color { Color(hex: isDark ? "F4F4F2" : "141414") }
    var ink2: Color { Color(hex: isDark ? "9A9A98" : "6B6B69") }
    var gold: Color { Color(hex: isDark ? "C9A45C" : "A8842F") }
    var cardFill: Color { Color(hex: isDark ? "151515" : "FFFFFF") }
    /// The chosen plan: a touch of gold in the fill, under its gold border.
    var selectedFill: Color { Color(hex: isDark ? "17150F" : "FBF7EE") }
    var cardLine: Color { Color(hex: isDark ? "2C2C2C" : "DCDCD8") }
    /// The bottom color of the page background, also behind the purchase bar so that nothing shows through.
    var pageBottom: Color { Color(hex: isDark ? "0A0A0A" : "E7E6E3") }

    var pageBackground: some View {
        RadialGradient(
            colors: isDark ? [Color(hex: "2B2B2B"), Color(hex: "0A0A0A")] : [Color(hex: "FFFFFF"), Color(hex: "E7E6E3")],
            center: UnitPoint(x: 0.5, y: 0.25), startRadius: 0, endRadius: 620
        )
        .background(pageBottom)
        .ignoresSafeArea()
    }

    /// The gold of the header card (same in both modes).
    var headerFill: LinearGradient {
        LinearGradient(colors: [Color(hex: "E8CB86"), Color(hex: "C9A45C"), Color(hex: "B08A3C")],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Dark mode: a gold gradient with black letters; light mode: black with light letters.
    var buyFill: AnyShapeStyle {
        isDark
            ? AnyShapeStyle(LinearGradient(colors: [Color(hex: "B8913F"), Color(hex: "E3C47E")], startPoint: .leading, endPoint: .trailing))
            : AnyShapeStyle(Color(hex: "141414"))
    }

    var buyInk: Color { Color(hex: isDark ? "0A0A0A" : "F4F4F2") }
}

extension View {
    /// A card of the offer: padding, the card fill and its thin line.
    func offerPanel(_ palette: OfferPalette, padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .background(palette.cardFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(palette.cardLine, lineWidth: 1)
            }
    }
}

/// The gold card at the top: « Premium » very big in black, the promise under it, and on the right a small still
/// « Avant / Après » iPhone that the bottom of the card cuts off.
struct OfferHeaderCard: View {
    let palette: OfferPalette

    private static let phoneWidth: CGFloat = 96

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(tr("Premium"))
                .font(.system(size: 34, weight: .heavy))
                .tracking(-0.8)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Text(tr("Ton écran d'accueil, à ton image : widgets illimités, \(StyleCatalog.all.count) styles et fonds d'écran."))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color(hex: "2A2108"))
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(Color(hex: "0A0A0A"))
        // Past this size the card would grow taller than what the plans leave room for.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.leading, 20)
        .padding(.trailing, 14 + Self.phoneWidth + 10)
        .padding(.vertical, 18)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(palette.headerFill)
        // An overlay, so that the phone, taller than the card, does not stretch it; the clip below cuts it off.
        .overlay(alignment: .topTrailing) {
            BeforeAfterShowcase(screenWidth: Self.phoneWidth - 12, visibleShare: 0.8, compact: true)
                .padding(.top, 14)
                .padding(.trailing, 14)
        }
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// The yearly and the monthly plan side by side, two cards of the same width: the name, the amount billed as the biggest
/// price of the screen (App Review 3.1.2(c), refusal of 2026-12-08), its period, then in small the yearly plan's price per
/// month or « sans engagement ». The chosen one has a gold border and a gold tick. A lifetime purchase, if the App Store
/// gives one (none at launch), comes in a row under them. The trial is not in the cards: it is said once, on the button.
struct OfferPlanCards: View {
    let products: [Product]
    @Binding var selectedID: String
    let palette: OfferPalette
    /// Start of the accessibility identifiers: « onboarding-offer » gives « onboarding-offer-yearly ».
    let idPrefix: String
    @Environment(PremiumStore.self) private var store

    private var subscriptions: [Product] {
        [PremiumConfiguration.yearlyID, PremiumConfiguration.monthlyID].compactMap { id in products.first { $0.id == id } }
    }

    private var lifetime: Product? { products.first { $0.id == PremiumConfiguration.lifetimeID } }

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                ForEach(subscriptions, id: \.id) { product in
                    card(product)
                }
            }
            if let lifetime {
                lifetimeRow(lifetime)
            }
        }
        // Past this size the amount billed would be cut, and it must stay the most visible price.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func border(_ isSelected: Bool) -> some View {
        RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(isSelected ? palette.gold : palette.cardLine, lineWidth: isSelected ? 2 : 1)
    }

    private func card(_ product: Product) -> some View {
        let isSelected = product.id == selectedID
        let yearly = product.id == PremiumConfiguration.yearlyID
        let name = yearly ? tr("Annuel") : tr("Mensuel")
        let period = yearly ? tr("par an") : tr("par mois")
        let detail: String? = yearly
            ? store.monthlyEquivalent(of: product).map { tr("soit \($0) par mois") }
            : tr("sans engagement")
        // Read « Annuel, 59,99 $ par an, soit 5,00 $ par mois » by VoiceOver.
        let spoken = ([name, PremiumStore.billedAmount(of: product)] + (detail.map { [$0] } ?? [])).joined(separator: ", ")
        return Button {
            Haptics.tap()
            selectedID = product.id
        } label: {
            VStack(spacing: 2) {
                Text(name)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 22)
                Text(product.displayPrice)
                    .font(.title.weight(.heavy))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text(period)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                if let detail {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(palette.ink2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.top, 2)
                }
            }
            .foregroundStyle(palette.ink)
            .padding(.horizontal, 10)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, minHeight: 116)
            .background(isSelected ? palette.selectedFill : palette.cardFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay { border(isSelected) }
            .overlay(alignment: .topTrailing) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(isSelected ? Color(hex: "0A0A0A") : palette.ink2, isSelected ? palette.gold : palette.ink2)
                    .padding(10)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(spoken))
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("\(idPrefix)-\(yearly ? "yearly" : "monthly")")
    }

    private func lifetimeRow(_ product: Product) -> some View {
        let isSelected = product.id == selectedID
        return Button {
            Haptics.tap()
            selectedID = product.id
        } label: {
            HStack(spacing: 10) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(isSelected ? Color(hex: "0A0A0A") : palette.ink2, isSelected ? palette.gold : palette.ink2)
                Text(tr("Paiement unique"))
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(product.displayPrice)
                    .font(.title3.weight(.heavy))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .foregroundStyle(palette.ink)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(isSelected ? palette.selectedFill : palette.cardFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay { border(isSelected) }
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("\(idPrefix)-lifetime")
    }
}

/// « Premium t'aide à : » and a card of three advantages (icon in gold, title, detail in gray).
struct OfferBenefits: View {
    let palette: OfferPalette

    private var rows: [(symbol: String, title: String, detail: String)] {
        [
            ("square.grid.2x2", tr("Créer sans limite"), tr("Widgets illimités, tous les types de widgets")),
            ("paintpalette", tr("Tout personnaliser"), tr("\(StyleCatalog.all.count) styles, fonds d'écran, polices, couleurs")),
            ("chart.bar.xaxis", tr("Suivre tes progrès"), tr("Statistiques détaillées, analyses de plat illimitées")),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(tr("Premium t'aide à :"))
                .font(.title3.weight(.bold))
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    if index > 0 {
                        Rectangle().fill(palette.cardLine).frame(height: 1)
                    }
                    HStack(spacing: 14) {
                        Image(systemName: row.symbol)
                            .font(.title3)
                            .foregroundStyle(palette.gold)
                            .frame(width: 28)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(row.title)
                                .font(.callout.weight(.semibold))
                                .foregroundStyle(palette.ink)
                            Text(row.detail)
                                .font(.footnote)
                                .foregroundStyle(palette.ink2)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                    .accessibilityElement(children: .combine)
                }
            }
            .background(palette.cardFill, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(palette.cardLine, lineWidth: 1)
            }
        }
        .foregroundStyle(palette.ink)
    }
}

/// The bar fixed at the bottom: the capsule button, the short terms under it, then Restaurer · Code promo · Conditions ·
/// Confidentialité on one line. No amount above the button any more: the amount billed is in the plan cards, as the
/// biggest price, and in the terms.
struct OfferPurchaseBar: View {
    let product: Product?
    let palette: OfferPalette
    /// Start of the accessibility identifiers: « onboarding-offer » gives « onboarding-offer-buy ».
    let idPrefix: String
    let onBuy: () -> Void
    let onRestore: () -> Void
    let onOfferCode: () -> Void
    @Environment(PremiumStore.self) private var store
    @Environment(\.openURL) private var openURL

    private var isBusy: Bool { product == nil || store.purchasingID != nil }

    /// « Commencer l'essai gratuit de 7 jours » when the trial of the chosen plan is available, « Continuer » if not.
    private var buttonTitle: String {
        if let product, let days = store.trialDays(for: product) {
            return tr("Commencer l'essai gratuit de \(days) jours")
        }
        return tr("Continuer")
    }

    var body: some View {
        VStack(spacing: 10) {
            Button(action: onBuy) {
                HStack(spacing: 8) {
                    if store.purchasingID != nil { ProgressView().tint(palette.buyInk) }
                    // On one line: a size smaller rather than cut.
                    Text(buttonTitle)
                        .font(.headline)
                        .foregroundStyle(palette.buyInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .padding(.horizontal, 16)
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(palette.buyFill, in: Capsule())
                .opacity(isBusy ? 0.55 : 1)
                .contentShape(Capsule())
            }
            .buttonStyle(.pressable)
            // The amount billed in the plan cards must stay the biggest price: the button's text stops growing here.
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .disabled(isBusy)
            .accessibilityIdentifier("\(idPrefix)-buy")
            // What is charged and when, right under the button (App Store rule 3.1.2).
            if let product {
                Text(store.purchaseTerms(for: product))
                    .font(.caption)
                    .foregroundStyle(palette.ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("\(idPrefix)-terms")
            }
            links
        }
        // Pinned under the plans: at the biggest text sizes it would leave them no room.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 2)
        .background(palette.pageBottom)
    }

    /// Restaurer · Code promo · Conditions · Confidentialité, on one line under the terms.
    private var links: some View {
        HStack(spacing: 6) {
            Button(action: onRestore) {
                linkLabel(store.isRestoring ? tr("Restauration…") : tr("Restaurer"))
            }
            .disabled(store.isRestoring || store.purchasingID != nil)
            .accessibilityIdentifier("\(idPrefix)-restore")
            dot
            Button(action: onOfferCode) { linkLabel(tr("Code promo")) }
                .disabled(store.isRestoring || store.purchasingID != nil)
                .accessibilityIdentifier("\(idPrefix)-code")
            dot
            Button { openURL(PremiumConfiguration.termsURL) } label: { linkLabel(tr("Conditions")) }
            dot
            Button { openURL(PremiumConfiguration.privacyURL) } label: { linkLabel(tr("Confidentialité")) }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(palette.ink2)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        // Four links on one line: past this size « Confidentialité » would be cut.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func linkLabel(_ text: String) -> some View {
        Text(text).frame(minHeight: 36).contentShape(Rectangle())
    }

    private var dot: some View {
        Text(verbatim: "·").foregroundStyle(palette.ink2.opacity(0.6)).accessibilityHidden(true)
    }
}

/// « Plus tard » is not forever: the welcome offer comes back once, three days after the first setup is done, for a
/// free user (PDG 2026-11-27; before, a Release user who tapped « Plus tard » never saw it again).
enum WelcomeOfferReturn {
    static let delay: TimeInterval = 3 * 86_400
    private static let sinceKey = "tessera.welcomeOffer.since"
    private static let returnedKey = "tessera.welcomeOffer.returned"
    private static let pendingKey = "tessera.welcomeOffer.pending"

    /// The first offer, from the end of the tour until it is answered: the app closed on it shows it again.
    static var isPending: Bool {
        get { UserDefaults.standard.bool(forKey: pendingKey) }
        set { UserDefaults.standard.set(newValue, forKey: pendingKey) }
    }

    /// The rule alone, tested: due once the delay has passed, and only if it has not come back yet.
    static func isDue(since: Date?, returned: Bool, now: Date) -> Bool {
        guard let since, !returned else { return false }
        return now.timeIntervalSince(since) >= delay
    }

    /// At each launch of a free user who has finished the setup. The first call starts the delay (existing installs
    /// included); true once, when the offer comes back.
    static func takeIfDue(defaults: UserDefaults = .standard, now: Date = .now) -> Bool {
        guard let since = defaults.object(forKey: sinceKey) as? Date else {
            defaults.set(now, forKey: sinceKey)
            return false
        }
        guard isDue(since: since, returned: defaults.bool(forKey: returnedKey), now: now) else { return false }
        defaults.set(true, forKey: returnedKey)
        return true
    }
}

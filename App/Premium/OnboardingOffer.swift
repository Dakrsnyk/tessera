import StoreKit
import SwiftUI
import WidgetKit

/// The offer at the end of the first launch, in the « Avant / Après » look chosen by the PDG on 2026-12-02 (before,
/// the « Vitrine » of 2026-11-23): one Home Screen cut in two by a slider (`BeforeAfterShowcase`), the yearly and the
/// monthly plan side by side, their amount billed first (the free week only in the terms, App Review 3.1.2(c), refusal
/// of 2026-12-08), on black and gold (dark mode) or white and gold (light mode). Shown
/// after the notifications page, never blocking: « Plus tard » enters the app. It comes back once, three days later,
/// for someone still without Premium (`WelcomeOfferReturn`, PDG 2026-11-27).
struct OnboardingOffer: View {
    /// Called once: « Plus tard », a purchase, or Premium found by « Restaurer ».
    let onDone: () -> Void
    @Environment(PremiumStore.self) private var store
    @Environment(\.openURL) private var openURL
    @Environment(\.colorScheme) private var scheme
    @State private var selectedID = Self.initialPlan
    @State private var message: String?
    @State private var finishesAfterMessage = false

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

    // MARK: Colors (black and gold / white and gold, from the mockup)

    private var isDark: Bool { scheme == .dark }
    private var ink: Color { Color(hex: isDark ? "F4F4F2" : "141414") }
    private var ink2: Color { Color(hex: isDark ? "9A9A98" : "6B6B69") }
    private var gold: Color { Color(hex: isDark ? "C9A45C" : "A8842F") }
    private var cardFill: Color { Color(hex: isDark ? "151515" : "FFFFFF") }
    private var cardLine: Color { Color(hex: isDark ? "2C2C2C" : "DCDCD8") }
    /// The bottom color of the page background, also behind the purchase bar so that nothing shows through.
    private var pageBottom: Color { Color(hex: isDark ? "0A0A0A" : "E7E6E3") }

    private var pageBackground: some View {
        RadialGradient(
            colors: isDark ? [Color(hex: "2B2B2B"), Color(hex: "0A0A0A")] : [Color(hex: "FFFFFF"), Color(hex: "E7E6E3")],
            center: UnitPoint(x: 0.5, y: 0.25), startRadius: 0, endRadius: 620
        )
        .background(pageBottom)
        .ignoresSafeArea()
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(spacing: 18) {
                    BeforeAfterShowcase()
                    header
                    planCards
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 16)
            }
            .screenshotScroll()
            .safeAreaInset(edge: .bottom, spacing: 0) { purchaseBar }
        }
        .foregroundStyle(ink)
        .background { pageBackground }
        // `.contain` first: an identifier set on the whole screen would replace the buttons' own ones.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("onboarding-offer")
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

    private var header: some View {
        VStack(spacing: 6) {
            Text(tr("Ton écran d'accueil, à ton image"))
                .font(.title.weight(.heavy))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(tr("Widgets illimités · \(StyleCatalog.all.count) styles · fonds d'écran · statistiques"))
                .font(.footnote)
                .foregroundStyle(ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    private var topBar: some View {
        HStack {
            Button {
                Task {
                    let outcome = await store.restore()
                    finishesAfterMessage = outcome == .restored
                    message = PremiumStore.message(for: outcome)
                }
            } label: {
                Text(store.isRestoring ? tr("Restauration…") : tr("Restaurer"))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .disabled(store.isRestoring || store.purchasingID != nil)
            .accessibilityIdentifier("onboarding-offer-restore")
            Spacer()
            Button {
                Haptics.tap()
                onDone()
            } label: {
                Text(tr("Plus tard"))
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
            }
            .accessibilityIdentifier("onboarding-offer-later")
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(ink2)
        .frame(minHeight: 44)
        .padding(.horizontal, 22)
    }

    @ViewBuilder private var planCards: some View {
        switch store.loadState {
        case .idle, .loading:
            ProgressView(tr("Chargement des offres…"))
                .tint(ink2)
                .frame(maxWidth: .infinity, minHeight: 96)
        case let .failed(reason):
            VStack(spacing: 10) {
                Text(reason)
                    .font(.subheadline)
                    .foregroundStyle(ink2)
                    .multilineTextAlignment(.center)
                Button(tr("Réessayer")) { Task { await store.loadProducts() } }
                    .buttonStyle(.bordered)
                    .tint(gold)
            }
            .frame(maxWidth: .infinity)
        case .loaded:
            HStack(spacing: 10) {
                ForEach(plans, id: \.id) { product in
                    planCard(product)
                }
            }
            // Same height for both cards, whatever the length of the line under the amount.
            .fixedSize(horizontal: false, vertical: true)
            // Two cards side by side: past this size the amount billed would be cut (« $44… »), and it must stay the
            // most visible price (App Review 3.1.2(c), refusal of 2026-12-08).
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .padding(.top, 4)
        }
    }

    private func planCard(_ product: Product) -> some View {
        let isSelected = product.id == selectedID
        let yearly = product.id == PremiumConfiguration.yearlyID
        // The amount billed is the biggest price (App Review 3.1.2): the yearly price per month only comes under it.
        let unit = yearly ? tr("/an") : tr("/mois")
        let detail: String? = yearly
            ? store.monthlyEquivalent(of: product).map { tr("soit \($0) par mois") }
            : tr("sans engagement")
        return Button {
            Haptics.tap()
            selectedID = product.id
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .center, spacing: 6) {
                    // All the width left by the check mark, without a Spacer, which would take half of it. No gold
                    // « −28 % » badge any more: a calculated price set off by its color (App Review 3.1.2(c), refusal
                    // of 2026-12-08); the price per month stays in small under the amount billed.
                    Text(yearly ? tr("Annuel") : tr("Mensuel"))
                        .font(.subheadline.weight(.bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelected ? gold : ink2)
                }
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(product.displayPrice)
                        .font(.title2.weight(.heavy))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        // The amount first: when the card is narrow, the period shrinks, never the amount billed.
                        .layoutPriority(1)
                    Text(unit)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(ink2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                // Read « 59,99 $ par an » by VoiceOver, not « slash an ».
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(PremiumStore.billedAmount(of: product)))
                if let detail {
                    // Two lines if needed: « entspricht 5,00 € pro Monat » is wider than a card on a small iPhone.
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(ink2)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .foregroundStyle(ink)
            .padding(14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(cardFill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(isSelected ? gold : cardLine, lineWidth: isSelected ? 1.5 : 1)
            }
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier("onboarding-offer-\(yearly ? "yearly" : "monthly")")
    }

    /// Dark mode: a gold gradient with black letters; light mode: black with light letters.
    private var buyFill: AnyShapeStyle {
        isDark
            ? AnyShapeStyle(LinearGradient(colors: [Color(hex: "B8913F"), Color(hex: "E3C47E")], startPoint: .leading, endPoint: .trailing))
            : AnyShapeStyle(Color(hex: "141414"))
    }

    private var buyInk: Color { Color(hex: isDark ? "0A0A0A" : "F4F4F2") }

    private var purchaseBar: some View {
        VStack(spacing: 8) {
            // The amount billed of the chosen plan, the biggest price by the button, always on screen (App Review 3.1.2(c),
            // refusal of 2026-12-08): the cards can be under the bar on a small iPhone.
            if let selected {
                Text(PremiumStore.billedAmount(of: selected))
                    .font(.title3.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(ink)
                    .multilineTextAlignment(.center)
                    .accessibilityIdentifier("onboarding-offer-billed")
            }
            Button {
                guard let selected else { return }
                Task { await buy(selected) }
            } label: {
                HStack {
                    if store.purchasingID != nil { ProgressView().tint(buyInk) }
                    // « Continuer », never « Essayer 7 jours gratuits »: the trial is not promoted more than the amount
                    // billed (App Review 3.1.2(c), refusal of 2026-12-08).
                    Text(tr("Continuer"))
                        .font(.headline)
                        .foregroundStyle(buyInk)
                }
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(buyFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .opacity(selected == nil || store.purchasingID != nil ? 0.55 : 1)
                .contentShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.pressable)
            .disabled(selected == nil || store.purchasingID != nil)
            .accessibilityIdentifier("onboarding-offer-buy")
            // What is charged and when, right under the button (App Store rule 3.1.2).
            if let selected {
                Text(store.purchaseTerms(for: selected))
                    .font(.footnote)
                    .foregroundStyle(ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 16) {
                Button { openURL(PremiumConfiguration.termsURL) } label: {
                    Text(tr("Conditions")).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
                Button { openURL(PremiumConfiguration.privacyURL) } label: {
                    Text(tr("Confidentialité")).frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                }
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(ink2)
        }
        // Pinned under the plans: at the biggest text sizes it would leave them no room, nor show the amount billed.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, 22)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(pageBottom)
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

/// « Plus tard » is not forever: the welcome offer comes back once, three days after the first setup is done, for a
/// free user (PDG 2026-11-27; before, a Release user who tapped « Plus tard » never saw it again).
enum WelcomeOfferReturn {
    static let delay: TimeInterval = 3 * 86_400
    private static let sinceKey = "tessera.welcomeOffer.since"
    private static let returnedKey = "tessera.welcomeOffer.returned"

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

import StoreKit
import SwiftUI
import WidgetKit

/// The offer at the end of the first launch, in the « Avant / Après » look chosen by the PDG on 2026-12-02 (before,
/// the « Vitrine » of 2026-11-23), laid out again on 2026-12-09 (« plus propre », the 7-day trial shown, on one screen of an
/// iPhone 11 Pro without a scroll; mockup in docs/design/2026-12-09-paywall-epure/): a smaller Home Screen cut in two by a
/// slider (`BeforeAfterShowcase`), the title, the yearly and the monthly plan as two full-width rows with their amount
/// billed as the biggest price, then a light bar: the amount billed of the chosen plan followed, in small, by the trial
/// (`BilledLine`), « Continuer », the terms, and Restaurer · Conditions · Confidentialité (App Review 3.1.2(c), refusal of
/// 2026-12-08). Black and gold (dark mode) or white and gold (light mode). Shown after the notifications page, never
/// blocking: « Plus tard » enters the app. It comes back once, three days later, for someone still without Premium
/// (`WelcomeOfferReturn`, PDG 2026-11-27).
struct OnboardingOffer: View {
    /// Called once: « Plus tard », a purchase, or Premium found by « Restaurer ».
    let onDone: () -> Void
    @Environment(PremiumStore.self) private var store
    @Environment(\.openURL) private var openURL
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

    // MARK: Colors (black and gold / white and gold, from the mockup)

    private var isDark: Bool { scheme == .dark }
    private var ink: Color { Color(hex: isDark ? "F4F4F2" : "141414") }
    private var ink2: Color { Color(hex: isDark ? "9A9A98" : "6B6B69") }
    private var gold: Color { Color(hex: isDark ? "C9A45C" : "A8842F") }
    private var cardFill: Color { Color(hex: isDark ? "151515" : "FFFFFF") }
    /// The chosen plan's row: a touch of gold in the fill, under its gold border.
    private var selectedFill: Color { Color(hex: isDark ? "17150F" : "FBF7EE") }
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
        ScrollView {
            VStack(spacing: 0) {
                // Smaller than on the Premium page, and only the top half of its screen: with the plans and the bar, the
                // whole offer fits on an iPhone 11 Pro (PDG 2026-12-09).
                BeforeAfterShowcase(screenWidth: 160, visibleShare: 0.42)
                    .padding(.top, 6)
                header
                    .padding(.top, 14)
                planRows
                    .padding(.top, 20)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .screenshotScroll()
        // On the right of the picture, not in a bar of its own: the 44 points it took are what the plans needed.
        .overlay(alignment: .topTrailing) { laterButton }
        .safeAreaInset(edge: .bottom, spacing: 0) { purchaseBar }
        .foregroundStyle(ink)
        .background { pageBackground }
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

    private var header: some View {
        VStack(spacing: 4) {
            // On one line when it can: a size smaller rather than two lines (in French the title took two lines on an
            // iPhone 11 Pro and pushed the monthly plan under the bar, run 764); two lines only when even that is too wide.
            ViewThatFits(in: .horizontal) {
                title.font(.title2.weight(.heavy)).lineLimit(1)
                title.font(.title3.weight(.heavy)).lineLimit(1)
                title.font(.title2.weight(.heavy)).fixedSize(horizontal: false, vertical: true)
            }
            Text(tr("Widgets illimités · \(StyleCatalog.all.count) styles · fonds d'écran · statistiques"))
                .font(.footnote)
                .foregroundStyle(ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
    }

    private var title: some View {
        Text(tr("Ton écran d'accueil, à ton image"))
            .multilineTextAlignment(.center)
            .accessibilityAddTraits(.isHeader)
    }

    private var laterButton: some View {
        Button {
            Haptics.tap()
            onDone()
        } label: {
            Text(tr("Plus tard"))
                .font(.subheadline.weight(.medium))
                .foregroundStyle(ink2)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .padding(.trailing, 14)
        // Over the picture's side: at the accessibility sizes it would grow over the picture and the title.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityIdentifier("onboarding-offer-later")
    }

    @ViewBuilder private var planRows: some View {
        switch store.loadState {
        case .idle, .loading:
            ProgressView(tr("Chargement des offres…"))
                .tint(ink2)
                .frame(maxWidth: .infinity, minHeight: 154)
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
            .frame(maxWidth: .infinity, minHeight: 154)
        case .loaded:
            VStack(spacing: 10) {
                ForEach(plans, id: \.id) { product in
                    planRow(product)
                }
            }
            // Past this size the amount billed would be cut, and it must stay the most visible price (App Review
            // 3.1.2(c), refusal of 2026-12-08).
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }

    /// One plan on the whole width: the choice and the plan's name on the left; on the right the amount billed, the
    /// biggest price of the screen, and under it, in small, the yearly plan's price per month or « sans engagement ». No
    /// trial in the rows: it is said once, after the amount billed, above the button (App Review 3.1.2(c)).
    private func planRow(_ product: Product) -> some View {
        let isSelected = product.id == selectedID
        let yearly = product.id == PremiumConfiguration.yearlyID
        let unit = yearly ? tr("/an") : tr("/mois")
        let detail: String? = yearly
            ? store.monthlyEquivalent(of: product).map { tr("soit \($0) par mois") }
            : tr("sans engagement")
        return Button {
            Haptics.tap()
            selectedID = product.id
        } label: {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(isSelected ? Color(hex: "0A0A0A") : ink2, isSelected ? gold : ink2)
                // All the width the price leaves, without a Spacer, which would take half of it.
                Text(yearly ? tr("Annuel") : tr("Mensuel"))
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                VStack(alignment: .trailing, spacing: 1) {
                    HStack(alignment: .firstTextBaseline, spacing: 2) {
                        Text(product.displayPrice)
                            .font(.title2.weight(.bold))
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            // The amount first: when the row is narrow, the period shrinks, never the amount billed.
                            .layoutPriority(1)
                        Text(unit)
                            .font(.subheadline.weight(.semibold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                    // Read « 59,99 $ par an » by VoiceOver, not « slash an ».
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(PremiumStore.billedAmount(of: product)))
                    if let detail {
                        Text(detail)
                            .font(.caption)
                            .foregroundStyle(ink2)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                }
                .layoutPriority(1)
            }
            .foregroundStyle(ink)
            .padding(.leading, 15)
            .padding(.trailing, 16)
            .padding(.vertical, 12)
            .frame(maxWidth: .infinity, minHeight: 72)
            .background(isSelected ? selectedFill : cardFill, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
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
        VStack(spacing: 10) {
            // The amount billed of the chosen plan, always on screen by the button (the rows can be under the bar on a
            // small iPhone), then in small the trial it comes after (App Review 3.1.2(c), refusal of 2026-12-08).
            if let selected {
                BilledLine(product: selected, trialDays: store.trialDays(for: selected), ink: ink, secondary: ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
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
                    .font(.caption)
                    .foregroundStyle(ink2)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            links
        }
        // Pinned under the plans: at the biggest text sizes it would leave them no room, nor show the amount billed.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 2)
        .background(pageBottom)
    }

    /// Restaurer · Code promo · Conditions · Confidentialité, on one line under the terms (« Restaurer » was alone at the
    /// top left; « Code promo » added on 2026-12-10, on the same line so that the offer still fits on one screen).
    private var links: some View {
        HStack(spacing: 6) {
            Button {
                Task {
                    let outcome = await store.restore()
                    finishesAfterMessage = outcome == .restored
                    message = PremiumStore.message(for: outcome)
                }
            } label: {
                linkLabel(store.isRestoring ? tr("Restauration…") : tr("Restaurer"))
            }
            .disabled(store.isRestoring || store.purchasingID != nil)
            .accessibilityIdentifier("onboarding-offer-restore")
            dot
            Button { showsOfferCode = true } label: { linkLabel(tr("Code promo")) }
                .disabled(store.isRestoring || store.purchasingID != nil)
                .accessibilityIdentifier("onboarding-offer-code")
            dot
            Button { openURL(PremiumConfiguration.termsURL) } label: { linkLabel(tr("Conditions")) }
            dot
            Button { openURL(PremiumConfiguration.privacyURL) } label: { linkLabel(tr("Confidentialité")) }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(ink2)
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        // Four links on one line: past this size « Confidentialité » would be cut.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
    }

    private func linkLabel(_ text: String) -> some View {
        Text(text).frame(minHeight: 36).contentShape(Rectangle())
    }

    private var dot: some View {
        Text(verbatim: "·").foregroundStyle(ink2.opacity(0.6)).accessibilityHidden(true)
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

/// The amount billed of the chosen plan by the purchase button, the trial after it in small: « 59,99 $ par an, facturés
/// après l'essai gratuit de 7 jours » (PDG 2026-12-09: the trial shown again, App Review 3.1.2(c): the amount billed stays
/// bigger and bolder than the trial and than the button's « Continuer », the trial never comes first). « jours » without
/// `Fmt.plural`: the only trial is a week (`PremiumTrialOfferTests`). Without a trial (already used, or the lifetime purchase), the
/// amount alone. Shared by the offer of the first launch and the Premium page.
struct BilledLine: View {
    let product: Product
    /// Days of the trial the person can still claim (`PremiumStore.trialDays(for:)`), nil without one.
    let trialDays: Int?
    var ink: Color = .primary
    var secondary: Color = .secondary

    var body: some View {
        Text(text)
    }

    private var text: AttributedString {
        let billed = PremiumStore.billedAmount(of: product)
        guard let trialDays, product.subscription != nil else {
            var alone = AttributedString(billed)
            alone.font = Font.title3.weight(.bold).monospacedDigit()
            alone.foregroundColor = ink
            return alone
        }
        var line = AttributedString(tr("\(billed), facturés après l'essai gratuit de \(trialDays) jours"))
        line.font = Font.footnote
        line.foregroundColor = secondary
        if let range = line.range(of: billed) {
            line[range].font = Font.title3.weight(.bold).monospacedDigit()
            line[range].foregroundColor = ink
        }
        return line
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

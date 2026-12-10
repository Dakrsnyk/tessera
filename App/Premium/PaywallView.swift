import StoreKit
import SwiftUI
import WidgetKit

struct PaywallView: View {
    /// What the paywall opens for: shown first, before everything Premium adds (nil: the general one).
    var context: PaywallContext? = nil
    @Environment(AppModel.self) private var model
    @Environment(PremiumStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var selectedID = PremiumConfiguration.yearlyID
    @State private var message: String?
    @State private var didPurchase = false
    /// Apple's sheet to type an offer code (« Code promo », PDG 2026-12-10).
    @State private var showsOfferCode = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 28) {
                    if let context {
                        contextHeader(context)
                    } else {
                        BeforeAfterShowcase()
                        header
                    }
                    // The plans right under the title, before the advantages: their amount billed is seen without a long
                    // scroll (App Review 3.1.2(c), refusal of 2026-12-08).
                    if model.isPremium {
                        activeState
                    } else {
                        plans
                    }
                    VStack(spacing: 12) {
                        if context != nil {
                            Text(tr("Et avec Premium, tout le reste :"))
                                .font(.subheadline.weight(.semibold))
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        perks
                    }
                    comparison
                    legal
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .cristalScreen()
            .screenshotScroll()
            .safeAreaInset(edge: .bottom) {
                if !model.isPremium { purchaseBar }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.subheadline.weight(.semibold))
                    }
                    .accessibilityLabel(Text(tr("Fermer")))
                }
            }
            .offerCodeRedemption(isPresented: $showsOfferCode) { result in
                Task { await offerCodeClosed(result) }
            }
            .alert(tr("Achat"), isPresented: Binding(get: { message != nil }, set: { if !$0 { message = nil } })) {
                Button(tr("OK"), role: .cancel) {
                    if didPurchase { dismiss() }
                }
            } message: {
                Text(message ?? "")
            }
            .task {
                if store.products.isEmpty {
                    await store.loadProducts()
                } else {
                    // Each opening: the trial may have been claimed since (another device, a purchase).
                    await store.refreshIntroEligibility()
                }
            }
            // The yearly offer is chosen first; when the App Store does not give it (yet), the first offer it gives,
            // so the button is never left off without a word.
            .onChange(of: store.products.map(\.id), initial: true) { _, ids in
                if !ids.contains(selectedID), let first = ids.first { selectedID = first }
            }
        }
    }

    // MARK: Sections

    /// The general paywall's title under the « Avant / Après » picture (PDG 2026-12-02).
    private var header: some View {
        VStack(spacing: 6) {
            Text(tr("Ton écran d'accueil, à ton image"))
                .font(.title.weight(.heavy))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text(tr("Widgets illimités · \(StyleCatalog.all.count) styles · fonds d'écran · statistiques"))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    /// What was touched: its picture (the widgets as they will look), what it needs, then the rest.
    private func contextHeader(_ context: PaywallContext) -> some View {
        VStack(spacing: 14) {
            HStack(spacing: 8) {
                ArdaneMark(size: 26)
                Text(tr("Ardane Premium"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            Image(systemName: context.symbol)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Color.premiumInk)
                .frame(width: 56, height: 56)
                .background(Color.premiumFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(context.title)
                .font(.title.weight(.bold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text(context.detail)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if context.designs.count == 1, let design = context.designs.first {
                let family = design.displayFormat.family
                WidgetPreview(design: design, family: family, payload: model.previewPayload(for: design),
                              width: family == .systemSmall ? 160 : 320)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
            } else if !context.designs.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 12) {
                        ForEach(context.designs.prefix(6)) { design in
                            let family = design.displayFormat.family
                            WidgetPreview(design: design, family: family, payload: model.previewPayload(for: design),
                                          width: family == .systemSmall ? 140 : 300)
                        }
                    }
                    .padding(.horizontal, 20)
                }
                .padding(.horizontal, -20)
                .accessibilityHidden(true)
            }
        }
        .padding(.top, 4)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("paywall-context")
    }

    private var perkRows: [(perk: PaywallPerk, symbol: String, title: String, detail: String)] {
        [
            (.widgets, "square.stack.3d.up.fill", tr("Tous les widgets des espaces"), tr("Records, volume, bénéfice, MRR, devoirs, vol, carburant…")),
            (.smart, "wand.and.stars", tr("Widgets intelligents"), tr("« Maintenant » change selon le moment, et les analyses résument ta journée")),
            (.packs, "bag.fill", tr("Tous les packs"), tr("Packs thématiques, collections Halloween et Noël, Étudiant, Sportif, Voyageur…")),
            (.styles, "paintpalette", tr("\(StyleCatalog.premiumCount) styles en plus"), tr("Les \(AppStyleID.allCases.count - 1) autres couleurs de l'app, Espace, Mars, Océan, Aurore, Élégant, Synthwave…")),
            (.history, "chart.bar.xaxis", tr("Statistiques détaillées"), tr("Historique et tendances de tes repas, progression de tes charges, évolution de tes finances et de ton entreprise, régularité de tes habitudes")),
            (.exercises, "books.vertical.fill", tr("Toute la bibliothèque d'exercices"), tr("\(ExerciseLibrary.all.count) exercices avec démonstration, technique et alternatives")),
            (.photo, "photo", tr("Fonds photo, couleurs libres"), tr("Et les polices Serif et Mono")),
        ]
    }

    /// The advantages, the one that goes with what was touched first and set off.
    private var perks: some View {
        let highlighted = context?.perk
        let rows = perkRows.filter { $0.perk == highlighted } + perkRows.filter { $0.perk != highlighted }
        return VStack(alignment: .leading, spacing: 16) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                PerkRow(symbol: row.symbol, title: row.title, detail: row.detail)
                    .padding(row.perk == highlighted ? 10 : 0)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background {
                        if row.perk == highlighted {
                            RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.premiumFill.opacity(0.6))
                        }
                    }
                    .padding(row.perk == highlighted ? -10 : 0)
            }
        }
        .card(padding: 20)
    }

    private var comparison: some View {
        VStack(spacing: 0) {
            HStack {
                Text("")
                Spacer()
                Text(tr("Gratuit")).frame(width: 72)
                Text(tr("Premium")).frame(width: 72).foregroundStyle(Color.premiumInk)
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.bottom, 8)
            comparisonRow(tr("Types de widgets"), free: "\(WidgetKind.freeKinds.count)", premium: "\(WidgetKind.offered.count)")
            comparisonRow(tr("Couleurs de l'app"), free: "1", premium: "\(AppStyleID.allCases.count)")
            comparisonRow(tr("Icônes"), free: "1", premium: "\(AppIconChoice.all.count)")
            comparisonRow(tr("Styles"), free: "\(StyleCatalog.freeIDs.count)", premium: "\(StyleCatalog.all.count)")
            comparisonRow(tr("Widgets enregistrés"), free: "\(AppModel.freeDesignLimit)", premium: "∞")
            comparisonRow(tr("Photos et citations"), free: "∞", premium: "∞")
            comparisonRow(tr("Habitudes"), free: "\(AppModel.freeHabitLimit)", premium: "∞")
            comparisonRow(tr("Analyses de plat"), free: "\(PhotoScanQuota.freeLimit)", premium: "∞")
            comparisonRow(tr("Nutriments"), free: "\(Nutrient.free.count)", premium: "\(Nutrient.allCases.count)")
            comparisonRow(tr("Exercices"), free: "—", premium: "\(ExerciseLibrary.all.count)")
            comparisonRow(tr("Statistiques détaillées"), free: "—", premium: "✓")
            comparisonRow(tr("Couleurs"), free: "\(Palette.freeAccents.count)", premium: "∞")
            comparisonRow(tr("Fonds et polices"), free: "—", premium: "✓")
            comparisonRow(tr("Fonds d'écran"), free: "\(WallpaperCatalog.all.filter { !$0.isPremium }.count)", premium: "\(WallpaperCatalog.all.count)")
            comparisonRow(tr("Imports (horaire, CSV, Stripe)"), free: "—", premium: "✓")
        }
        .card(padding: 18)
    }

    private func comparisonRow(_ title: String, free: String, premium: String) -> some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text(free).frame(width: 72).foregroundStyle(.secondary)
                Text(premium).frame(width: 72).fontWeight(.semibold)
            }
            .font(.subheadline.monospacedDigit())
            .padding(.vertical, 10)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(tr("\(title) : gratuit \(free), Premium \(premium)")))
    }

    @ViewBuilder private var plans: some View {
        switch store.loadState {
        case .idle, .loading:
            ProgressView(tr("Chargement des offres…"))
                .frame(maxWidth: .infinity, minHeight: 120)
        case let .failed(reason):
            VStack(spacing: 10) {
                Image(systemName: "wifi.exclamationmark")
                    .font(.title2)
                    .foregroundStyle(.secondary)
                Text(reason)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                Button(tr("Réessayer")) { Task { await store.loadProducts() } }
                    .buttonStyle(.bordered)
            }
            .frame(maxWidth: .infinity)
            .card()
        case .loaded:
            VStack(spacing: 10) {
                ForEach(store.products, id: \.id) { product in
                    PlanCard(
                        product: product,
                        isSelected: selectedID == product.id,
                        badge: badge(for: product),
                        unit: unit(for: product),
                        perMonth: perMonth(for: product),
                        subtitle: subtitle(for: product)
                    ) {
                        selectedID = product.id
                    }
                }
            }
        }
    }

    /// No « Essai gratuit » badge nor colored « −28 % » any more: no trial nor calculated price is set off more than the
    /// amount billed (App Review 3.1.2(c), refusal of 2026-12-08). The yearly plan's price per month is under its amount.
    private func badge(for product: Product) -> String? {
        product.id == PremiumConfiguration.lifetimeID ? tr("Paiement unique") : nil
    }

    /// The period after the amount billed (« 59,99 $ /an »); nothing for the lifetime purchase.
    private func unit(for product: Product) -> String? {
        switch product.id {
        case PremiumConfiguration.yearlyID: tr("/an")
        case PremiumConfiguration.monthlyID: tr("/mois")
        default: nil
        }
    }

    /// The yearly plan's price per month, « soit 5,00 $ par mois »: a calculated price, so in small UNDER the amount billed,
    /// never before it (App Review 3.1.2(c), refusal of 2026-12-08), as in the offer at the end of the first setup.
    private func perMonth(for product: Product) -> String? {
        store.monthlyEquivalent(of: product).map { tr("soit \($0) par mois") }
    }

    /// Under the plan's name, in small: « sans engagement » for the monthly plan, the single payment for the lifetime
    /// one, nothing for the yearly one (its price per month is under its amount). The trial is told only in the terms
    /// under the button (App Review 3.1.2(c), refusal of 2026-12-08).
    private func subtitle(for product: Product) -> String? {
        switch product.id {
        case PremiumConfiguration.yearlyID:
            return nil
        case PremiumConfiguration.monthlyID:
            return tr("sans engagement")
        default:
            return tr("\(product.displayPrice), une seule fois, sans abonnement")
        }
    }

    private var activeState: some View {
        VStack(spacing: 8) {
            Image(systemName: "checkmark.seal.fill")
                .font(.largeTitle)
                .foregroundStyle(Color.accentColor)
            Text(tr("Tu profites de Premium"))
                .font(.headline)
            Text(tr("Merci ! Tous les widgets et tous les styles sont débloqués."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .card(padding: 20)
    }

    private var purchaseBar: some View {
        let product = store.products.first { $0.id == selectedID }
        return VStack(spacing: 8) {
            if store.loadState == .loaded {
                // The amount billed of the chosen plan right above the button and always on screen, followed in small by
                // the trial; then, under the button, when it is charged (App Review 3.1.2(c), refusal of 2026-12-08; same
                // line as the offer at the end of the first setup, PDG 2026-12-09).
                if let product {
                    BilledLine(product: product, trialDays: store.trialDays(for: product))
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("paywall-billed")
                }
                purchaseButton(product: product)
                if let product {
                    Text(store.purchaseTerms(for: product))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("paywall-terms")
                }
            }
            // « Code promo » next to « Restaurer mes achats » (PDG 2026-12-10); under it when both do not fit on one line.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 20) { restoreButton; offerCodeButton }
                VStack(spacing: 0) { restoreButton; offerCodeButton }
            }
        }
        // Pinned under the plans: at the biggest text sizes it would leave them no room, nor show the amount billed.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(.bar)
    }

    private var restoreButton: some View {
        Button {
            Task {
                let outcome = await store.restore()
                didPurchase = outcome == .restored
                message = PremiumStore.message(for: outcome)
            }
        } label: {
            Text(store.isRestoring ? tr("Restauration…") : tr("Restaurer mes achats"))
                .font(.footnote.weight(.medium))
                .lineLimit(1)
                .frame(minHeight: 32)
        }
        .disabled(store.isRestoring)
    }

    /// Opens Apple's sheet to type an offer code.
    private var offerCodeButton: some View {
        Button { showsOfferCode = true } label: {
            Text(tr("Code promo"))
                .font(.footnote.weight(.medium))
                .lineLimit(1)
                .frame(minHeight: 32)
        }
        .disabled(store.isRestoring || store.purchasingID != nil)
        .accessibilityIdentifier("paywall-offer-code")
    }

    /// Apple's sheet closed: a code that gave Premium (a trial or a reduced price) counts as a purchase; nothing is
    /// said when no code was used.
    private func offerCodeClosed(_ result: Result<Void, Error>) async {
        if case .failure = result {
            message = tr("L'App Store n'a pas pu être joint. Vérifie ta connexion, puis réessaie.")
            return
        }
        guard await store.premiumAfterOfferCode() else { return }
        Haptics.success()
        didPurchase = true
        message = tr("Bienvenue dans Ardane Premium !")
    }

    /// « Continuer », never « Essayer 7 jours gratuits »: the trial is not promoted more than the amount billed (App Review
    /// 3.1.2(c), refusal of 2026-12-08).
    private func purchaseButton(product: Product?) -> some View {
        Button {
            guard let product else { return }
            Task { await buy(product) }
        } label: {
            HStack {
                if store.purchasingID != nil { ProgressView().tint(AppFill.onAccent) }
                Text(tr("Continuer"))
                    .font(.headline)
                    .foregroundStyle(.onAccent)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: 16))
        .disabled(product == nil || store.purchasingID != nil)
    }

    private var legal: some View {
        VStack(spacing: 10) {
            // The lifetime purchase is mentioned only when the App Store offers it (none at launch, decision of 2026-11-08):
            // creating it later in App Store Connect shows it here with its sentence, without an update of the app.
            Text(store.lifetime == nil
                 ? tr("Les abonnements se renouvellent automatiquement, sauf annulation au moins 24 h avant la fin de la période en cours. Le paiement est débité sur ton compte Apple. Tu peux gérer ou annuler l'abonnement dans les réglages de ton compte App Store. L'essai gratuit s'applique une seule fois par compte ; s'il n'est pas annulé au moins 24 h avant sa fin, l'abonnement est débité au prix normal.")
                 : tr("Les abonnements se renouvellent automatiquement, sauf annulation au moins 24 h avant la fin de la période en cours. Le paiement est débité sur ton compte Apple. Tu peux gérer ou annuler l'abonnement dans les réglages de ton compte App Store. L'essai gratuit s'applique une seule fois par compte ; s'il n'est pas annulé au moins 24 h avant sa fin, l'abonnement est débité au prix normal. L'achat à vie est un paiement unique, sans renouvellement."))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            HStack(spacing: 16) {
                Button(tr("Conditions")) { openURL(PremiumConfiguration.termsURL) }
                Button(tr("Confidentialité")) { openURL(PremiumConfiguration.privacyURL) }
            }
            .font(.caption.weight(.medium))
        }
    }

    private func buy(_ product: Product) async {
        switch await store.purchase(product) {
        case .success:
            Haptics.success()
            didPurchase = true
            message = tr("Bienvenue dans Ardane Premium !")
        case .pending:
            message = tr("Ton achat est en attente d'approbation. Premium s'activera dès qu'il sera validé.")
        case .cancelled:
            break
        case let .failed(reason):
            message = reason
        }
    }
}

/// A plan's surface: the chosen one on the soft tint of the action color, the others on a Cristal panel.
private struct PlanSurface: ViewModifier {
    let isSelected: Bool
    let tint: Color

    @ViewBuilder func body(content: Content) -> some View {
        if isSelected {
            content.background(tint, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        } else {
            content.cristalPanel(radius: 18)
        }
    }
}

/// A plan: its name and, in small, « sans engagement » or the single payment; on the right, the amount billed, the
/// biggest price of the card, and in small under it the yearly plan's price per month (App Review 3.1.2(c), refusal of
/// 2026-12-08). In the accessibility text sizes the amount goes under the name, so that the name is never squeezed
/// letter by letter.
private struct PlanCard: View {
    let product: Product
    let isSelected: Bool
    let badge: String?
    /// « /an », « /mois » after the amount billed; nil for a single payment.
    let unit: String?
    /// « soit 5,00 $ par mois », under the amount billed; nil but for the yearly plan.
    let perMonth: String?
    let subtitle: String?
    let action: () -> Void
    @Environment(\.appStyle) private var style
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            VStack(alignment: .trailing, spacing: 4) {
                HStack(spacing: 14) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .font(.title3)
                        .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(product.displayName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                        // Under the name, not beside it: with the amount billed on the same line, the name had no room.
                        if let badge {
                            Text(badge)
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(Color.premiumInk)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Color.premiumFill, in: Capsule())
                        }
                        if let subtitle {
                            Text(subtitle)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if typeSize.isAccessibilitySize {
                            price
                            perMonthLine(alignment: .leading)
                        }
                    }
                    // All the width the price leaves, without a Spacer: beside one, the column only gets half of it
                    // and the name breaks in the middle of « Premium » (Pieges-connus, 2026-11-05).
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if !typeSize.isAccessibilitySize {
                        price
                            .layoutPriority(1)
                    }
                }
                // Under the amount billed, on the card's whole width: in the price column, its longer line (« equal to
                // $3.75 per month ») would set the column's width and squeeze the plan's name.
                if !typeSize.isAccessibilitySize {
                    perMonthLine(alignment: .trailing)
                }
            }
            .padding(16)
            .modifier(PlanSurface(isSelected: isSelected, tint: CristalPalette.of(style.id).tintColor))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(isSelected ? Color.accentColor : Color.clear, lineWidth: 1.5)
            }
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        // As the bar under the plans: past this size the price per month could grow bigger than the amount billed,
        // which is cut to one line (App Review 3.1.2(c), refusal of 2026-12-08).
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    /// The amount billed and its period, « 59,99 $ /an », read « 59,99 $ par an » by VoiceOver, not « slash an ».
    private var price: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(product.displayPrice)
                .font(.title2.weight(.heavy))
                .monospacedDigit()
                .foregroundStyle(.primary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                // The amount first: when the line is short, the period shrinks, never the amount billed.
                .layoutPriority(1)
            if let unit {
                Text(unit)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(PremiumStore.billedAmount(of: product)))
    }

    /// The yearly plan's price per month, smaller and under the amount billed.
    @ViewBuilder private func perMonthLine(alignment: HorizontalAlignment) -> some View {
        if let perMonth {
            Text(perMonth)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(alignment == .trailing ? .trailing : .leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: alignment == .trailing ? .trailing : .leading)
        }
    }
}

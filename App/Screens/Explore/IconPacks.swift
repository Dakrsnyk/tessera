import Photos
import SwiftUI

// Provenance : symboles et fonds d'icônes dessinés pour Ardane (`scripts/icon_packs.py export`) : aucun logo de marque,
// aucun SF Symbol. Les textures viennent de nos propres fonds d'écran. Validés par le PDG le 2026-12-20.

// MARK: - Model

/// What an icon stands for, the same 40 in every pack. The raw value ends the picture's name.
enum IconPackSymbol: String, CaseIterable, Identifiable {
    case phone, message, chat, mail, video, people, camera, photos, clapper, play
    case music, headphones, mic, calendar, clock, weather, pin, globe, search, notes
    case tasks, folder, cloud, book, news, bag, card, bank, chart, calculator
    case heart, dumbbell, food, car, plane, home, gear, lock, game, spark
    var id: String { rawValue }

    var title: String {
        switch self {
        case .phone: tr("Téléphone")
        case .message: tr("Messages")
        case .chat: tr("Discussion")
        case .mail: tr("Courriel")
        case .video: tr("Appel vidéo")
        case .people: tr("Amis")
        case .camera: tr("Appareil photo")
        case .photos: tr("Photos")
        case .clapper: tr("Montage", context: "video")
        case .play: tr("Vidéos")
        case .music: tr("Musique")
        case .headphones: tr("Écoute")
        case .mic: tr("Balados")
        case .calendar: tr("Calendrier")
        case .clock: tr("Horloge")
        case .weather: tr("Météo")
        case .pin: tr("Plans")
        case .globe: tr("Navigateur")
        case .search: tr("Recherche")
        case .notes: tr("Notes", context: "app")
        case .tasks: tr("Tâches")
        case .folder: tr("Fichiers")
        case .cloud: tr("Nuage")
        case .book: tr("Livres")
        case .news: tr("Actualités")
        case .bag: tr("Boutique")
        case .card: tr("Paiement")
        case .bank: tr("Banque")
        case .chart: tr("Bourse", context: "app")
        case .calculator: tr("Calculatrice")
        case .heart: tr("Santé")
        case .dumbbell: tr("Sport")
        case .food: tr("Repas")
        case .car: tr("Transport")
        case .plane: tr("Voyage")
        case .home: tr("Maison")
        case .gear: tr("Réglages")
        case .lock: tr("Mots de passe")
        case .game: tr("Jeux")
        case .spark: tr("Assistant")
        }
    }
}

/// The moods of the packs, in the order of the Store.
enum IconPackCategory: String, CaseIterable, Identifiable {
    case light, dark, metal, nature, texture, vivid
    var id: String { rawValue }

    var title: String {
        switch self {
        case .light: tr("Clairs et doux")
        case .dark: tr("Sombres")
        case .metal: tr("Métal et luxe")
        case .nature: tr("Nature")
        case .texture: tr("Matières")
        case .vivid: tr("Couleurs vives")
        }
    }

    var symbol: String {
        switch self {
        case .light: "sun.max.fill"
        case .dark: "moon.fill"
        case .metal: "diamond.fill"
        case .nature: "leaf.fill"
        case .texture: "square.stack.3d.up.fill"
        case .vivid: "paintpalette.fill"
        }
    }

    /// The free packs first.
    var packs: [IconPack] {
        switch self {
        case .light: [.cream, .white, .pinkCloud, .lilac, .pearl, .candy, .frost, .satin]
        case .dark: [.black, .slate, .carbon, .smoked, .midnight, .stars, .storm, .blackSatin]
        case .metal: [.champagne, .chrome, .burgundy, .marble, .blackMarble, .emerald, .roseGold, .holographic, .sequins]
        case .nature: [.matcha, .sage, .ocean, .forest, .terracotta, .sand, .sunset]
        case .texture: [.tweed, .leather, .walnut, .pinkLeopard]
        case .vivid: [.pop, .neonPink, .neonBlue, .cherry]
        }
    }
}

/// A set of icons in one look. The raw value is in the names of its pictures (`Assets.xcassets/IconPacks`).
enum IconPack: String, CaseIterable, Identifiable {
    // Clairs et doux
    case cream = "papier-creme"
    case white = "blanc-pur"
    case pinkCloud = "nuage-rose"
    case lilac = "lilas"
    case pearl = "nacre"
    case candy = "bonbon"
    case frost = "givre"
    case satin = "satin-rose"
    // Sombres
    case black = "noir-pur"
    case slate = "ardoise"
    case carbon = "carbone"
    case smoked = "verre-fume"
    case midnight = "minuit"
    case stars = "etoiles"
    case storm = "orage-violet"
    case blackSatin = "satin-noir"
    // Métal et luxe
    case champagne
    case chrome
    case burgundy = "bordeaux-or"
    case marble = "marbre-or"
    case blackMarble = "marbre-noir"
    case emerald = "emeraude-or"
    case roseGold = "or-rose"
    case holographic = "holographique"
    case sequins = "argent-strass"
    // Nature
    case matcha
    case sage = "sauge"
    case ocean
    case forest = "foret"
    case terracotta = "terre-cuite"
    case sand = "sable-dore"
    case sunset = "coucher-soleil"
    // Matières
    case tweed = "tweed-marine"
    case leather = "cuir-cognac"
    case walnut = "noyer"
    case pinkLeopard = "leopard-rose"
    // Couleurs vives
    case pop
    case neonPink = "neon-rose"
    case neonBlue = "neon-bleu"
    case cherry = "cerise"
    var id: String { rawValue }

    var name: String {
        switch self {
        case .cream: tr("Papier crème")
        case .white: tr("Blanc pur")
        case .pinkCloud: tr("Nuage rose")
        case .lilac: tr("Lilas")
        case .pearl: tr("Nacre")
        case .candy: tr("Bonbon")
        case .frost: tr("Givre")
        case .satin: tr("Satin rose")
        case .black: tr("Noir pur")
        case .slate: tr("Ardoise")
        case .carbon: tr("Carbone")
        case .smoked: tr("Verre fumé")
        case .midnight: tr("Minuit")
        case .stars: tr("Nuit étoilée")
        case .storm: tr("Orage violet")
        case .blackSatin: tr("Satin noir")
        case .champagne: tr("Champagne")
        case .chrome: tr("Chrome liquide")
        case .burgundy: tr("Bordeaux et or")
        case .marble: tr("Marbre et or")
        case .blackMarble: tr("Marbre noir")
        case .emerald: tr("Émeraude et or")
        case .roseGold: tr("Or rose")
        case .holographic: tr("Holographique")
        case .sequins: tr("Strass argent")
        case .matcha: tr("Matcha")
        case .sage: tr("Sauge")
        case .ocean: tr("Océan")
        case .forest: tr("Forêt")
        case .terracotta: tr("Terre cuite")
        case .sand: tr("Sable doré")
        case .sunset: tr("Coucher de soleil")
        case .tweed: tr("Tweed marine")
        case .leather: tr("Cuir cognac")
        case .walnut: tr("Bois de noyer")
        case .pinkLeopard: tr("Léopard rose")
        case .pop: tr("Pop")
        case .neonPink: tr("Néon rose")
        case .neonBlue: tr("Néon bleu")
        case .cherry: tr("Cerise")
        }
    }

    /// Ten whole packs are free, at least one per mood; the others come with Premium.
    static let free: Set<IconPack> = [.cream, .white, .pinkCloud, .black, .slate, .champagne, .matcha, .sage, .tweed, .pop]

    var isPremium: Bool { !Self.free.contains(self) }

    /// The pack on its wallpaper, for the Store.
    var cover: String { "iconpack-\(rawValue)" }

    func picture(_ symbol: IconPackSymbol) -> String { "icon-\(rawValue)-\(symbol.rawValue)" }

    /// The pack that goes with a complete Home Screen, by its wallpaper.
    static func matching(_ wallpaper: SetupWallpaper) -> IconPack {
        switch wallpaper {
        case .cream, .paper: .cream
        case .dunes, .seventies: .terracotta
        case .terrazzo, .bauhaus: .pop
        case .topography: .sage
        case .jade: .matcha
        case .forest: .forest
        case .graphite: .carbon
        case .midnight: .midnight
        case .synthwave: .neonBlue
        case .pastel: .lilac
        case .sunset: .sunset
        case .bureau: .blackMarble
        case .aurora: .smoked
        case .nebula: .stars
        case .ocean: .ocean
        }
    }
}

// MARK: - Store section

/// The « Packs d'icônes » aisle of the Store: moods as chips, a row of packs per mood (or the grid of one), each opens
/// its icons.
struct IconPackStoreSection: View {
    @State private var selection: IconPackCategory?
    @State private var opened: IconPack?

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            chips
            if let selection {
                grid(selection)
            } else {
                LazyVStack(alignment: .leading, spacing: 20) {
                    ForEach(IconPackCategory.allCases) { category in
                        row(category)
                    }
                }
            }
        }
        .sheet(item: $opened) { pack in
            IconPackSheet(pack: pack)
        }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                FilterChip(title: tr("Tous"), isSelected: selection == nil) {
                    withAnimation(.snappy) { selection = nil }
                }
                .accessibilityIdentifier("iconpack-category-all")
                ForEach(IconPackCategory.allCases) { category in
                    FilterChip(title: category.title, symbol: category.symbol, isSelected: selection == category) {
                        withAnimation(.snappy) { selection = category }
                    }
                    .accessibilityIdentifier("iconpack-category-\(category.rawValue)")
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func row(_ category: IconPackCategory) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(category.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                Button {
                    withAnimation(.snappy) { selection = category }
                } label: {
                    HStack(spacing: 3) {
                        Text(tr("Tout voir"))
                        Image(systemName: "chevron.right").font(.caption.weight(.bold))
                    }
                    .font(.subheadline.weight(.semibold))
                    .frame(minHeight: 44)
                }
                .accessibilityLabel(Text("\(tr("Tout voir")) : \(category.title)"))
            }
            .padding(.horizontal, 20)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(alignment: .top, spacing: 14) {
                    ForEach(category.packs) { pack in
                        IconPackCard(pack: pack) { opened = pack }
                            .frame(width: 130)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 2)
            }
        }
    }

    private func grid(_ category: IconPackCategory) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: 2), alignment: .leading, spacing: 20) {
            ForEach(category.packs) { pack in
                IconPackCard(pack: pack) { opened = pack }
            }
        }
        .padding(.horizontal, 20)
    }
}

private struct IconPackCard: View {
    let pack: IconPack
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                Image(pack.cover)
                    .resizable()
                    .aspectRatio(3 / 4, contentMode: .fit)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
                    }
                    .overlay(alignment: .topTrailing) {
                        if pack.isPremium {
                            PremiumBadge(compact: true).padding(8)
                        }
                    }
                VStack(alignment: .leading, spacing: 2) {
                    Text(pack.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(tr("\(IconPackSymbol.allCases.count) icônes"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .buttonStyle(.pressable)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(tr("Pack d'icônes")) \(pack.name)\(pack.isPremium ? tr(", Premium") : "")"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("iconpack-\(pack.rawValue)")
    }
}

// MARK: - A pack

/// The pack as a sheet of its own (from the Store).
struct IconPackSheet: View {
    let pack: IconPack
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            IconPackDetail(pack: pack) { dismiss() }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(tr("Fermer")) { dismiss() }
                    }
                }
        }
    }
}

/// The 40 icons: the person picks the ones they want, saves them to Photos, then follows the guide. iOS doesn't let an
/// app change another app's icon: each icon is put on the Home Screen with Apple's Shortcuts.
struct IconPackDetail: View {
    let pack: IconPack
    /// Closes the sheet it is in, so that the paywall can open.
    let close: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router
    @Environment(\.openURL) private var openURL
    @State private var selection: Set<IconPackSymbol> = []
    @State private var state: SaveState = .idle

    enum SaveState {
        case idle, saving, saved, denied, failed
    }

    private var needsPremium: Bool { pack.isPremium && !model.isPremium }
    private var selectsAll: Bool { selection.count == IconPackSymbol.allCases.count }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(tr("Touche les icônes que tu veux."))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 8)
                        if !needsPremium {
                            Button(selectsAll ? tr("Tout désélectionner") : tr("Tout sélectionner")) {
                                selection = selectsAll ? [] : Set(IconPackSymbol.allCases)
                                state = .idle
                            }
                            .font(.subheadline.weight(.semibold))
                            .frame(minHeight: 44)
                            .disabled(state == .saving)
                            .accessibilityIdentifier("iconpack-select-all")
                        }
                    }
                    icons
                }
                guide
            }
            .padding(20)
        }
        .cristalScreen()
        .safeAreaInset(edge: .bottom) { saveBar }
        .navigationTitle(pack.name)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var icons: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: 4), spacing: 18) {
            ForEach(IconPackSymbol.allCases) { symbol in
                iconCell(symbol)
            }
        }
    }

    private func iconCell(_ symbol: IconPackSymbol) -> some View {
        let isSelected = selection.contains(symbol)
        return Button {
            toggle(symbol)
        } label: {
            VStack(spacing: 6) {
                Image(pack.picture(symbol))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 14.4, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 14.4, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.1), lineWidth: 1)
                    }
                    .overlay {
                        if isSelected {
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(Color.accentColor, lineWidth: 3)
                                .padding(-4)
                        }
                    }
                    .overlay(alignment: .bottomTrailing) {
                        if isSelected {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.system(size: 20))
                                .symbolRenderingMode(.palette)
                                .foregroundStyle(.onAccent, Color.accentColor)
                                .offset(x: 7, y: 7)
                        }
                    }
                Text(symbol.title)
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .disabled(state == .saving)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(symbol.title))
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
        .accessibilityIdentifier("iconpack-icon-\(symbol.rawValue)")
    }

    private var guide: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(tr("Les poser sur ton écran d'accueil"))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 16) {
                AddStepRow(number: 1, symbol: "square.and.arrow.down", text: tr("Enregistre tes icônes dans Photos avec le bouton en bas"))
                AddStepRow(number: 2, symbol: "plus", text: tr("Dans Raccourcis, l'app d'Apple, crée un raccourci avec l'action « Ouvrir l'app » et choisis l'app"))
                AddStepRow(number: 3, symbol: "info.circle", text: tr("Ouvre les détails du raccourci (bouton i), puis ajoute-le à l'écran d'accueil"))
                AddStepRow(number: 4, symbol: "photo", text: tr("Touche l'icône proposée pour la remplacer par la tienne, prise dans Photos, et écris le nom de l'app"))
                AddStepRow(number: 5, symbol: "checkmark", text: tr("Touche Ajouter, puis recommence pour chaque app"))
                Button {
                    if let url = URL(string: "shortcuts://create-shortcut") { openURL(url) }
                } label: {
                    Label(tr("Ouvrir Raccourcis"), systemImage: "arrow.up.forward.app")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier("iconpack-shortcuts")
            }
            .card(padding: 20)
            Text(tr("iOS ne laisse aucune app changer les icônes des autres : c'est la méthode d'Apple, une app à la fois. Tu peux ensuite retirer l'app d'origine de l'écran d'accueil, elle reste dans la bibliothèque d'apps. Les pastilles de notification ne s'affichent pas sur ces icônes."))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var saveBar: some View {
        VStack(spacing: 8) {
            if let message {
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Button(action: primaryAction) {
                HStack(spacing: 8) {
                    if state == .saving { ProgressView().controlSize(.small) }
                    Label(buttonTitle, systemImage: buttonSymbol)
                }
                .font(.headline)
                .foregroundStyle(.onAccent)
                .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.roundedRectangle(radius: 14))
            .disabled(!needsPremium && (selection.isEmpty || state == .saving || state == .saved))
            .accessibilityIdentifier("iconpack-save")
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(AppFill.screenFill.opacity(0.96))
    }

    private var buttonTitle: String {
        if needsPremium { return tr("Débloquer avec Premium") }
        if state == .saved { return tr("Enregistré dans Photos") }
        if selection.isEmpty { return tr("Enregistrer dans Photos") }
        let count = Fmt.plural(selection.count, tr("icône"), tr("icônes"))
        return tr("Enregistrer \(count) dans Photos")
    }

    private var buttonSymbol: String {
        if needsPremium { return "sparkles" }
        return state == .saved ? "checkmark" : "square.and.arrow.down"
    }

    private var message: String? {
        switch state {
        case .denied: tr("Ardane n'a pas accès à Photos. Autorise l'ajout de photos dans Réglages › Ardane › Photos.")
        case .failed: tr("Les icônes n'ont pas pu être enregistrées. Réessaie.")
        case .idle, .saving, .saved: nil
        }
    }

    private func toggle(_ symbol: IconPackSymbol) {
        guard !needsPremium else { return openPaywall() }
        Haptics.tap()
        if selection.contains(symbol) { selection.remove(symbol) } else { selection.insert(symbol) }
        state = .idle
    }

    private func primaryAction() {
        if needsPremium { openPaywall() } else { save() }
    }

    private func openPaywall() {
        close()
        router.showPaywall(PaywallContext(
            symbol: "app.gift.fill",
            title: tr("Les packs d'icônes Premium"),
            detail: tr("Habille tes apps dans le style de ton écran : \(IconPack.allCases.count) packs de \(IconPackSymbol.allCases.count) icônes, à enregistrer dans Photos."),
            perk: .styles
        ))
    }

    /// Adds the chosen icons to Photos, in the order of the pack (add-only access: the library is never read).
    private func save() {
        let names = IconPackSymbol.allCases.filter(selection.contains).map(pack.picture)
        state = .saving
        Task { @MainActor in
            let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
            guard status == .authorized || status == .limited else {
                state = .denied
                return
            }
            let images = names.compactMap { UIImage(named: $0) }
            guard !images.isEmpty, images.count == names.count else {
                state = .failed
                return
            }
            do {
                try await PHPhotoLibrary.shared().performChanges {
                    for image in images {
                        PHAssetChangeRequest.creationRequestForAsset(from: image)
                    }
                }
                state = .saved
                Haptics.success()
            } catch {
                state = .failed
            }
        }
    }
}

import SwiftUI
import WidgetKit

/// Creating widgets from a space, first step: pick a size and one or several of its widgets.
/// Small shows one piece of information; medium shows a widget's medium layout or two widgets side by side;
/// large shows a widget's large layout or up to four widgets, like a dashboard of the space.
/// « Personnaliser » then opens them in the Widget Studio, where they are styled and saved.
/// The space's data stays one tap away.
struct SpaceBuilderView: View {
    let space: Space
    /// « Personnaliser »: hands the widgets to the Créer tab, which opens them in its Studio and closes this sheet.
    let onChoose: ([WidgetDesign]) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @Environment(\.appStyle) private var style

    /// Reunite widgets (the Studio's « Taille »): the size is chosen and several widgets can be picked.
    /// Otherwise (« Changer de widget »): one widget, at the size it has by default.
    let combines: Bool
    @State private var format: WidgetFormat
    /// Selected widgets, in the order they were picked.
    @State private var selection: [WidgetKind]
    /// Test builds: the size or selection asked for by a capture is applied once, not again on coming
    /// back from « Mes données ».
    @State private var appliedCaptureOptions = false
    /// Only the widgets usable without opening the app.
    @State private var onlyInteractive = false
    /// The look every widget of the creation starts with (the space's first widget's), so they match.
    private let themeID: ThemeID
    private let accentHex: String

    init(space: Space, format: WidgetFormat = .small, selection: [WidgetKind]? = nil, combines: Bool = false, onChoose: @escaping ([WidgetDesign]) -> Void) {
        self.space = space
        self.onChoose = onChoose
        self.combines = combines
        let first = selection?.first ?? SpaceCatalog.preset(for: space, format: .small).first ?? .note
        let base = Self.design(for: first)
        _format = State(initialValue: format)
        _selection = State(initialValue: selection.flatMap { $0.isEmpty ? nil : $0 } ?? [first])
        themeID = base.themeID
        accentHex = base.accentHex
    }

    private var kinds: [WidgetKind] { SpaceCatalog.kinds(in: space) }

    private static func design(for kind: WidgetKind) -> WidgetDesign { SpaceCatalog.design(for: kind) }

    /// A widget of this space in the creation's look.
    private func styled(_ kind: WidgetKind) -> WidgetDesign {
        var design = Self.design(for: kind)
        design.themeID = themeID
        design.accentHex = accentHex
        return design
    }

    private var plan: Composer.Plan {
        format == .small ? .invalid("") : Composer.plan(selection, format: format)
    }

    /// The medium or large widget built from the selection, or nil while the selection doesn't fit.
    private var composed: WidgetDesign? {
        switch plan {
        case let .single(kind):
            var design = styled(kind)
            design.format = format
            return design
        case let .combo(slots):
            var options = DesignOptions()
            options.parts = slots.map { slot in
                let part = Self.design(for: slot.kind)
                return ComboPart(kind: slot.kind, options: part.options, name: part.name, size: slot.size)
            }
            return WidgetDesign(
                name: slots.map { Self.design(for: $0.kind).name }.joined(separator: " + "),
                kind: slots[0].kind, themeID: themeID, accentHex: accentHex,
                options: options, format: format
            )
        case .invalid:
            return nil
        }
    }

    /// What the Studio opens with: one small widget per selected kind, or the one medium or large widget.
    private var designs: [WidgetDesign] {
        if format == .small {
            return selection.map { kind in
                var design = styled(kind)
                design.format = .small
                return design
            }
        }
        return composed.map { [$0] } ?? []
    }

    /// Each widget shows the person's data once they gave what it needs, marked example data before.
    private func payload(_ design: WidgetDesign) -> WidgetPayload {
        model.previewPayload(for: design)
    }

    private var showsExample: Bool { designs.contains { !model.hasOwnData(for: $0) } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    formatPicker
                    preview
                    widgetsSection
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .cristalScreen()
            .safeAreaInset(edge: .bottom) { continueBar }
            .navigationTitle(space.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(tr("Annuler")) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    // The data opens on top of the creator: back returns to the widget as it was,
                    // now showing what was just entered.
                    NavigationLink {
                        SpaceView(space: space, isEmbedded: true)
                    } label: {
                        Label(tr("Mes données"), systemImage: "square.and.pencil")
                    }
                    .accessibilityIdentifier("space-data")
                    .accessibilityLabel(Text(tr("Mes données de l'espace \(space.title)")))
                }
            }
            .task(id: selection) {
                for design in designs { await model.prepare(design) }
            }
            #if DEBUG
            .onAppear {
                // Test captures: several widgets selected, or a size chosen, or the Studio already open.
                guard !appliedCaptureOptions else { return }
                appliedCaptureOptions = true
                let defaults = UserDefaults.standard
                if let raw = defaults.string(forKey: "screenshotCreatorFormat"), let size = WidgetFormat(rawValue: raw) {
                    setFormat(size)
                    // A new size keeps the selection: the captures show that size's usual widgets
                    // (two side by side in medium), as a person would pick them.
                    let preset = SpaceCatalog.preset(for: space, format: size)
                    if !preset.isEmpty { selection = preset }
                } else if defaults.bool(forKey: "screenshotCreatorMulti") {
                    selection = Array(kinds.prefix(3))
                }
                // Ads: the widgets chosen by name (-screenshotCreatorKinds timetable), e.g. the week's timetable alone in large.
                if let raw = defaults.string(forKey: "screenshotCreatorKinds") {
                    let chosen = raw.split(separator: ",").compactMap { WidgetKind(rawValue: String($0)) }
                    if !chosen.isEmpty { selection = chosen }
                }
                if defaults.bool(forKey: "screenshotCreatorStudio") {
                    // Once the creator is on screen and its size applied.
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(900))
                        if !designs.isEmpty { onChoose(designs) }
                    }
                }
            }
            #endif
        }
    }

    // MARK: Sections

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: space.symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(CristalPalette.of(style.id).category(space.colorHex))
                .frame(width: 42, height: 42)
                .background(CristalPalette.of(style.id).category(space.colorHex).opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("Crée ton widget"))
                    .font(.title3.weight(.semibold))
                if combines {
                    Text(tr("Choisis une taille et tes widgets, puis personnalise-les dans le Studio."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.top, 8)
    }

    private var formatPicker: some View {
        VStack(alignment: .leading, spacing: 8) {
            if combines {
            Picker(tr("Taille"), selection: Binding(get: { format }, set: { setFormat($0) })) {
                ForEach(WidgetFormat.allCases) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            }
            if combines || format == .small {
            Text(format.hint)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    /// The widget as it will look on the Home Screen, at its real proportions.
    @ViewBuilder private var preview: some View {
        ZStack {
            CristalPalette.of(style.id).well2Color
            previewContent
                .padding(20)
                .padding(.top, showsExample ? 18 : 0)
                .animation(.spring(response: 0.35, dampingFraction: 0.85), value: selection)
                .animation(.spring(response: 0.35, dampingFraction: 0.85), value: format)
        }
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: CristalPalette.of(style.id).radius, style: .continuous))
        .overlay(alignment: .topLeading) {
            if showsExample { ExampleBadge().padding(12) }
        }
        .padding(.top, 4)
    }

    @ViewBuilder private var previewContent: some View {
        if format == .small {
            if selection.count == 1, let design = designs.first {
                WidgetPreview(design: design, family: .systemSmall, payload: payload(design), width: 170)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 12) {
                        ForEach(selection) { kind in
                            let design = styled(kind)
                            WidgetPreview(design: design, family: .systemSmall, payload: payload(design), width: 128)
                                .transition(.scale(scale: 0.8).combined(with: .opacity))
                        }
                    }
                }
            }
        } else if let design = composed {
            VStack(spacing: 10) {
                WidgetPreview(design: design, family: format.family, payload: payload(design))
                    .frame(maxWidth: 364)
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
                if design.isCombo {
                    Text(tr("Réunit : \(design.options.parts.map(\.name).joined(separator: " · "))"))
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
        } else {
            // Empty frame at the real size, with what to pick.
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(Color.secondary.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [6, 5]))
                .aspectRatio(format.family.aspectRatio, contentMode: .fit)
                .frame(maxWidth: 364)
                .overlay {
                    if case let .invalid(message) = plan {
                        Text(message)
                            .font(.footnote.weight(.medium))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(18)
                    }
                }
        }
    }

    private var widgetsSection: some View {
        EditorSection(title: tr("Widgets"), detail: widgetsDetail) {
            if separates {
                Label(tr("Ils seront séparés. Pour les réunir en un seul widget, touche « + » sur le widget dans le Studio."), systemImage: "info.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("builder-separate-note")
            }
            if kinds.contains(where: \.isInteractive) {
                Toggle(isOn: $onlyInteractive.animation(.snappy)) {
                    HStack(spacing: 6) {
                        InteractiveBadge()
                        Text(tr("Seulement les widgets interactifs"))
                            .font(.subheadline)
                    }
                }
                .tint(.accentColor)
                .accessibilityIdentifier("builder-interactive-filter")
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], alignment: .leading, spacing: 14) {
                ForEach(kinds.filter { !onlyInteractive || $0.isInteractive || selection.contains($0) }) { kind in
                    kindCell(kind)
                }
            }
            Text("\(Image(systemName: "hand.tap.fill")) Interactif : s'utilise depuis l'écran d'accueil, sans ouvrir l'app (valider, cocher, ajouter, scanner).")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var widgetsDetail: String {
        let count = Fmt.plural(selection.count, tr("sélectionné"), tr("sélectionnés"))
        return format == .small ? count : tr("\(count) · \(Composer.maxCount(for: format)) au plus")
    }

    private func kindCell(_ kind: WidgetKind) -> some View {
        let isSelected = selection.contains(kind)
        let order = (selection.firstIndex(of: kind) ?? 0) + 1
        let isAvailable = BuilderSelection.fits(kind, format)
        // Widgets with no small size say where they exist (« Moyen · Grand »).
        let sizes = kind.families.compactMap { WidgetFormat($0) }.map(\.title).joined(separator: " · ")
        let design = styled(kind)
        let family: WidgetFamily = kind.families.contains(.systemSmall) ? .systemSmall : .systemMedium
        return Button {
            toggle(kind)
        } label: {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    WidgetPreview(design: design, family: family, payload: payload(design))
                        .overlay {
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 3)
                        }
                        .scaleEffect(isSelected ? 0.96 : 1)
                    // Order matters for medium and large widgets: it is the order they are laid out in.
                    Image(systemName: isSelected ? (format == .small ? "checkmark.circle.fill" : "\(order).circle.fill") : "circle")
                        .font(.system(size: 20, weight: .semibold))
                        .symbolRenderingMode(.palette)
                        .foregroundStyle(isSelected ? AnyShapeStyle(.onAccent) : AnyShapeStyle(Color.white), isSelected ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.clear))
                        .shadow(color: .black.opacity(isSelected ? 0 : 0.35), radius: 2)
                        .padding(5)
                }
                HStack(spacing: 4) {
                    Text(kind.title)
                        .font(.caption.weight(isSelected ? .semibold : .regular))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                    if kind.isInteractive {
                        InteractiveBadge()
                    }
                    if kind.isPremium && !model.isPremium {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color.premiumInk)
                    }
                }
                if !BuilderSelection.hasSmall(kind) && !sizes.isEmpty {
                    Text(sizes)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        // Never disabled for its size: picking a widget the current size doesn't have switches to a size that has it.
        .opacity(isAvailable ? 1 : 0.6)
        .animation(.spring(response: 0.3, dampingFraction: 0.75), value: isSelected)
        .accessibilityLabel(Text(kind.title))
        .accessibilityIdentifier("builder-kind-\(kind.rawValue)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var continueBar: some View {
        VStack(spacing: 0) {
            Divider()
            Button {
                Haptics.tap()
                if !designs.isEmpty { onChoose(designs) }
            } label: {
                Label(continueTitle, systemImage: "paintbrush.pointed")
                    .font(.headline)
                    .foregroundStyle(.onAccent)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .buttonBorderShape(.capsule)
            .disabled(designs.isEmpty)
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .accessibilityIdentifier("creator-continue")
        }
        .background(.bar)
    }

    /// « Changer de widget » with several widgets picked: they are made apart, not merged.
    private var separates: Bool { !combines && format == .small && selection.count > 1 }

    private var continueTitle: String {
        if separates { return tr("Créer les \(selection.count) widgets séparés") }
        if format == .small && selection.count > 1 { return tr("Personnaliser les \(selection.count) widgets") }
        return tr("Personnaliser le widget")
    }

    // MARK: Actions

    private func toggle(_ kind: WidgetKind) {
        Haptics.tap()
        withAnimation(.spring(response: 0.32, dampingFraction: 0.82)) {
            // « Changer de widget »: no size to choose, several small widgets can be picked; after a widget
            // with no small size (alone in medium), the next pick starts again from small.
            let from = (combines || format == .small) ? BuilderSelection.Choice(format: format, selection: selection) : .init(format: .small, selection: [])
            let next = BuilderSelection.toggled(from, kind)
            format = next.format
            selection = next.selection
        }
    }

    /// A new size keeps the widgets the person picked, as they are: nothing added, nothing removed.
    /// When they don't make a widget of that size, the preview says what to change.
    private func setFormat(_ newFormat: WidgetFormat) {
        guard newFormat != format else { return }
        Haptics.tap()
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            format = newFormat
        }
    }
}

/// How picking a widget changes the space creator's size and selection. Pure, so it can be tested.
enum BuilderSelection {
    struct Choice: Equatable {
        var format: WidgetFormat
        /// Selected widgets, in the order they were picked.
        var selection: [WidgetKind]
    }

    /// Whether a widget can take part in a widget of this size (on its own, or combined).
    static func fits(_ kind: WidgetKind, _ format: WidgetFormat) -> Bool {
        switch format {
        case .small: kind.families.contains(.systemSmall)
        case .medium: kind.families.contains(.systemSmall) || kind.families.contains(.systemMedium)
        case .large: kind.homeFamilies.isEmpty == false
        }
    }

    static func hasSmall(_ kind: WidgetKind) -> Bool { kind.families.contains(.systemSmall) }

    static func toggled(_ choice: Choice, _ kind: WidgetKind) -> Choice {
        var next = choice
        if let index = next.selection.firstIndex(of: kind) {
            guard next.selection.count > 1 else { return next }
            next.selection.remove(at: index)
            return next
        }
        if !fits(kind, next.format) {
            // The current size doesn't have this widget: go to the smallest size that does, and start from it.
            let sizes: [WidgetFormat] = [.medium, .large]
            guard let size = sizes.first(where: { kind.families.contains($0.family) }) else { return next }
            return Choice(format: size, selection: [kind])
        }
        if next.format == .medium, !hasSmall(kind) || next.selection.contains(where: { !hasSmall($0) }) {
            // A widget with no small size can't be merged with another: it stands alone, and so does the
            // selection it would have to share the row with.
            next.selection = [kind]
            return next
        }
        // Full: the oldest choice makes room for the new one.
        if next.selection.count >= Composer.maxCount(for: next.format) { next.selection.removeFirst() }
        next.selection.append(kind)
        return next
    }
}

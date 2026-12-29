import PhotosUI
import SwiftUI
import UIKit
import WidgetKit

/// The Studio in its own sheet: a saved widget from « Mes widgets », or a new one from the Store.
struct EditorView: View {
    let request: EditorRequest
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            WidgetStudio(request: request, isPushed: false) { dismiss() }
        }
    }
}

/// Photos imported while editing. Those the saved widgets don't use are deleted once the Studio is gone
/// for good (not when a page is pushed over it, nor when a change is undone).
final class StudioPhotoSession {
    var imported: [String] = []
    var kept: Set<String> = []

    deinit {
        for name in imported where !kept.contains(name) {
            ImageStore.delete(named: name)
        }
    }
}

/// The Widget Studio (« l'Atelier »): every widget is made and changed here, whether it comes from « Créer », the
/// Store, a pack or « Mes widgets ». Two chapters under the stage: « Contenu » (what the widget shows, the order of
/// the widgets inside; the size is chosen before) and « Style » (the look). The stage acts on
/// the widget: a touch on a widget inside opens it, « + » adds one. Several widgets made together are edited one
/// after the other and can share their look. Every change can be undone and redone.
/// A frame kept outside SwiftUI's observation: writing it never redraws the view.
final class FrameBox {
    var rect: CGRect = .zero
}

struct WidgetStudio: View {
    @Environment(AppModel.self) private var model
    @Environment(Router.self) private var router

    /// Pushed inside another flow (a creation, a pack): its back button returns to the selection.
    let isPushed: Bool
    /// Closes the Studio, and the flow that opened it, once the widgets are saved or the edit dropped.
    let onClose: () -> Void
    /// The Créer tab: opens the other widgets. Gives the Studio a « Changer de widget » button under the preview.
    let onChangeWidget: (() -> Void)?

    @State private var designs: [WidgetDesign]
    @State private var index = 0
    @State private var family: WidgetFamily
    @State private var paywall: PaywallContext?
    /// A double tap on « Enregistrer » saves once (not two celebrations and two flights).
    @State private var saveGuard = TapGuard()
    @State private var confirmDiscard = false
    @State private var confirmDelete = false
    @State private var photoItem: PhotosPickerItem?
    @State private var isImportingPhoto = false
    @State private var backgroundTab: BackgroundKind
    /// Where the preview is on screen, read only when saving (a reference, so animating the stage never redraws the Studio).
    @State private var previewFrame = FrameBox()
    /// The tool open under the stage (never « Taille »; « Contenu » is the last tool).
    @State private var section: StudioSection
    /// Widgets made together wear the same look while this is on: a change to one goes to all.
    @State private var sharesLook: Bool
    // Undo and redo: the widgets as they were before each change, and after each undo.
    @State private var past: [[WidgetDesign]] = []
    @State private var future: [[WidgetDesign]] = []
    @State private var lastChange = Date.distantPast
    @State private var restored: [WidgetDesign]?
    @State private var photos = StudioPhotoSession()
    /// What « Contenu » shows: the widgets inside, one of them, or the choice of a widget to add or put in its place.
    @State private var partsPanel: StudioPartsPanel = .list
    /// Where « Fermer » of the choice of a widget goes back to (the list, or the widget it was opened from).
    @State private var pickerBack: StudioPartsPanel = .list
    /// The widget inside opened last on the stage: its icon, text and chart can then be touched too.
    @State private var stagePart: Int?
    /// What the preview draws of the widget.
    @State private var drawn: StudioDrawn?
    /// After an edit of the widgets inside: the size that changed (with « Annuler »), or why nothing changed.
    @State private var comboNote: StudioComboNote?
    /// « Sur mon écran »: the widget on a Home Screen, at its real size.
    @State private var showsOnMyScreen = false
    /// « Enregistrer le widget » touched in « Sur mon écran »: saved once it has closed.
    @State private var savesAfterPreview = false
    /// The settings fill most of the screen once the person scrolls them or changes a setting: the widget shrinks
    /// above them, still in view. Pulled down from their top, or the handle or the small widget touched, they go
    /// back down under the large widget.
    @State private var panelRaised = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// The person touched an element of the preview once: the tip about it goes away.
    @AppStorage("tessera.studioKnowsStageTouch") private var knowsStageTouch = false

    private let isNew: Bool
    private let originals: [WidgetDesign]

    init(request: EditorRequest, isPushed: Bool, onChangeWidget: (() -> Void)? = nil, onClose: @escaping () -> Void) {
        // SwiftUI builds a navigation destination before it is shown, sometimes before the widgets
        // are ready: never an empty list.
        let designs = request.designs.isEmpty ? [request.design] : request.designs
        _designs = State(initialValue: designs)
        // The size the request asks for (a Lock Screen size from its creator) when the widget has it, else its own.
        var opening = request.design.displayFormat.family
        if let asked = request.family, request.design.families.contains(asked) { opening = asked }
        _family = State(initialValue: opening)
        _backgroundTab = State(initialValue: BackgroundKind(request.design.background))
        // « Style » by default (also for « Taille », chosen before the Studio), or the tool the request names.
        let asked = request.section.flatMap(StudioSection.init(name:))
        _section = State(initialValue: asked == nil || asked == .size ? .style : asked!)
        _sharesLook = State(initialValue: designs.count > 1 && designs.dropFirst().allSatisfy { $0.withLook(of: designs[0]) == $0 })
        isNew = request.isNew
        originals = designs
        self.isPushed = isPushed
        self.onClose = onClose
        self.onChangeWidget = onChangeWidget
    }

    private var design: WidgetDesign { designs[index] }
    private var edited: Binding<WidgetDesign> { $designs[index] }
    private var hasChanges: Bool { isNew || designs != originals }
    private var needsPremium: Bool { !model.isPremium && designs.contains(where: \.usesPremiumFeatures) }
    /// The widgets this save keeps: every new one in order within the free limit (photos and quotes always),
    /// all of them with Premium or once saved.
    private var savedDesigns: [WidgetDesign] { isNew ? model.fitting(designs) : designs }
    /// New widgets beyond the free limit (photos and quotes never count): the Studio says so from the start.
    private var exceedsFreeLimit: Bool { isNew && savedDesigns.count < designs.count }

    private var title: String {
        // In the Créer tab the Studio is the tab itself: it carries the tab's name, as in the « Atelier » design.
        if onChangeWidget != nil { return tr("Créer") }
        if !isNew { return tr("Studio") }
        return designs.count > 1 ? tr("Nouveaux widgets") : tr("Nouveau widget")
    }

    // The body is split in parts so each is type-checked on its own.
    var body: some View {
        let input = studioInput
        let sections = Self.sections(for: input, design: design, open: section)
        observed(dialogs(screen(input, sections: sections)), sections: sections)
            .interactiveDismissDisabled(hasChanges && !isNew)
    }

    private func screen(_ input: StudioInput, sections: [StudioSection]) -> some View {
        VStack(spacing: 0) {
            // Always in view: every change shows at once.
            stage(input.payload, sections: sections)
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { previewFrame.rect = $0 }
            if designs.count > 1 { widgetSwitcher }
            if let comboNote {
                StudioComboNoteView(note: comboNote, onUndo: undo, onClose: closeNote)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                    .transition(.opacity)
            }
            panelHandle
            // On the Lock Screen, iOS draws widgets in its own colors: « Contenu » alone, without the tools.
            // No steps: the tools only, « Contenu » being the last one (PDG, 2026-11-26).
            if !isLockScreen {
                StudioSectionBar(sections: Self.styleTools(sections), selection: $section, marksPremium: !model.isPremium)
            }
            Divider()
            settings(input)
        }
        .cristalScreen()
        .safeAreaInset(edge: .bottom) { saveBar }
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbarContent }
    }

    /// The widget, which the person acts on: a touch on its icon, its text, its chart, its border or its background opens
    /// the tool that changes it; a touch on a widget inside opens it first (nothing on the Lock Screen).
    private func stage(_ payload: WidgetPayload, sections: [StudioSection]) -> some View {
        StudioStage(
            design: design, family: $family, payload: payload, isExample: !model.hasOwnData(for: design),
            selectedPart: chapter == .content ? shownPanel.partIndex : nil, onPart: stagePartAction,
            onElement: isLockScreen ? nil : { openElement($0, sections: sections) }, elementsPart: stagePart,
            onDrawn: { if drawn != $0 { drawn = $0 } },
            isCompact: panelRaised, onExpand: { raisePanel(false) }
        ) {
            stageFooter
        }
    }

    // MARK: Settings raised over the stage

    /// Above the chapters: the panel's handle. Touched or dragged, it raises the settings or brings them back down.
    private var panelHandle: some View {
        Button {
            Haptics.tap()
            raisePanel(!panelRaised)
        } label: {
            Capsule()
                .fill(Color.secondary.opacity(0.45))
                .frame(width: 40, height: 5)
                .frame(maxWidth: .infinity, minHeight: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            DragGesture(minimumDistance: 8).onEnded { drag in
                raisePanel(drag.translation.height < 0)
            }
        )
        .padding(.horizontal, 20)
        .accessibilityLabel(Text(panelRaised ? tr("Agrandir l'aperçu") : tr("Agrandir les réglages")))
        .accessibilityIdentifier("studio-panel-handle")
    }

    /// Raises the settings over the stage (the widget shrinks beside its buttons) or brings them back down.
    private func raisePanel(_ raised: Bool) {
        guard raised != panelRaised, !(raised && Self.panelStaysDown) else { return }
        withAnimation(reduceMotion ? .easeInOut(duration: 0.2) : .spring(response: 0.38, dampingFraction: 0.86)) {
            panelRaised = raised
        }
    }

    /// The settings scrolled down a little: they rise. Pulled down past their top: they go back down.
    /// `top` is the top of their content in the scroll view (0 at rest, negative once scrolled).
    private func followSettings(top: CGFloat) {
        if top < -24 {
            raisePanel(true)
        } else if top > 44 {
            raisePanel(false)
        }
    }

    /// Captures for the ads and the screenshots scrolled by the app: the large widget stays (debug only).
    private static var panelStaysDown: Bool {
        #if DEBUG
        UserDefaults.standard.bool(forKey: "studioPanelStill") || UserDefaults.standard.string(forKey: "screenshotScroll") != nil
        #else
        false
        #endif
    }

    /// What a change of setting leaves as it is: the size and the widgets inside, which the person watches on the
    /// large widget.
    private static func sameStructure(_ old: WidgetDesign, _ new: WidgetDesign) -> Bool {
        old.kind == new.kind
            && old.displayFormat.family == new.displayFormat.family
            && old.options.parts.map(\.kind) == new.options.parts.map(\.kind)
    }

    /// An element of the widget touched on the stage: its tool opens (a widget without a chart tool: the colors).
    private func openElement(_ element: StudioElement, sections: [StudioSection]) {
        let tool = element.section
        withAnimation(.easeInOut(duration: 0.2)) {
            section = sections.contains(tool) ? tool : .colors
        }
        if !knowsStageTouch { knowsStageTouch = true }
    }

    private var stagePartAction: ((Int) -> Void)? {
        if isLockScreen { return nil }
        return { part in openPart(part) }
    }

    /// On the stage, under the widget: « Changer de widget » (Créer), « + » (it says why when the size is full), « Sur mon écran ».
    /// Settings raised: « + » and « Sur mon écran » in a column beside the small widget (« Changer de widget » comes
    /// back with the large one).
    @ViewBuilder private var stageFooter: some View {
        if panelRaised {
            VStack(spacing: 8) {
                stageButtons
            }
        } else {
            HStack(spacing: 10) {
                if let onChangeWidget { changeWidgetButton(onChangeWidget) }
                Spacer(minLength: 0)
                stageButtons
            }
        }
    }

    @ViewBuilder private var stageButtons: some View {
        if canAddPart {
            StudioRoundButton(symbol: "plus", title: tr("Ajouter un widget"), identifier: "stage-add") {
                requestAdd()
            }
        }
        StudioRoundButton(symbol: "eye", title: tr("Sur mon écran"), identifier: "studio-on-my-screen") {
            showsOnMyScreen = true
        }
    }

    /// Créer: the other widgets (every space, photos and quotes, Lock Screen) open in a sheet.
    private func changeWidgetButton(_ action: @escaping () -> Void) -> some View {
        Button {
            Haptics.tap()
            action()
        } label: {
            Label(tr("Changer de widget"), systemImage: "square.grid.2x2")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.accentColor)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .padding(.horizontal, 16)
                .frame(minHeight: 44)
                .cristalGlass(in: Capsule())
        }
        .buttonStyle(.pressable)
        .accessibilityIdentifier("create-change")
    }

    private func settings(_ input: StudioInput) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if needsPremium {
                    premiumNotice
                } else if exceedsFreeLimit {
                    limitNotice
                }
                if !knowsStageTouch && !isLockScreen && !design.isCombo && section == .style {
                    StudioNote(text: tr("Touche l'icône, le texte ou le graphique sur l'aperçu pour le changer directement."), symbol: "hand.tap")
                        .accessibilityIdentifier("studio-touch-tip")
                }
                chapterContent(input)
            }
            .padding(.horizontal, 20)
            .padding(.top, 14)
            .padding(.bottom, 24)
            .onGeometryChange(for: CGFloat.self) { $0.frame(in: .named(Self.settingsSpace)).minY } action: { top in
                followSettings(top: top)
            }
            // In a sheet, iOS moves the sheet instead of the settings pulled down at their top: their position
            // never shows the pull, the finger's travel does.
            .background(StudioPullDownWatcher { raisePanel(false) })
        }
        .coordinateSpace(.named(Self.settingsSpace))
        // Another chapter, tool, widget of the set or panel: back to the top.
        .id("\(chapter.rawValue)-\(section.rawValue)-\(index)-\(shownPanel.key)")
        .scrollDismissesKeyboard(.interactively)
        .screenshotScroll()
    }

    private static let settingsSpace = "studio-settings"

    private func dialogs<Content: View>(_ content: Content) -> some View {
        content
            .confirmationDialog(tr("Abandonner les modifications ?"), isPresented: $confirmDiscard, titleVisibility: .visible) {
                Button(tr("Abandonner"), role: .destructive) { onClose() }
            }
            .confirmationDialog(tr("Supprimer ce widget ?"), isPresented: $confirmDelete, titleVisibility: .visible) {
                Button(tr("Supprimer"), role: .destructive, action: deleteDesign)
            } message: {
                Text(tr("Les widgets qui l'affichent reviendront au modèle par défaut."))
            }
            .sheet(item: $paywall) { PaywallView(context: $0) }
            .fullScreenCover(isPresented: $showsOnMyScreen, onDismiss: saveAfterPreview) {
                HomeScreenPreview(design: design, family: family, payload: payload) {
                    if showsOnMyScreen {
                        // Still on screen: saved once it has closed.
                        savesAfterPreview = true
                        showsOnMyScreen = false
                    } else {
                        // It closed itself first.
                        save()
                    }
                }
            }
    }

    private func observed<Content: View>(_ content: Content, sections: [StudioSection]) -> some View {
        content
            .task(id: partKinds) { await model.prepare(design) }
            .task(id: design.options.coinID) { if design.kind == .crypto { await model.prepare(design) } }
            .task { await prepareOthers() }
            .onChange(of: photoItem) { _, item in importPhoto(item) }
            .onChange(of: designs) { old, new in record(from: old, to: new) }
            .onChange(of: design.background) { _, background in backgroundTab = BackgroundKind(background) }
            .onChange(of: index) { _, _ in
                showCurrent()
                partsPanel = .list
                stagePart = nil
                comboNote = nil
            }
            .onChange(of: chapter) { _, opened in
                // Leaving « Contenu »: its choice and widget panels close (opening a widget or the choice from
                // elsewhere sets the panel along with the chapter, so only leaving resets it).
                if opened != .content { partsPanel = .list }
                // A refusal is stale in another chapter; a note with « Annuler » stays until another change.
                if let comboNote, !comboNote.canUndo { self.comboNote = nil }
            }
            .onChange(of: sections) { _, shown in
                if !shown.contains(section) { section = .style }
            }
            .onChange(of: sharesLook) { _, shares in
                if shares { shareLook() }
            }
    }

    /// The kinds drawn (every widget inside of a combined widget): one added is prepared too.
    private var partKinds: [WidgetKind] {
        design.isCombo ? design.options.parts.map(\.kind) : [design.kind]
    }

    private func prepareOthers() async {
        for other in designs.dropFirst() { await model.prepare(other) }
    }

    /// Another widget of the set chosen, or a step undone: its size and background are shown. A Lock Screen size
    /// stays while the widget has it (opened from the Lock Screen creator).
    private func showCurrent() {
        if !(family.isAccessory && design.families.contains(family)) {
            family = design.displayFormat.family
        }
        backgroundTab = BackgroundKind(design.background)
    }

    /// « Même style » turned on: every widget takes the look of the one being edited.
    private func shareLook() {
        let lead = design
        withAnimation { designs = designs.map { $0.id == lead.id ? $0 : $0.withLook(of: lead) } }
    }

    private func deleteDesign() {
        // The saved version: its own photo goes with it.
        model.delete(originals.first { $0.id == design.id } ?? design)
        onClose()
    }

    /// Only the tools of what the widget shows: « Graphique » when it draws one, « Icône » when it has one.
    /// « Graphique » stays while it is open: back on « Auto », a widget may show its lines instead of the chart just tried.
    private static func sections(for input: StudioInput, design: WidgetDesign, open: StudioSection) -> [StudioSection] {
        let chart: ChartFamily = input.tile?.visual.chartFamily ?? ChartFamily.none
        let hasIcon = (design.isCombo ? design.options.parts.contains { $0.kind.usesTileLayout } : design.kind.usesTileLayout) && input.draws(.icon)
        let hasChart = chart != ChartFamily.none && (input.draws(.chart) || open == .chart)
        return StudioSection.allCases.filter { ($0 != .chart || hasChart) && ($0 != .icon || hasIcon) }
    }

    /// The tools: every section but « Taille », « Contenu » last.
    private static func styleTools(_ sections: [StudioSection]) -> [StudioSection] {
        sections.filter { $0 != .size && $0 != .content } + sections.filter { $0 == .content }
    }

    @ToolbarContentBuilder private var toolbarContent: some ToolbarContent {
        if !isPushed {
            ToolbarItem(placement: .cancellationAction) {
                Button(tr("Annuler")) {
                    if hasChanges && !isNew { confirmDiscard = true } else { onClose() }
                }
            }
        }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button(action: undo) {
                Image(systemName: "arrow.uturn.backward")
            }
            .disabled(past.isEmpty)
            .accessibilityLabel(Text(tr("Retour en arrière")))
            .accessibilityIdentifier("studio-undo")
            Button(action: redo) {
                Image(systemName: "arrow.uturn.forward")
            }
            .disabled(future.isEmpty)
            .accessibilityLabel(Text(tr("Retour en avant")))
            .accessibilityIdentifier("studio-redo")
        }
    }

    /// Widgets made together: which one is being edited, and whether they share their look.
    private var widgetSwitcher: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                switcherChips
                    .padding(.horizontal, 20)
            }
            // The widget being edited stays in view, with the next one beside it.
            .onChange(of: index) { _, current in
                guard designs.indices.contains(current) else { return }
                withAnimation { proxy.scrollTo(designs[current].id, anchor: .center) }
            }
        }
        .padding(.top, 8)
    }

    private var switcherChips: some View {
        // Beyond the free limit, a widget carries a lock: it isn't saved without Premium.
        let savedIDs = Set(savedDesigns.map(\.id))
        let premium = tr("Premium")
        return HStack(spacing: 8) {
            ForEach(Array(designs.enumerated()), id: \.element.id) { pair in
                let isLocked = !savedIDs.contains(pair.element.id)
                FilterChip(title: "\(pair.offset + 1) · \(pair.element.name)", symbol: isLocked ? "lock.fill" : nil, isSelected: pair.offset == index) {
                    Haptics.tap()
                    withAnimation(.easeInOut(duration: 0.2)) { index = pair.offset }
                }
                .id(pair.element.id)
                .accessibilityIdentifier("studio-widget-\(pair.offset + 1)")
                .accessibilityLabel(Text(tr("Widget \(pair.offset + 1) sur \(designs.count) : \(pair.element.name)")))
                .accessibilityValue(isLocked ? premium : "")
            }
            Rectangle().fill(Color.secondary.opacity(0.3)).frame(width: 1, height: 24)
            FilterChip(title: tr("Même style"), symbol: sharesLook ? "link" : "link.badge.plus", isSelected: sharesLook) {
                Haptics.tap()
                sharesLook.toggle()
            }
            .accessibilityIdentifier("studio-share-look")
            .accessibilityHint(Text(tr("Le thème, les couleurs, le fond et la bordure vont à tous les widgets")))
        }
    }

    // MARK: Studio

    private var payload: WidgetPayload { model.previewPayload(for: design) }

    /// The size used for the small previews: the one shown, or the widget's own on the Lock Screen.
    private var gridFamily: WidgetFamily {
        family.isAccessory ? design.displayFormat.family : family
    }

    private var studioInput: StudioInput {
        let payload = self.payload
        var tile: Tile?
        if design.kind.usesTileLayout && !design.isCombo {
            let context = RenderContext(design: design, style: ResolvedStyle(design: design), family: gridFamily, date: Date(), payload: payload, isInteractive: false)
            let made = TileFactory.make(context)
            tile = made.empty == nil ? made : nil
        }
        return StudioInput(payload: payload, family: gridFamily, tile: tile, drawn: drawn?.widget == design.id ? drawn?.elements : nil)
    }

    // MARK: Tools

    /// What the panel shows, derived from the tool open: « Contenu », or a tool of the look. The Lock Screen has « Contenu » only.
    private var chapter: StudioChapter { isLockScreen || section == .content ? .content : .style }

    @ViewBuilder private func chapterContent(_ input: StudioInput) -> some View {
        switch chapter {
        case .content:
            contentChapter(input)
        case .style:
            styleTool(input)
        }
    }

    /// « Contenu »: the list, one widget inside, or the choice of a widget, in the panel under the stage.
    @ViewBuilder private func contentChapter(_ input: StudioInput) -> some View {
        switch shownPanel {
        case .list:
            contentList(input)
        case let .part(part):
            partDetail(part, input: input)
        case .adding:
            kindPicker(replacing: nil)
        case let .replacing(part):
            kindPicker(replacing: part)
        }
    }

    /// What the widget shows, and the order of the widgets inside. The size is chosen before the Studio (Créer);
    /// the widgets inside are opened on the stage, added with its « + ».
    @ViewBuilder private func contentList(_ input: StudioInput) -> some View {
        StudioPanelHeader(title: tr("Contenu"))
        if parts.count > 1 && !isLockScreen {
            StudioNote(text: tr("Touche une partie du widget pour la changer."), symbol: "hand.tap")
        }
        if isLockScreen {
            StudioNote(text: tr("Sur l'écran verrouillé, l'iPhone affiche les widgets dans ses propres couleurs : il n'y a pas de style à choisir."),
                       symbol: "lock.iphone")
                .accessibilityIdentifier("studio-lock-note")
        }
        currentContent(input, showsDelete: true)
    }

    /// What the widget shows: its name, the data it needs, its options (a widget alone; those of the widgets inside
    /// are in each one's panel), the elements shown, and « Supprimer » for a saved widget.
    @ViewBuilder private func currentContent(_ input: StudioInput, showsDelete: Bool) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            if !model.hasOwnData(for: design) && !design.dataItems.isEmpty {
                Text(tr("Aperçu avec des données d'exemple. Renseigne tes données ci-dessous : ton widget affichera les tiennes."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            nameSection
            // The order of the widgets inside, under the name (a widget alone has none).
            if showsDelete && parts.count > 1 && !isLockScreen {
                StudioLayoutPanel(parts: parts, onMove: { movePart(from: $0, to: $1) })
            }
            // What the widget needs from the person, asked here and shared with every widget.
            if !design.dataItems.isEmpty {
                WidgetDataSection(items: design.dataItems)
            }
            if !design.isCombo {
                KindOptionsSection(design: edited)
            }
            StudioElementsPanel(design: edited, tile: input.tile)
            if showsDelete && !isNew && designs.count == 1 { deleteButton }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("studio-content")
    }

    /// One widget inside: « Remplacer », « Retirer » (not the last one), its settings (a widget alone: what it shows),
    /// « Va bien avec », and « Fermer » back to the list.
    @ViewBuilder private func partDetail(_ part: Int, input: StudioInput) -> some View {
        if parts.indices.contains(part) {
            let shown = parts[part]
            StudioPanelHeader(title: shown.name, detail: partSubtitle(shown))
            StudioPartActions(
                canReplace: !isLockScreen, canRemove: parts.count > 1,
                onReplace: { openPicker(.replacing(part)) }, onRemove: { removePart(part) }
            )
            if parts.count > 1 {
                ComboPartSettingsView(design: edited, index: part)
            } else {
                currentContent(input, showsDelete: false)
            }
            if !isLockScreen && addLimit == nil {
                StudioGoesWellWith(
                    base: design, kinds: goesWellWith, groupTitle: groupTitle,
                    onAdd: { addPart($0) }, onShowAll: { requestAdd() }
                )
            }
            closePartButton
        }
    }

    private var closePartButton: some View {
        Button {
            Haptics.tap()
            withAnimation(.easeInOut(duration: 0.2)) { partsPanel = .list }
        } label: {
            Text(tr("Fermer"))
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .accessibilityIdentifier("part-close")
    }

    /// The choice of a widget to add next to the others, or to put in the place of one.
    @ViewBuilder private func kindPicker(replacing target: Int?) -> some View {
        let current = parts
        if let target, current.indices.contains(target) {
            let replaced = current[target]
            StudioKindPicker(
                title: tr("Remplacer \(replaced.name)"), kinds: partCandidates, base: design, currentKind: replaced.kind,
                refusal: { StudioPartRules.refusal(replacing: target, with: $0, in: current) },
                identifierPrefix: "replace-kind-",
                onPick: { kind in
                    // The same widget again would lose its settings: nothing to replace.
                    if kind == replaced.kind { closePicker() } else { replacePart(target, with: kind) }
                },
                onClose: closePicker
            )
        } else {
            StudioKindPicker(
                title: tr("Ajouter à côté de \(design.name)"), kinds: partCandidates, base: design, currentKind: nil,
                refusal: { StudioPartRules.refusal(adding: $0, to: current) },
                identifierPrefix: "add-kind-",
                onPick: { addPart($0) },
                onClose: closePicker
            )
        }
    }

    /// « Style »: the tool chosen in the row under the chapters, its panel as before.
    @ViewBuilder private func styleTool(_ input: StudioInput) -> some View {
        switch section {
        case .size, .content:
            // In the chapter « Contenu », never a tool of « Style ».
            EmptyView()
        case .style:
            StudioStylePanel(design: edited, input: input)
        case .colors:
            StudioColorsPanel(design: edited, input: input)
        case .text:
            StudioTextPanel(design: edited, input: input)
        case .icon:
            StudioIconPanel(design: edited, part: iconPart)
        case .background:
            backgroundSection
            textureSection
            StudioNote(text: tr("iOS ne laisse pas un widget montrer le fond d'écran à travers lui : une vraie transparence n'est pas possible. Ardane propose le Verre (givre et reflets dessinés), les dégradés doux et ta photo. Les apparences « Teinté » ou transparentes d'iOS (Personnaliser l'écran d'accueil) s'appliquent aussi aux widgets Ardane."))
        case .border:
            StudioBorderPanel(design: edited)
        case .chart:
            StudioChartPanel(design: edited, input: input)
        case .density:
            StudioDensityPanel(design: edited, input: input)
        case .myStyles:
            StudioMyStylesPanel(design: edited, input: input)
        }
    }

    /// The widget inside whose icon « Icône » changes: the one opened last, else the first that has an icon.
    private var iconPart: Int {
        let parts = design.options.parts
        if let stagePart, parts.indices.contains(stagePart), parts[stagePart].kind.usesTileLayout { return stagePart }
        return parts.firstIndex { $0.kind.usesTileLayout } ?? 0
    }

    // MARK: Sections

    private var premiumNotice: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "sparkles")
                .foregroundStyle(Color.premiumInk)
                .font(.headline)
            VStack(alignment: .leading, spacing: 4) {
                Text(tr("Ce widget utilise Premium"))
                    .font(.subheadline.weight(.semibold))
                Text(design.premiumFeatures.joined(separator: " · "))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            unlockButton { paywall = .designs(designs.filter(\.usesPremiumFeatures)) }
        }
        .padding(14)
        .background(Color.premiumFill.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    /// « Débloquer » in the gold of Premium.
    private func unlockButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(tr("Débloquer"))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.premiumGoldInk)
                .padding(.horizontal, 12)
                .frame(minHeight: 32)
                .background(Color.premiumGold, in: Capsule())
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }

    /// More new widgets than the free plan keeps: the ones beyond the limit are locked, or none fits.
    private var limitNotice: some View {
        let context = PaywallContext.designLimit
        return HStack(alignment: .top, spacing: 12) {
            Image(systemName: context.symbol)
                .foregroundStyle(Color.premiumInk)
                .font(.headline)
            VStack(alignment: .leading, spacing: 4) {
                Text(context.title)
                    .font(.subheadline.weight(.semibold))
                Text(savedDesigns.isEmpty ? context.detail : tr("Sans Premium, les widgets marqués d'un cadenas ne seront pas enregistrés."))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            unlockButton { paywall = context }
        }
        .padding(14)
        .background(Color.premiumFill.opacity(0.55), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var nameSection: some View {
        EditorSection(title: tr("Nom")) {
            TextField(tr("Nom du widget"), text: edited.name)
                .accessibilityIdentifier("widget-name")
                .textInputAutocapitalization(.sentences)
                .submitLabel(.done)
                .padding(12)
                .background(.screenFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var backgroundSection: some View {
        EditorSection(title: tr("Fond"), isPremium: !model.isPremium) {
            VStack(alignment: .leading, spacing: 14) {
                Picker(tr("Fond"), selection: $backgroundTab) {
                    Text(tr("Style")).tag(BackgroundKind.theme)
                    Text(tr("Couleur")).tag(BackgroundKind.color)
                    Text(tr("Dégradé")).tag(BackgroundKind.gradient)
                    Text(tr("Verre")).tag(BackgroundKind.glass)
                    Text(tr("Photo")).tag(BackgroundKind.photo)
                }
                .pickerStyle(.segmented)
                .onChange(of: backgroundTab) { _, tab in
                    switch tab {
                    case .theme: designs[index].background = .theme
                    case .color:
                        if case .color = design.background {} else { designs[index].background = .color(Palette.backgrounds[0].hex) }
                    case .gradient: designs[index].background = .gradient
                    case .glass: designs[index].background = .glass
                    case .photo: break
                    }
                }

                switch backgroundTab {
                case .color:
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 10) {
                        ForEach(Palette.backgrounds) { swatch in
                            ColorDot(hex: swatch.hex, isSelected: design.background == .color(swatch.hex), size: 40) {
                                designs[index].background = .color(swatch.hex)
                            }
                            .accessibilityLabel(Text(swatch.name))
                        }
                    }
                    ColorPicker(tr("Autre couleur"), selection: Binding(
                        get: {
                            if case let .color(hex) = design.background { return Color(hex: hex) }
                            return Color(hex: Palette.backgrounds[0].hex)
                        },
                        set: { designs[index].background = .color($0.hexString) }
                    ), supportsOpacity: false)
                    .font(.subheadline)
                case .gradient:
                    gradientSettings
                case .glass:
                    Text(tr("Du verre dépoli teinté de la couleur principale, avec ses reflets. Change la couleur principale pour le teinter."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                case .theme:
                    Text(tr("Le fond du style choisi, clair ou sombre selon le style."))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                case .photo:
                    PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
                        HStack {
                            Image(systemName: "photo.on.rectangle")
                            Text(BackgroundKind(design.background) == .photo ? tr("Changer de photo") : tr("Choisir une photo"))
                            Spacer()
                            if isImportingPhoto { ProgressView() }
                        }
                        .font(.subheadline.weight(.medium))
                        .padding(12)
                        .background(.screenFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    .buttonStyle(.pressable)
                    StudioWallpaperPicker { importWallpaper($0) }
                    if case .photo = design.background {
                        StudioSlider(title: tr("Voile pour la lisibilité"), value: Binding(
                            get: { design.style.veil ?? 0.28 },
                            set: { designs[index].style.veil = $0 }
                        ), range: 0...0.75)
                    }
                    StudioNote(text: tr("La photo est réduite pour tenir dans la mémoire limitée des widgets."))
                }
            }
        }
    }

    /// Automatic (from the main color) or the person's own: two colors, a direction and an intensity.
    @ViewBuilder private var gradientSettings: some View {
        Toggle(tr("Mon propre dégradé"), isOn: Binding(
            get: { design.style.gradient != nil },
            set: { isOn in
                designs[index].style.gradient = isOn
                    ? GradientSpec(startHex: ColorMath.shade(design.accentHex, 0.18), endHex: ColorMath.shade(design.accentHex, -0.45))
                    : nil
            }
        ))
        .font(.subheadline)
        if let spec = design.style.gradient {
            HStack(spacing: 16) {
                ColorPicker(tr("Couleur 1"), selection: Binding(
                    get: { Color(hex: spec.startHex) },
                    set: { designs[index].style.gradient?.startHex = $0.hexString }
                ), supportsOpacity: false)
                ColorPicker(tr("Couleur 2"), selection: Binding(
                    get: { Color(hex: spec.endHex) },
                    set: { designs[index].style.gradient?.endHex = $0.hexString }
                ), supportsOpacity: false)
            }
            .font(.subheadline)
            StudioChoices(
                options: GradientDirection.allCases,
                selection: Binding(get: { spec.direction }, set: { designs[index].style.gradient?.direction = $0 }),
                title: \.title,
                symbol: { $0.symbol }
            )
            StudioSlider(title: tr("Intensité"), value: Binding(
                get: { spec.intensity },
                set: { designs[index].style.gradient?.intensity = $0 }
            ), range: 0.1...1)
            FlowLayout(spacing: 8) {
                ForEach(Array(Self.gradientIdeas.enumerated()), id: \.offset) { _, idea in
                    Button {
                        withAnimation { designs[index].style.gradient = GradientSpec(startHex: idea.0, endHex: idea.1, direction: spec.direction, intensity: 1) }
                    } label: {
                        LinearGradient(colors: [Color(hex: idea.0), Color(hex: idea.1)], startPoint: .topLeading, endPoint: .bottomTrailing)
                            .frame(width: 44, height: 30)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .buttonStyle(.pressable)
                    .accessibilityLabel(Text(tr("Dégradé")))
                }
            }
        } else {
            Text(tr("Le dégradé suit la couleur principale."))
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private static let gradientIdeas: [(String, String)] = [
        ("FF9A62", "8E3BA8"), ("0B8FAC", "063A6B"), ("1B2250", "05060F"), ("F6D365", "FDA085"),
        ("84FAB0", "8FD3F4"), ("A18CD1", "FBC2EB"), ("434343", "000000"), ("F5F7FA", "C3CFE2"),
        ("FF5F6D", "FFC371"), ("11998E", "38EF7D"),
    ]

    private var textureSection: some View {
        EditorSection(title: tr("Texture"), isPremium: !model.isPremium) {
            VStack(alignment: .leading, spacing: 12) {
                StudioChoices(options: TextureKind.allCases, selection: edited.style.texture, title: \.title, identifier: { "texture-\($0.rawValue)" })
                if design.effectiveStyle.texture != .none {
                    StudioSlider(title: tr("Intensité"), value: edited.style.textureOpacity, range: 0.1...1)
                }
            }
        }
    }

    private var deleteButton: some View {
        Button(role: .destructive) {
            confirmDelete = true
        } label: {
            Label(tr("Supprimer ce widget"), systemImage: "trash")
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.bordered)
    }

    private var saveBar: some View {
        VStack(spacing: 0) {
            Divider()
            Group {
                if savesWithPremium { goldSaveButton } else { saveButton }
            }
            .accessibilityIdentifier("studio-save")
            .padding(.horizontal, 20)
            .padding(.vertical, 10)
            .animation(.easeInOut(duration: 0.25), value: savesWithPremium)
        }
        .background(.bar)
    }

    private var saveButton: some View {
        Button(action: save) {
            Text(saveTitle)
                .font(.headline)
                .foregroundStyle(hasChanges ? AnyShapeStyle(.onAccent) : AnyShapeStyle(.secondary))
                .frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: 14))
        .disabled(!hasChanges)
    }

    /// Something chosen needs Premium: the button turns to Premium's gold, with its sign (PDG, 2026-12-29).
    private var goldSaveButton: some View {
        Button(action: save) {
            HStack(spacing: 10) {
                ArdaneGlyph(size: 15)
                Text(saveTitle).font(.headline)
            }
            .foregroundStyle(Color.premiumGoldInk)
            // As high as the other one, whose style adds 7 points above and below.
            .frame(maxWidth: .infinity, minHeight: 64)
            .background(Color.premiumGold, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
    }

    /// This save opens the Premium page: a Premium setting is used, or there is no room left in the free plan.
    private var savesWithPremium: Bool { needsPremium || savedDesigns.isEmpty }

    private var saveTitle: String {
        let count = savedDesigns.count
        if savesWithPremium { return tr("Débloquer et enregistrer") }
        if !isNew { return tr("Enregistrer") }
        // Beyond the free limit, only the widgets without a lock.
        return count > 1 ? tr("Enregistrer les \(count) widgets") : tr("Enregistrer le widget")
    }

    // MARK: Undo and redo

    /// Keeps what the widgets were before a change. A slider being dragged or a name being typed
    /// counts as one change. Widgets that share their look get the change too.
    private func record(from old: [WidgetDesign], to new: [WidgetDesign]) {
        if let restored, restored == new {
            self.restored = nil
            return
        }
        if sharesLook && new.count > 1 && new.indices.contains(index) {
            let lead = new[index]
            let synced = new.map { $0.id == lead.id ? $0 : $0.withLook(of: lead) }
            if synced != new { designs = synced }
        }
        let now = Date()
        if now.timeIntervalSince(lastChange) > 0.6 {
            past.append(old)
            if past.count > 80 { past.removeFirst() }
        }
        lastChange = now
        future.removeAll()
        // A setting changed (not the size nor the widgets inside): the settings rise, the widget stays in view.
        if old.count == new.count, new.indices.contains(index), Self.sameStructure(old[index], new[index]) {
            raisePanel(true)
        }
        // Another change came after the note's: its « Annuler » would no longer take back what it says.
        if comboNote != nil { comboNote = nil }
    }

    private func undo() {
        guard let previous = past.popLast() else { return }
        future.append(designs)
        restore(previous)
    }

    private func redo() {
        guard let next = future.popLast() else { return }
        past.append(designs)
        restore(next)
    }

    private func restore(_ value: [WidgetDesign]) {
        Haptics.tap()
        // The next change is a new step, however soon it comes.
        lastChange = .distantPast
        withAnimation(.easeInOut(duration: 0.2)) { comboNote = nil }
        guard value != designs else { return }
        restored = value
        withAnimation(.easeInOut(duration: 0.2)) { designs = value }
        // A step may have had another number of widgets (several made together, or widgets inside).
        index = min(index, value.count - 1)
        showCurrent()
        // A widget inside that is gone (an addition undone): back to the list.
        if let open = partsPanel.partIndex, !design.editableParts.indices.contains(open) { partsPanel = .list }
    }

    // MARK: Widgets inside

    /// The widget being edited as the widgets inside it (one: the widget alone). Only this widget of a set.
    private var parts: [ComboPart] { design.editableParts }

    /// On the Lock Screen a widget stays alone: no « + », no touch zones, nothing to lay out.
    private var isLockScreen: Bool { family.isAccessory }

    /// The panel shown: the one asked for, while the widget it is about still exists (else the list).
    private var shownPanel: StudioPartsPanel {
        switch partsPanel {
        case .list:
            return .list
        case let .part(part):
            return parts.indices.contains(part) ? partsPanel : .list
        case .adding:
            return isLockScreen ? .list : .adding
        case let .replacing(part):
            return !isLockScreen && parts.indices.contains(part) ? partsPanel : .list
        }
    }

    /// The widgets that can join this one: its space's, or its catalog category's outside the spaces.
    private var partCandidates: [WidgetKind] {
        StudioPartRules.candidates(for: parts.first?.kind ?? design.kind)
    }

    /// « + » is offered: another widget of the space exists that isn't inside yet, and not on the Lock Screen.
    /// When the size is full it stays, saying why (`addLimit`) instead of acting in silence.
    private var canAddPart: Bool {
        guard !isLockScreen else { return false }
        let inside = Set(parts.map(\.kind))
        return partCandidates.contains { !inside.contains($0) }
    }

    /// Why nothing more fits at the size the widget has now (the size is the person's choice), or nil while there is room.
    private var addLimit: String? {
        isLockScreen ? nil : ComboEditing.limitReason(for: parts)
    }

    /// « N sur M »: what the widget holds out of what its size holds (1 in Petit, 2 in Moyen, 4 in Grand, as in Créer),
    /// at most the widgets the space has. 0 on the Lock Screen: no count.
    private var partsCapacity: Int {
        if isLockScreen { return 0 }
        return min(Composer.widgetLimit(for: ComboEditing.format(of: parts)), max(partCandidates.count, parts.count))
    }

    private var groupTitle: String {
        StudioPartRules.groupTitle(for: parts.first?.kind ?? design.kind)
    }

    /// « Petit · Fitness ».
    private func partSubtitle(_ part: ComboPart) -> String {
        let size = isLockScreen ? family.shortTitle : part.size.title
        return "\(size) · \(groupTitle)"
    }

    /// « Va bien avec »: three widgets of the space that can be added now, the free ones and the space's usual
    /// ones first.
    private var goesWellWith: [WidgetKind] {
        let current = parts
        let inside = Set(current.map(\.kind))
        let presets = StudioPartRules.presets(for: current.first?.kind ?? design.kind)
        let addable = partCandidates.filter { !inside.contains($0) && StudioPartRules.refusal(adding: $0, to: current) == nil }
        let ranked = addable.enumerated().sorted { a, b in
            let left = rank(a.element, presets: presets)
            let right = rank(b.element, presets: presets)
            return left == right ? a.offset < b.offset : left < right
        }
        return ranked.prefix(3).map(\.element)
    }

    private func rank(_ kind: WidgetKind, presets: [WidgetKind]) -> Int {
        var rank = presets.contains(kind) ? 0 : 1
        if kind.isPremium && !model.isPremium { rank += 2 }
        return rank
    }

    /// A combined widget: Petit, Moyen, Grand plan its widgets again.
    private var comboFormatAction: ((WidgetFormat) -> Void)? {
        guard design.isCombo else { return nil }
        return { format in changeComboFormat(format) }
    }

    /// A widget inside touched on the stage or in the list: its panel opens (a second touch on the stage closes it).
    private func openPart(_ part: Int) {
        let isOpen = chapter == .content && shownPanel == .part(part)
        withAnimation(.easeInOut(duration: 0.2)) {
            section = .content
            partsPanel = isOpen ? .list : .part(part)
            stagePart = isOpen ? nil : part
        }
    }

    /// The choice of a widget, in « Contenu »; « Fermer » goes back to the widget it was opened from, or the list.
    private func openPicker(_ panel: StudioPartsPanel) {
        alignPreview()
        var back = StudioPartsPanel.list
        if chapter == .content, let open = shownPanel.partIndex { back = .part(open) }
        withAnimation(.easeInOut(duration: 0.2)) {
            pickerBack = back
            section = .content
            partsPanel = panel
        }
    }

    private func closePicker() {
        withAnimation(.easeInOut(duration: 0.2)) { partsPanel = pickerBack }
    }

    private func closeNote() {
        withAnimation(.easeInOut(duration: 0.2)) { comboNote = nil }
    }

    /// A saved widget's size chips only preview another size; an edit of the widgets inside works on its real size,
    /// so the preview goes back to it first (else the stage would jump after the edit).
    private func alignPreview() {
        guard !isLockScreen else { return }
        let real = design.displayFormat.family
        if family != real { family = real }
    }

    /// « + » touched: the choice of a widget opens, or, when the size is full, the note says why and where to change it.
    private func requestAdd() {
        alignPreview()
        if let addLimit {
            Haptics.tap()
            withAnimation(.easeInOut(duration: 0.2)) { comboNote = StudioComboNote(text: addLimit, canUndo: false) }
        } else {
            openPicker(.adding)
        }
    }

    private func addPart(_ kind: WidgetKind) {
        alignPreview()
        apply(ComboEditing.adding(StudioPartRules.newPart(kind), to: parts), then: .list)
    }

    private func replacePart(_ part: Int, with kind: WidgetKind) {
        apply(ComboEditing.replacing(at: part, with: StudioPartRules.newPart(kind), in: parts), then: .part(part))
    }

    private func removePart(_ part: Int) {
        apply(ComboEditing.removing(at: part, from: parts), then: .list)
    }

    private func movePart(from: Int, to: Int) {
        apply(ComboEditing.moving(from: from, to: to, in: parts), then: .list)
    }

    /// A layout of « Disposition »: the same widgets, in another order or with another one on a whole row.
    private func applyPlan(_ plan: [ComboPart]) {
        let old = ComboEditing.format(of: parts)
        let shown = ComboEditing.inDisplayOrder(plan)
        let now = ComboEditing.format(of: shown)
        apply(.applied(ComboEditing.Outcome(parts: shown, format: now, resizedFrom: now == old ? nil : old)), then: .list)
    }

    /// Petit, Moyen or Grand chosen for a combined widget.
    private func changeComboFormat(_ format: WidgetFormat) {
        apply(StudioPartRules.resizing(parts, to: format), then: shownPanel, isChosenSize: true)
    }

    /// One edit of the widgets inside the widget being edited (never the other widgets of a set). Applied, it is
    /// a step of its own in the history (« Annuler » and the arrows take it back) and the size shown follows, with a
    /// note when the size changed. Refused, nothing changes and the note says why.
    private func apply(_ change: ComboEditing.Change, then panel: StudioPartsPanel, isChosenSize: Bool = false) {
        switch change {
        case let .refused(reason):
            withAnimation(.easeInOut(duration: 0.2)) { comboNote = StudioComboNote(text: reason, canUndo: false) }
        case let .applied(outcome):
            var after = designs
            after[index] = design.applying(outcome)
            guard after != designs else {
                withAnimation(.easeInOut(duration: 0.2)) { partsPanel = panel }
                return
            }
            past.append(designs)
            if past.count > 80 { past.removeFirst() }
            future.removeAll()
            // `record` skips it (already kept), and the next change is a new step however soon it comes.
            restored = after
            lastChange = .distantPast
            withAnimation(.easeInOut(duration: 0.25)) {
                designs = after
                partsPanel = panel
                comboNote = note(for: outcome, isChosenSize: isChosenSize)
            }
            showCurrent()
        }
    }

    /// The note when the size changed (a removal): « Repassé en Moyen… », and for a widget already saved, that
    /// it must be placed again. A size the person chose needs a word only for a saved widget.
    private func note(for outcome: ComboEditing.Outcome, isChosenSize: Bool) -> StudioComboNote? {
        guard outcome.resizedFrom != nil else { return nil }
        let placeAgain = tr("Déjà posé sur ton écran ? Il faudra le reposer à la nouvelle taille.")
        if isChosenSize {
            return isNew ? nil : StudioComboNote(text: placeAgain, canUndo: true)
        }
        let resized = StudioPartRules.resizeText(to: outcome.format, count: outcome.parts.count)
        return StudioComboNote(text: isNew ? resized : resized + " " + placeAgain, canUndo: true)
    }

    /// « Enregistrer le widget » in « Sur mon écran »: saved once it has closed (the widget flies from the stage).
    private func saveAfterPreview() {
        guard savesAfterPreview else { return }
        savesAfterPreview = false
        save()
    }

    // MARK: Actions

    private func save() {
        saveGuard.run { performSave() }
    }

    private func performSave() {
        // In the free plan, the new widgets within the limit (the Studio showed the others locked).
        let saved = savedDesigns
        if needsPremium || saved.isEmpty {
            // The paywall says what this save needs: the Premium settings used, or more room.
            paywall = needsPremium ? PaywallContext.designs(designs.filter(\.usesPremiumFeatures)) : PaywallContext.designLimit
            return
        }
        if isNew {
            model.install(designs: saved)
            // A widget made: a good moment (a rating may be asked once the Studio has closed).
            model.celebrate()
            // The new widgets glide into « Mes widgets » as the Studio closes.
            router.saveFlight = SaveFlight(designs: saved, source: previewFrame.rect)
            // The « Ajouter à l'écran d'accueil » guide after each of the first three saves, wherever the Studio was opened from.
            if model.settings.addGuideCount < 3 {
                model.updateSettings { $0.addGuideCount += 1 }
                router.lastSavedName = designs.count == 1 ? design.name : nil
                router.lastSavedID = designs.count == 1 ? design.id : nil
                router.showsAddGuideAfterEditor = true
            }
        } else {
            for design in designs { model.save(design) }
        }
        photos.kept.formUnion(saved.compactMap(\.photoName))
        Haptics.success()
        onClose()
    }

    /// A wallpaper of the collection behind the widget: its middle, square, kept like a photo of the person's own.
    private func importWallpaper(_ wallpaper: StoreWallpaper) {
        guard case let .photo(asset) = wallpaper.style, !isImportingPhoto else { return }
        isImportingPhoto = true
        let target = index
        Task {
            defer { isImportingPhoto = false }
            guard let name = await Task.detached(priority: .userInitiated, operation: { () -> String? in
                guard let picture = UIImage(named: asset)?.cgImage else { return nil }
                let side = min(picture.width, picture.height)
                let middle = CGRect(x: (picture.width - side) / 2, y: (picture.height - side) / 2, width: side, height: side)
                guard let square = picture.cropping(to: middle) else { return nil }
                return ImageStore.save(UIImage(cgImage: square))
            }).value else { return }
            photos.imported.append(name)
            if designs.indices.contains(target) { designs[target].background = .photo(name) }
        }
    }

    private func importPhoto(_ item: PhotosPickerItem?) {
        guard let item else { return }
        isImportingPhoto = true
        let target = index
        Task {
            defer {
                isImportingPhoto = false
                photoItem = nil
            }
            guard let data = try? await item.loadTransferable(type: Data.self),
                  // Decoding and writing the photo stay off the main actor.
                  let name = await Task.detached(priority: .userInitiated, operation: { () -> String? in
                      guard let image = SafeImage.decode(data, maxDimension: 1_800) else { return nil }
                      return ImageStore.save(image)
                  }).value else { return }
            photos.imported.append(name)
            if designs.indices.contains(target) { designs[target].background = .photo(name) }
        }
    }
}

/// One widget inside a combined widget, in the Studio's panel: its name, its data and its options.
struct ComboPartSettingsView: View {
    @Binding var design: WidgetDesign
    let index: Int

    private var part: Binding<WidgetDesign> {
        Binding(
            get: {
                let parts = design.options.parts
                return parts.indices.contains(index) ? design.design(for: parts[index]) : design
            },
            set: { updated in
                guard design.options.parts.indices.contains(index) else { return }
                design.options.parts[index].name = updated.name
                var options = updated.options
                options.parts = []
                design.options.parts[index].options = options
            }
        )
    }

    var body: some View {
        let shown = part.wrappedValue
        // In the panel of the widget open, under the stage that shows it ringed: its own name field (not the
        // whole widget's « widget-name »), its data and its options.
        VStack(alignment: .leading, spacing: 18) {
            EditorSection(title: tr("Nom")) {
                TextField(tr("Nom du widget"), text: part.name)
                    .textInputAutocapitalization(.sentences)
                    .submitLabel(.done)
                    .padding(12)
                    .background(.screenFill, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            if !shown.dataItems.isEmpty {
                WidgetDataSection(items: shown.dataItems)
            }
            KindOptionsSection(design: part)
        }
    }
}

private extension WidgetDesign {
    var photoName: String? {
        if case let .photo(name) = background { return name }
        return nil
    }
}

/// The wallpapers of the Store as backgrounds of the widget, by mood (PDG, 2026-12-20).
private struct StudioWallpaperPicker: View {
    let pick: (StoreWallpaper) -> Void
    @State private var category: WallpaperCategory = WallpaperCatalog.categories.first ?? .sea

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(tr("Fonds d'écran d'Ardane"))
                .font(.subheadline.weight(.semibold))
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(WallpaperCatalog.categories) { item in
                        FilterChip(title: item.title, symbol: item.symbol, isSelected: category == item) {
                            withAnimation(.snappy) { category = item }
                        }
                    }
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    ForEach(WallpaperCatalog.wallpapers(in: category)) { wallpaper in
                        Button {
                            Haptics.tap()
                            pick(wallpaper)
                        } label: {
                            WallpaperPreview(wallpaper: wallpaper)
                                .frame(width: 64)
                                .overlay(alignment: .topTrailing) {
                                    if wallpaper.isPremium { PremiumBadge(compact: true).padding(4) }
                                }
                        }
                        .buttonStyle(.pressable)
                        .accessibilityLabel(Text(wallpaper.spokenName))
                        .accessibilityIdentifier("studio-wallpaper-\(wallpaper.id)")
                    }
                }
            }
            .frame(height: 140)
        }
    }
}

enum BackgroundKind: Hashable {
    case theme, color, gradient, glass, photo

    init(_ style: BackgroundStyle) {
        switch style {
        case .theme: self = .theme
        case .color: self = .color
        case .gradient: self = .gradient
        case .glass: self = .glass
        case .photo: self = .photo
        }
    }
}

struct EditorSection<Content: View>: View {
    let title: String
    var detail: String?
    var isPremium = false
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(title)
                    .font(.headline)
                    .accessibilityAddTraits(.isHeader)
                if isPremium { PremiumBadge(compact: true) }
                Spacer()
                if let detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            content()
                .card(padding: 14)
        }
    }
}

struct ColorDot: View {
    let hex: String
    let isSelected: Bool
    var size: CGFloat = 30
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Circle()
                .fill(Color(hex: hex))
                .frame(width: size, height: size)
                .overlay { Circle().strokeBorder(Color.primary.opacity(0.1), lineWidth: 1) }
                .padding(3)
                .overlay {
                    Circle().strokeBorder(isSelected ? Color.accentColor : .clear, lineWidth: 2.5)
                }
                .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.pressable)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Watches the finger on the scroll view it sits in: pulled down by `distance` points while the content is at
/// its top, it calls `onPull` (once per gesture). In a sheet the content stays at its top while iOS moves the
/// sheet, so the content's position (`followSettings`) never sees that pull; the scroll view's own pan does.
private struct StudioPullDownWatcher: UIViewRepresentable {
    var distance: CGFloat = 64
    let onPull: () -> Void

    func makeUIView(context: Context) -> WatchView { WatchView() }

    func updateUIView(_ view: WatchView, context: Context) {
        view.distance = distance
        view.onPull = onPull
        view.attach()
    }

    final class WatchView: UIView {
        var distance: CGFloat = 64
        var onPull: () -> Void = {}
        private weak var scroll: UIScrollView?
        /// Where the finger was (in the window) when the content reached its top during this gesture.
        private var startY: CGFloat?
        private var pulled = false

        override init(frame: CGRect) {
            super.init(frame: frame)
            isUserInteractionEnabled = false
            isAccessibilityElement = false
        }

        required init?(coder: NSCoder) { nil }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            attach()
        }

        /// Off screen: no longer the target of the scroll view's pan (it may outlive this view).
        override func willMove(toWindow newWindow: UIWindow?) {
            super.willMove(toWindow: newWindow)
            guard newWindow == nil else { return }
            scroll?.panGestureRecognizer.removeTarget(self, action: #selector(pan(_:)))
            scroll = nil
        }

        /// Follows the pan of the nearest scroll view above it (a new one after a change of chapter or tool).
        func attach() {
            guard window != nil else { return }
            var candidate = superview
            while let view = candidate, !(view is UIScrollView) { candidate = view.superview }
            guard let found = candidate as? UIScrollView, found !== scroll else { return }
            scroll?.panGestureRecognizer.removeTarget(self, action: #selector(pan(_:)))
            scroll = found
            found.panGestureRecognizer.addTarget(self, action: #selector(pan(_:)))
        }

        @objc private func pan(_ gesture: UIPanGestureRecognizer) {
            guard let scroll else { return }
            if gesture.state == .began {
                startY = nil
                pulled = false
            }
            guard gesture.state == .began || gesture.state == .changed else {
                startY = nil
                return
            }
            // At its top or pulled past it (bounce): the pull counts from there; scrolled down, it starts over.
            guard scroll.contentOffset.y <= -scroll.adjustedContentInset.top + 0.5 else {
                startY = nil
                return
            }
            let y = gesture.location(in: nil).y
            guard let start = startY else {
                startY = y
                return
            }
            if !pulled && y - start > distance {
                pulled = true
                onPull()
            }
        }
    }
}

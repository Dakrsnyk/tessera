import AppIntents
import SwiftUI
import WidgetKit

/// Lays out a `Tile` for every widget size, with the design's theme, colors, font and Studio settings.
/// "Auto" keeps each widget's own arrangement; the other layouts rearrange the same content.
struct TileView: View {
    let tile: Tile
    let context: RenderContext
    /// How tall and how wide the style's font is, for the estimates below (Avenir's lines are taller than the system's).
    private let face: FaceSize

    init(tile: Tile, context: RenderContext) {
        // The parts the person hid are gone before anything is laid out.
        var shown = context.style.filtered(tile)
        // The lines of a money widget hold amounts: they are hidden too while the iPhone is locked.
        if shown.isSensitive {
            shown.rows = shown.rows.map { row in
                var copy = row
                copy.isSensitive = true
                return copy
            }
            shown.lockColumns = shown.lockColumns.map { row in
                var copy = row
                copy.isSensitive = true
                return copy
            }
        }
        self.tile = shown
        self.context = context
        self.face = FaceSize.of(context.style.customFont)
    }

    private var s: ResolvedStyle { context.style }
    private var sp: CGFloat { s.spacing }

    // Each layout behind AnyView: one view type holding all twelve layouts overflowed the stack (crash in the
    // Studio and the tests, run 626, 2026-11-27: generic metadata too deep, huge frames in -Onone).
    var body: some View {
        if let empty = tile.empty {
            WidgetMessage(symbol: empty.symbol, title: empty.title, message: context.isSmall ? nil : empty.message, style: s)
        } else if fillsHeight, context.isLarge, tile.rows.isEmpty, tile.buttons.isEmpty {
            AnyView(scheduleLayout)
        } else {
            layoutView
        }
    }

    /// The week's schedule, in every style: what the person reads is the grid, so the figure and the dates of the week
    /// share one short line under the title and the days take all the rest (PDG, 2026-12-31).
    private var scheduleLayout: some View {
        // The style's own size for its figures, never above 22 points.
        let size: CGFloat = min(18, 22 / max(0.1, CGFloat(s.options.valueScale)))
        return VStack(alignment: s.horizontalAlignment, spacing: 5 * min(1, sp)) {
            headerBlock
            if hasValue || tile.caption != nil {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    if hasValue { valueText(size) }
                    captionText(lines: 1, smallest: 0.6)
                }
            }
            detailText
            visual(compact: false)
                .chartHeight(120, fills: true)
                .frame(maxWidth: .infinity)
            if showsFootnote { footnoteText }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: s.alignment == .center ? .top : .topLeading)
    }

    private var layoutView: AnyView {
        switch effectiveLayout {
        case .auto:
            if context.isLarge { return AnyView(large) }
            if context.isMedium { return AnyView(medium) }
            return AnyView(small)
        case .vertical:
            // Medium: what stands beside the figure (its lines, its buttons, its chart) never fitted under it.
            if context.isMedium, !tile.rows.isEmpty || !tile.buttons.isEmpty || (hasVisual && !putsChartBeside) {
                return AnyView(completeMedium(linesFirst: false))
            }
            return putsChartBeside ? AnyView(verticalBesideChart) : AnyView(verticalStack)
        case .horizontal: return AnyView(horizontalLayout)
        case .minimal: return AnyView(besideLines(minimalLayout))
        case .centered: return AnyView(besideLines(centeredLayout))
        case .split: return AnyView(splitLayout)
        case .data: return AnyView(dataLayout)
        case .list: return context.isMedium ? AnyView(completeMedium(linesFirst: true)) : AnyView(listLayout)
        case .progress: return AnyView(progressLayout)
        // A ring under the title and the figure had 30 points left in a medium widget: beside them instead.
        case .graph: return context.isMedium && hasValue && drawsRing && tile.buttons.isEmpty ? AnyView(verticalBesideChart) : AnyView(graphLayout)
        case .cards: return AnyView(cardsLayout)
        }
    }

    /// The chosen layout, or the closest one that has what it needs (checked on every widget in each layout,
    /// 2026-11-26): a widget with buttons keeps them (a counter without « +1 » is useless), a widget of words (an AI
    /// summary, a note) is never left with its title alone, and two columns never squeeze a small widget.
    private var effectiveLayout: LayoutKind {
        let layout = closestLayout
        guard layout != .auto, !keepsEverything(layout) else { return layout }
        return context.isSmall && showsLinesOnly ? .list : .vertical
    }

    private var closestLayout: LayoutKind {
        let layout = LayoutKind.keepingLines(s.options.layout, isSmall: context.isSmall, isMedium: context.isMedium, hasRows: !tile.rows.isEmpty)
        let hasButtons = !tile.buttons.isEmpty
        switch layout {
        // One progress only: several lines (three companies) reduced to one bar read « 100 % » and meant nothing.
        case .progress: return (tile.visual.progressValue ?? (tile.rows.count == 1 ? tile.rows[0].progress : nil)) == nil ? .vertical : .progress
        // A bar alone (a set, a rest) makes no graph: half the widget stayed empty.
        case .graph:
            let drawable = (hasVisual && !isBarOnly) || !tile.rows.isEmpty
            return drawable && !(!context.isLarge && hasButtons) ? .graph : .vertical
        case .list: return tile.rows.isEmpty ? .vertical : .list
        // The seven days of a week in half the width: dates on two lines, names of one letter (2026-12-31).
        case .split: return context.isSmall || tile.visual.isSchedule || (tile.rows.isEmpty && !hasVisual) ? .vertical : .split
        case .data: return stats.count < 2 || tile.timer != nil || (context.isSmall && hasButtons) ? .vertical : .data
        case .cards: return !hasValue || tile.timer != nil || (!context.isLarge && hasButtons) ? .vertical : .cards
        case .centered, .minimal:
            guard hasValue, !tile.visual.isSchedule, context.isLarge || !hasButtons else { return .vertical }
            // The button of the title line (« Commencer ») has no place under a centered figure.
            return tile.headerButton == nil ? layout : .minimal
        case .horizontal: return context.isSmall && hasButtons ? .vertical : .horizontal
        default: return layout
        }
    }

    // MARK: Nothing lost (PDG, 2026-12-30: a style changes the look, every information of the widget stays)

    /// A small widget made of its lines (a checklist, the meals): its own arrangement shows them without the figure.
    private var showsLinesOnly: Bool { context.isSmall && tile.compactRows && !tile.rows.isEmpty }

    /// Whether this layout has a place for everything the widget shows by itself in this size: the caption, the detail,
    /// the lines, the chart, the buttons and the note. The ones that don't give way to the vertical one, which does.
    private func keepsEverything(_ layout: LayoutKind) -> Bool {
        let hasRows = !tile.rows.isEmpty
        let hasButtons = !tile.buttons.isEmpty
        let hasDetail = tile.detail != nil && s.showsDetails
        if context.isSmall {
            if showsLinesOnly { return layout == .list }
            if layout == .vertical { return true }
            if hasButtons || (layout == .cards && tile.headerButton != nil) { return false }
            // The second text beside the figure is never cut (« Prochaine révi… »).
            if layout == .data || layout == .cards, !detailFitsAsFigure(size: 17, width: layout == .cards ? 100 : 126) { return false }
            if hasRows {
                guard !hasVisual else { return false }
                switch layout {
                case .list: return true
                case .data: return linesFitAsFigures(.data)
                // Two cards with lines were taller than the widget (« Hôtel », « Vol »).
                default: return false
                }
            }
            switch layout {
            case .horizontal: return !hasVisual || tile.visual.progressValue != nil || tile.visual.seriesValues != nil
            case .data, .cards: return !hasVisual
            default: return true
            }
        }
        if context.isMedium {
            if layout == .vertical || layout == .list { return true }
            if tile.footnote != nil || hasButtons { return false }
            switch layout {
            case .minimal, .centered, .split: return linesFitInAColumn && columnHoldsItsTexts(layout)
            case .data: return linesFitAsFigures(.data) && !(hasDetail && tile.rows.count > 3) && detailFitsAsFigure(size: 20, width: 138)
            case .cards: return hasRows ? linesFitAsFigures(.cards) && mainCardHoldsItsTexts : !(hasVisual && hasDetail)
            case .horizontal: return !hasRows && !hasDetail && (!hasVisual || tile.visual.progressValue != nil || tile.visual.seriesValues != nil)
            default: return !hasRows && !hasDetail
            }
        }
        if layout == .vertical { return true }
        if fillsHeight && hasRows { return false }
        if [.minimal, .centered, .split].contains(layout), !linesFitInAColumn { return false }
        switch layout {
        case .data:
            // Two figures a row, then the detail, the chart, the buttons and the note.
            let rows = CGFloat((min(7, tile.rows.count) + 2) / 2)
            let used = headerCost + rows * (39 + 21 * sp) + detailCost + (hasVisual ? 60 + 8 * sp : 0) + buttonsCost + footnoteCost + 16 * sp
            return hasValue && ownLines <= 7 && used <= room && linesFitAsFigures(.data)
        case .progress: return !hasVisual || tile.visual.progressValue != nil
        case .horizontal: return !hasRows || horizontalUsed + ownLinesCost(compact: false) <= room
        case .graph:
            guard hasRows, hasVisual else { return true }
            let used = headerCost + valueCost(28) + captionCost(wordsLines(2)) + detailCost + buttonsCost + footnoteCost
                + ownLinesCost(compact: false) + (segmentsWithRows ? 30 : 76) + 36 * min(1, sp)
            return used <= room
        // A round chart above two rows of cards was smaller than its own percentage.
        case .cards: return ownLines <= 4 && !(drawsRing && ownLines > 2) && tile.footnote == nil && !hasButtons && linesFitAsFigures(.cards) && !(hasVisual && hasDetail && !hasRows)
        default: return true
        }
    }

    /// Without lines, Données and Cartes write the detail as a second figure, on one line.
    private func detailFitsAsFigure(size: CGFloat, width: CGFloat) -> Bool {
        guard tile.rows.isEmpty, s.showsDetails, let detail = tile.detail else { return true }
        let letter: CGFloat = size * 0.36 * CGFloat(s.options.valueScale)
        return Self.units(detail) * letter <= width
    }

    /// Half the width (Minimal, Focus, Deux colonnes) holds the names of the lines whole. Up to three lines have a second
    /// one for a long name of several words; more don't (« iShares Cor… »), nor do a medium widget's lines of two texts.
    private var linesFitInAColumn: Bool {
        let hasSecondText = s.showsDetails && tile.rows.contains { $0.detail != nil }
        let size: CGFloat = context.isLarge || hasSecondText ? 13 : 12
        let letter = CGFloat(s.options.textScale) * face.letter
        let nameSize: CGFloat = size * letter * 0.85
        let valueSize: CGFloat = (size - 1) * letter * 0.9
        let takesTwoLines = tile.rows.count <= 3 && (context.isLarge || !hasSecondText)
        return tile.rows.prefix(max(ownLines, 4)).allSatisfy { (row: TileRow) -> Bool in
            let mark: CGFloat = row.isDone != nil || row.symbol != nil ? 25 : (row.colorHex != nil ? 14 : 0)
            let value: CGFloat = Self.units(row.value ?? "") * valueSize
            let left: CGFloat = 124 - mark - value
            let second: CGFloat = hasSecondText ? Self.units(row.detail ?? "") * 10 * letter * 0.85 : 0
            guard second <= left else { return false }
            let name: CGFloat = Self.units(row.title) * nameSize
            guard takesTwoLines, name > left else { return name <= left }
            let longest: CGFloat = row.title.split(separator: " ").map { Self.units($0) * nameSize }.max() ?? 0
            return longest <= left && name <= left * 1.7
        }
    }

    /// Medium: the title, the figure, the caption and the detail are whole in the figure's column of Minimal, Focus and
    /// Deux colonnes (« Échéance : Lundi 11… », « Actifs 21 250 $ · Det… »).
    private func columnHoldsItsTexts(_ layout: LayoutKind) -> Bool {
        let width: CGFloat = columnWidth - (layout == .centered ? 8 : 0)
        let detail = s.showsDetails ? tile.detail : nil
        let caption: CGFloat = textCost(tile.caption, size: 12, width: width, most: 9)
        let second: CGFloat = textCost(detail, size: 11, width: width, most: 9)
        guard caption <= line(12) * (hasValue ? 2.1 : 4.1), second <= line(11) * 2.1 else { return false }
        let used: CGFloat = headerCost + figureHeight(20, width: width) + caption + second + (layout == .centered ? 26 : 16) * sp
        return used <= room
    }

    /// The title, the figure, the chart and the space of Horizontal above its lines.
    private var horizontalUsed: CGFloat {
        let figure: CGFloat = valueCost(context.isSmall ? 24 : (context.isLarge ? 38 : 30)) + captionCost(wordsLines(2)) + (context.isLarge ? detailCost : 0)
        let round: CGFloat = tile.visual.progressValue != nil ? 66 : 0
        let curve: CGFloat = hasVisual && tile.visual.seriesValues != nil ? 58 : 0
        return headerCost + 32 * sp + max(figure, round, curve) + buttonsCost + footnoteCost + (horizontalChart > 0 ? horizontalChart + 8 : 0)
    }

    /// The chart a large widget in Horizontal has under its figure (a progress or a curve is beside it).
    private var horizontalChart: CGFloat {
        guard context.isLarge, hasVisual, tile.visual.progressValue == nil, tile.visual.seriesValues == nil else { return 0 }
        return segmentsWithRows ? 14 : (tile.rows.isEmpty ? 110 : 80)
    }

    /// Medium cards: the caption on two lines and the detail on one or two, under the figure of the main card.
    private var mainCardHoldsItsTexts: Bool {
        let count = min(tile.rows.count, 4)
        let width = (count > 2 ? 141 : 277 / CGFloat(count + 1)) - 16 * sp
        let detail = s.showsDetails ? tile.detail : nil
        guard textCost(tile.caption, size: 12, width: width, most: 9) <= line(12) * 2.1, textCost(detail, size: 11, width: width, most: 9) <= line(11) * 2.1 else { return false }
        return figureHeight(17, width: width) + textCost(tile.caption, size: 12, width: width, most: 2) + textCost(detail, size: 11, width: width, most: 2)
            <= room - headerCost - 6 * sp - 16 * sp - 6
    }

    /// The lines as figures with their names (Données, Cartes): only when nothing of a line is lost (its button, its
    /// second text) and its name and its figure are wide enough to be read whole.
    private func linesFitAsFigures(_ layout: LayoutKind) -> Bool {
        let shown = Array(tile.rows.prefix(max(1, ownLines)))
        guard !shown.isEmpty else { return true }
        let count = shown.count
        let isCards = layout == .cards
        // The width of one figure, the size of its text, and the lines its name may take.
        let width: CGFloat
        let size: CGFloat
        if context.isSmall {
            width = 56
            size = 15
            if Self.units(tile.caption ?? "") * 5.5 * CGFloat(s.options.titleScale) * 0.7 > 126 { return false }
        } else if context.isMedium {
            let columns = count + 1 <= 4 ? count + 1 : 3
            width = isCards ? (count > 2 ? 48 : (277 / CGFloat(count + 1)) - 16) : (289 - 12 * CGFloat(columns - 1)) / CGFloat(columns)
            size = isCards ? (count > 2 ? 14 : 16) : 18
            // The caption is the name of the main figure, on one line.
            if !isCards, Self.units(tile.caption ?? "") * 5.5 * CGFloat(s.options.titleScale) * 0.7 > width { return false }
            // So is the main figure (« 180 co… »).
            let main: CGFloat = Self.units(tile.value) + Self.units(tile.unit ?? "") + (tile.unit == nil ? 0 : 1)
            let mainLetter: CGFloat = 22 * 0.36 * CGFloat(s.options.valueScale)
            if !isCards, main * mainLetter > width { return false }
            // A session's name in a narrow column was cut.
            if valueIsWords && !isCards && columns > 3 { return false }
        } else {
            width = isCards ? 125 : 140
            size = 18
        }
        return shown.allSatisfy { row in
            guard row.action == nil, let figure = row.value ?? row.progress.map({ Fmt.percent($0) }) ?? row.detail else { return false }
            if row.detail != nil, row.value != nil || row.progress != nil, s.showsDetails, !context.isSmall { return false }
            let name = Self.units(row.title) * 10 * 0.55 * CGFloat(s.options.titleScale)
            let number = Self.units(figure) * size * 0.6 * CGFloat(s.options.valueScale)
            return name * 0.8 <= width * (isCards && !context.isSmall && count <= 2 ? 1.6 : 1) && number * 0.55 <= width
        }
    }

    /// The lines the widget's own arrangement shows in this size: no style shows fewer.
    private var ownLines: Int {
        guard !tile.rows.isEmpty else { return 0 }
        if context.isSmall {
            if showsLinesOnly { return min(4, tile.rows.count) }
            return tile.buttons.isEmpty && !hasVisual ? min(2, tile.rows.count) : 0
        }
        // Counted with the widget's own font and margins, not the style's.
        let used: CGFloat
        let limit: Int
        if context.isMedium {
            limit = mediumRowLimit
            used = 21 + (tile.buttons.isEmpty ? 0 : buttonsCost + (hasVisual && isTimer ? 13 : 0))
        } else {
            limit = hasVisual ? 5 : 8
            used = 37 + (!hasValue ? 0 : (valueIsWords ? 34.5 * CGFloat(min(3, max(1, (tile.value.count + 11) / 12))) : 48))
                + (tile.caption == nil ? 0 : 15) + (tile.detail != nil && s.showsDetails ? 14 : 0)
                + (hasVisual ? (isSegments ? 24 : 96) : 0) + buttonsCost + footnoteCost
        }
        var left = (context.isLarge ? 296 : 118) - used
        var count = 0
        for row in tile.rows.prefix(limit) {
            let cost: CGFloat = 16 + (row.progress != nil ? 7 : 0) + (s.showsDetails && row.detail != nil ? 12 : 0) + (count == 0 ? 0 : 7)
            guard cost <= left else { break }
            left -= cost
            count += 1
        }
        return count
    }

    /// The lines that fit, and never fewer than the widget shows by itself.
    private func kept(_ limit: Int, compact: Bool, used: CGFloat) -> [TileRow] {
        let own = ownLines
        let fit = fitted(max(limit, own), compact: compact, used: used)
        return fit.count >= own ? fit : Array(tile.rows.prefix(own))
    }

    /// The height of the lines no style may drop.
    private func ownLinesCost(compact: Bool) -> CGFloat {
        let own = tile.rows.prefix(ownLines)
        return own.reduce(0) { $0 + rowCost($1, compact: compact) } + CGFloat(max(0, own.count - 1)) * (compact ? 5 : 7) * min(1, sp)
    }

    /// The width of a text in letters: a Japanese sign is almost as wide as two.
    private static func units<T: StringProtocol>(_ text: T) -> CGFloat {
        text.unicodeScalars.reduce(CGFloat(0)) { $0 + ($1.value >= 0x2E80 ? 1.7 : 1) }
    }

    /// The height a text takes in this width (estimated, never measured).
    private func textCost(_ text: String?, size: CGFloat, width: CGFloat, most: Int) -> CGFloat {
        guard let text, !text.isEmpty else { return 0 }
        let scaled = size * CGFloat(s.options.textScale)
        let lines = max(1, (Self.units(text) * scaled * face.letter * 1.04 / width).rounded(.up))
        return min(CGFloat(most), lines) * scaled * face.line
    }

    /// Whether a value made of words takes two lines at most at this size, none of its words cut.
    private func wordsHoldTwoLines(_ size: CGFloat, width: CGFloat) -> Bool {
        let line: CGFloat = size * CGFloat(s.options.valueScale) * 0.72 * face.line
        return figureHeight(size, width: width) <= line * 2.1
    }

    /// The height of the figure at this size in this width, word by word when it is made of words. Infinite when a word
    /// is wider than its column (« Full b… », 2026-12-30).
    private func figureHeight(_ size: CGFloat, width: CGFloat) -> CGFloat {
        guard hasValue else { return 0 }
        let points = size * CGFloat(s.options.valueScale) * (valueIsWords ? 0.72 : 1)
        if tile.timer != nil { return points * face.line }
        guard valueIsWords else {
            // A number is whole on its line, with its unit (« 17… », « 1 1… kcal »).
            var wide: CGFloat = Self.units(tile.value) * points * face.letter * 1.08
            if let unit = tile.unit {
                let unitSize: CGFloat = max(11, size * 0.38) * CGFloat(s.options.textScale)
                wide += Self.units(unit) * unitSize * face.letter * 1.15 + unitGap
            }
            return wide > width ? .infinity : points * face.line
        }
        let letter = points * face.letter * 1.15
        var lines: CGFloat = 1
        var x: CGFloat = 0
        for word in tile.value.split(separator: " ") {
            let wide = Self.units(word) * letter
            if wide > width { return .infinity }
            if x == 0 {
                x = wide
            } else if x + letter * 0.5 + wide <= width {
                x += letter * 0.5 + wide
            } else {
                lines += 1
                x = wide
            }
        }
        return lines > 3 ? .infinity : lines * points * face.line
    }

    /// The largest size, up to `largest`, at which the figure is whole in this room.
    private func figureSize(_ largest: CGFloat, width: CGFloat, height: CGFloat) -> CGFloat {
        var size = largest
        while size > 17, figureHeight(size, width: width) > height { size -= 1 }
        return size
    }

    private var isBarOnly: Bool {
        if case .bar = tile.visual { return true }
        return false
    }

    /// The person picked a chart: it is shown where the widget would otherwise show its lines.
    private var prefersChosenChart: Bool {
        s.options.chart != .auto && hasVisual && ChartKind.options(for: tile.visual.chartFamily).contains(s.options.chart)
    }

    /// Round charts need more room than a strip.
    private var chosenChartIsRound: Bool {
        prefersChosenChart && [.ring, .pie, .gauge].contains(s.options.chart)
    }

    // MARK: Pieces

    private var showsIcon: Bool { !s.options.isHidden("icon") && s.iconStyle != .none }

    @ViewBuilder private var header: some View {
        // A link (the Nutrition scanner) only where iOS allows links; an action (« Commencer » of « Séance du jour ») in every size.
        let button = tile.headerButton.flatMap { $0.action == .scanFood && !context.allowsLinks ? nil : $0 }
        if s.showsTitle || button != nil {
            HStack(spacing: 5) {
                if s.showsTitle {
                    if showsIcon && s.options.iconPosition == .leading {
                        StyledIcon(symbol: tile.symbol, style: s)
                    }
                    WLabel(text: tile.title, style: s)
                }
                Spacer(minLength: 0)
                if s.showsTitle && showsIcon && s.options.iconPosition == .trailing {
                    StyledIcon(symbol: tile.symbol, style: s)
                }
                if let button {
                    noted(button, TileActionButton(action: button.action, isEnabled: context.isInteractive) {
                        TileHeaderButtonLabel(button: button, style: s, iconOnly: context.isSmall || [.split, .minimal].contains(effectiveLayout))
                    })
                }
            }
        }
    }

    /// The icon above the title, when the person placed it on top.
    @ViewBuilder private var topIcon: some View {
        if s.showsTitle && showsIcon && s.options.iconPosition == .top {
            StyledIcon(symbol: tile.symbol, style: s, size: 15)
        }
    }

    /// Erased: it sits in every layout, its type was nested in each of them (stack overflow, run 626).
    private var headerBlock: AnyView {
        AnyView(VStack(alignment: s.horizontalAlignment, spacing: 4 * sp) {
            topIcon
            header
        })
    }

    private var valueColor: Color {
        switch tile.trend {
        case .some(true): s.positive
        case .some(false): s.negative
        case .none: s.numberColor
        }
    }

    /// The space between a figure and its unit: a hard or long shadow of the figure would otherwise cover the unit.
    private var unitGap: CGFloat {
        switch s.options.depth {
        case .hardShadow: 3 + max(2, CGFloat(s.options.shadowOffset))
        case .longShadow: 10
        case .strong, .floating: 5
        default: 3
        }
    }

    /// Lines for the caption of a widget of words only (an AI sentence has no figure): the sentence takes the room.
    private func wordsLines(_ normal: Int) -> Int {
        hasValue ? normal : (context.isSmall ? 5 : (context.isLarge ? 8 : 3))
    }

    /// Notes for the tests what is about to be drawn (nothing in Release).
    private func noted<Content: View>(_ part: TileProbe.Part, _ content: Content) -> Content {
        TileProbe.note(part)
        return content
    }

    private func noted<Content: View>(_ button: TileButton, _ content: Content) -> Content {
        TileProbe.note(buttons: [button])
        return content
    }

    private func noted<Content: View>(_ rows: [TileRow], _ content: Content) -> Content {
        TileProbe.note(rows.map(\.id), caption: nil)
        return content
    }

    private func valueText(_ size: CGFloat, showsUnit: Bool = true, wordLines: Int = 3) -> some View {
        TileProbe.note(.value)
        return Group {
            if let timer = tile.timer {
                Text(timerInterval: timer, countsDown: true)
                    .font(s.number(size))
                    .foregroundStyle(valueColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .multilineTextAlignment(s.textAlignment)
            } else {
                // Words rather than a figure (a revision card, a session's name): up to three lines a little smaller,
                // not one line cut after two letters (« Ce »).
                let isWords = valueIsWords
                HStack(alignment: .firstTextBaseline, spacing: unitGap) {
                    Text(tile.value)
                        .font(s.number(isWords ? size * 0.72 : size))
                        .foregroundStyle(valueColor)
                        .lineLimit(isWords ? wordLines : 1)
                        .minimumScaleFactor(isWords ? 0.7 : 0.45)
                    if showsUnit, let unit = tile.unit {
                        Text(unit)
                            .font(s.text(max(11, size * 0.38), .medium))
                            .foregroundStyle(s.secondary)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }
            }
        }
        .styleDepth(s)
        .widgetAccentable()
        .privacySensitive(tile.isSensitive)
        .marksElement(.text)
    }

    @ViewBuilder private func captionText(lines: Int, smallest: CGFloat = 0.7) -> some View {
        if let caption = tile.caption {
            noted(.caption, Text(caption))
                .font(s.text(12))
                .foregroundStyle(s.secondary)
                .lineLimit(lines)
                .minimumScaleFactor(smallest)
                .multilineTextAlignment(s.textAlignment)
                // The sign already says it: VoiceOver doesn't read the arrow's name before the figure.
                .accessibilityLabel(Text(caption.replacingOccurrences(of: "▲ ", with: "").replacingOccurrences(of: "▼ ", with: "")))
                .privacySensitive(tile.isSensitive)
                .marksElement(.text)
        }
    }

    @ViewBuilder private var detailText: some View {
        if let detail = tile.detail, s.showsDetails {
            noted(.detail, Text(detail))
                .font(s.text(11, .medium))
                .foregroundStyle(s.secondary)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
                .privacySensitive(tile.isSensitive)
                .marksElement(.text)
        }
    }

    @ViewBuilder private var footnoteText: some View {
        if let footnote = tile.footnote {
            noted(.footnote, Text(footnote))
                .font(s.text(9))
                .foregroundStyle(s.secondary.opacity(0.8))
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
    }

    /// The note at the bottom, in medium and large, as the widget shows it by itself.
    private var showsFootnote: Bool {
        !context.isSmall
    }

    private var isRing: Bool {
        if case .ring = tile.visual { return true }
        return false
    }

    private var isSegments: Bool {
        if case .segments = tile.visual { return true }
        return false
    }

    private var isTimer: Bool {
        if case .timer = tile.visual { return true }
        return false
    }

    /// The week's schedule fills the height the widget leaves (no empty half below it); the other charts keep their own.
    private var fillsHeight: Bool { tile.visual.isSchedule }

    /// A month of dots or a habits × days grid: drawn in the height left (a strip of 30 points made them specks).
    private var growsInRoom: Bool {
        switch tile.visual {
        case .month, .grid, .week: true
        default: false
        }
    }

    /// A chart only where it can be read: in a small widget, a jagged curve without a single label says nothing, and a
    /// part bar whose lines are shown instead has them as its legend (PDG, 2026-11-27). It is simply not drawn.
    private var hasVisual: Bool {
        switch tile.visual {
        case .none: return false
        case let .line(values): return !(context.isSmall && Self.isJagged(values))
        case .segments: return !(context.isSmall && !tile.rows.isEmpty)
        default: return true
        }
    }

    /// More than half of the points turn around: a saw tooth.
    private static func isJagged(_ values: [Double]) -> Bool {
        guard values.count >= 6 else { return false }
        var turns = 0
        for index in 1..<(values.count - 1) where (values[index] - values[index - 1]) * (values[index + 1] - values[index]) < 0 {
            turns += 1
        }
        return turns * 2 > values.count - 2
    }

    /// The parts bar of a widget that also has its lines (Macros): the lines are its legend, with the amounts.
    private var segmentsWithRows: Bool {
        isSegments && !tile.rows.isEmpty && !drawsOtherParts
    }

    private var valueIsWords: Bool {
        tile.value.count > 6 && tile.value.contains(" ") && !(tile.value.first?.isNumber ?? false)
    }

    // MARK: Room (estimates fixed by size, never measured: ViewThatFits and measuring froze the app)

    /// The height a widget really holds below its insets, by size (smallest usual iPhone, so nothing is cut there).
    private var room: CGFloat {
        // The margins follow the density and the inner panel (`WidgetCanvas.framed`).
        let margin = s.padding(for: context.isLarge) + (s.isPanel ? 2 : 0)
        return (context.isLarge ? 332 : 150) - 2 * margin
    }

    /// The height of a line of text of this size in the style's font and text size.
    private func line(_ size: CGFloat) -> CGFloat { size * CGFloat(s.options.textScale) * face.line }

    private var headerCost: CGFloat {
        // « Scanner » and « Commencer » are taller than the title.
        (tile.headerButton != nil && !context.isSmall ? 24 : (s.showsTitle || tile.headerButton != nil ? 17 : 0)) + (s.showsTitle && showsIcon && s.options.iconPosition == .top ? 19 : 0)
    }

    private func valueCost(_ size: CGFloat) -> CGFloat {
        guard hasValue else { return 0 }
        return size * max(1, CGFloat(s.options.valueScale)) * (valueIsWords ? 0.72 * 1.2 * CGFloat(min(3, max(1, (tile.value.count + 11) / 12))) : 1.2) * face.line / 1.2
    }

    private func captionCost(_ lines: Int) -> CGFloat {
        guard let caption = tile.caption else { return 0 }
        let perLine = context.isLarge ? 48 : (context.isSmall ? 20 : 24)
        return CGFloat(min(lines, max(1, (caption.count + perLine - 1) / perLine))) * max(15, line(12))
    }

    private var detailCost: CGFloat {
        guard let detail = tile.detail, s.showsDetails else { return 0 }
        return (detail.count > 28 ? 2 : 1) * max(14, line(11))
    }

    private var footnoteCost: CGFloat { showsFootnote && tile.footnote != nil ? 24 : 0 }
    private var buttonsCost: CGFloat { tile.buttons.isEmpty ? 0 : 38 }

    private func rowCost(_ row: TileRow, compact: Bool) -> CGFloat {
        max(compact ? 15 : 16, line(compact ? 12 : 13))
            + (row.progress != nil ? (compact ? 6 : 7) : 0)
            + (!compact && s.showsDetails && row.detail != nil ? 12 : 0)
    }

    /// The first `limit` lines that fit in what is left under `used` points of the widget: never a line cut at the bottom.
    private func fitted(_ limit: Int, compact: Bool, used: CGFloat) -> [TileRow] {
        let gap = (compact ? 5 : 7) * min(1, sp)
        var left = room - used
        var result: [TileRow] = []
        for row in tile.rows.prefix(max(0, limit)) {
            let cost = rowCost(row, compact: compact) + (result.isEmpty ? 0 : gap)
            guard cost <= left else { break }
            left -= cost
            result.append(row)
        }
        return result
    }

    /// The height of a small chart in a widget that gives it a strip: the days under bars, the names under parts.
    private func stripHeight(_ standard: CGFloat) -> CGFloat {
        if chosenChartIsRound { return 64 }
        // Two bars with their names: under 46 points they covered the caption (« Valeur nette »).
        if drawsComparison { return 46 }
        if isRing { return 44 }
        if isSegments { return 36 }
        if case let .bars(_, labels, _) = tile.visual, !labels.isEmpty { return max(standard, 38) }
        return standard
    }

    private var drawsComparison: Bool { prefersChosenChart && s.options.chart == .comparison }

    /// A small widget: the strip of its chart, a round one no taller than what the title, the figure and the caption
    /// leave (64 points pushed the title over the edge of the widget, seen on the captures of 2026-12-29).
    private func smallChartHeight(_ standard: CGFloat, used: CGFloat) -> CGFloat {
        let height = stripHeight(standard)
        return chosenChartIsRound || isRing ? min(height, max(30, room - used)) : height
    }

    private var hasValue: Bool {
        !tile.value.isEmpty || tile.timer != nil
    }

    /// How far along the widget is, from its ring, its bar or its first line with a progress.
    private var progressFraction: Double? {
        tile.visual.progressValue ?? tile.rows.first(where: { $0.progress != nil })?.progress
    }

    private func rows(_ limit: Int) -> [TileRow] {
        Array(tile.rows.prefix(max(0, limit + s.rowDelta)))
    }

    private func visual(compact: Bool, namedByRows: Bool = false, legendLines: Int? = nil) -> some View {
        // The values written on a chart (end value, change, bar values) are amounts on money widgets.
        TileProbe.note(.chart)
        return TileVisualView(visual: tile.visual, context: context, compact: compact, ringHex: tile.ringHex,
                              // A large widget's lines name the parts whatever the chart: its legend covered them.
                              namedByRows: namedByRows || (context.isLarge && isSegments && !tile.rows.isEmpty), legendLines: legendLines,
                              weekMarks: tile.weekMarks)
            .frame(idealHeight: TileProbe.chartHeight)
            .privacySensitive(tile.isSensitive)
            .styleDepth(s)
            .marksElement(.chart)
    }

    /// A card inside the widget, with the shape and depth of the style.
    private func card<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .padding(8 * sp)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(s.panel, in: RoundedRectangle(cornerRadius: s.blockRadius(12), style: .continuous))
            .styleDepth(s)
            .marksElement(.surface)
    }

    @ViewBuilder private func buttonsRow(_ limit: Int) -> some View {
        if !tile.buttons.isEmpty {
            TileButtonsRow(buttons: Array(tile.buttons.prefix(limit)), context: context)
        }
    }

    // MARK: Auto: small

    @ViewBuilder private var small: some View {
        if isRing, case let .ring(progress) = tile.visual, s.options.chart == .auto {
            VStack(spacing: 6 * sp) {
                headerBlock
                Spacer(minLength: 0)
                ZStack {
                    noted(.chart, RingView(progress: progress, lineWidth: 9 * CGFloat(s.options.chartThickness), color: s.chartColor(default: tile.ringHex), track: s.options.chartFill ? s.track : .clear))
                        .styleDepth(s)
                    VStack(spacing: 0) {
                        valueText(24, showsUnit: false)
                        if let unit = tile.unit, tile.timer == nil {
                            Text(unit).font(s.text(10, .medium)).foregroundStyle(s.secondary).lineLimit(1)
                        }
                    }
                    .padding(.horizontal, 14)
                }
                .frame(width: 88, height: 88)
                .marksElement(.chart)
                if let caption = tile.caption {
                    noted(.caption, Text(caption))
                        .font(s.text(11))
                        .foregroundStyle(s.secondary)
                        .lineLimit(2)
                        .privacySensitive(tile.isSensitive)
                        .minimumScaleFactor(0.85)
                        .multilineTextAlignment(.center)
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if tile.compactRows && !tile.rows.isEmpty && !prefersChosenChart {
            VStack(alignment: .leading, spacing: 6 * sp) {
                headerBlock
                TileRowsView(rows: fitted(4 + s.rowDelta, compact: true, used: headerCost + 6 * sp), context: context, compact: true)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else if !tile.rows.isEmpty && tile.buttons.isEmpty && !hasVisual {
            // The figure under the title, then its first lines in the room left (« Bras », then the session's
            // exercises), not a figure at the bottom under an empty middle (PDG, 2026-11-27).
            VStack(alignment: .leading, spacing: 3 * sp) {
                headerBlock
                if hasValue { valueText(tile.value.count > 7 ? 22 : 28) }
                captionText(lines: 1, smallest: 0.6)
                TileRowsView(rows: fitted(2 + s.rowDelta, compact: true,
                                          used: headerCost + valueCost(tile.value.count > 7 ? 22 : 28) + captionCost(1) + 13 * sp + 4),
                             context: context, compact: true)
                    .padding(.top, 4)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            VStack(alignment: s.horizontalAlignment, spacing: 3 * sp) {
                headerBlock
                Spacer(minLength: 2)
                if hasValue {
                    valueText(tile.value.count > 7 ? 26 : 34)
                }
                captionText(lines: hasValue ? (tile.buttons.isEmpty && !hasVisual ? 3 : 2) : 5)
                if !tile.buttons.isEmpty {
                    TileButtonsRow(buttons: Array(tile.buttons.prefix(2)), context: context)
                        .padding(.top, 6)
                } else if hasVisual {
                    visual(compact: true)
                        .frame(height: smallChartHeight(26, used: headerCost + valueCost(tile.value.count > 7 ? 26 : 34)
                                                            + captionCost(hasValue ? 2 : 5) + 8 + 12 * sp))
                        .padding(.top, 6)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: s.alignment == .center ? .center : .bottomLeading)
        }
    }

    // MARK: Auto: medium

    private var medium: some View {
        VStack(alignment: .leading, spacing: 4 * sp) {
            headerBlock
            mediumBody
        }
    }

    private var mediumBody: some View {
        HStack(alignment: .top, spacing: 14 * sp) {
            VStack(alignment: .leading, spacing: 3 * sp) {
                Spacer(minLength: 2)
                if !hasValue {
                    captionText(lines: 5)
                } else {
                    valueText(tile.value.count > 8 ? 28 : 36)
                    captionText(lines: 2)
                }
                detailText
                footnoteText
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)

            mediumPanel
                .frame(width: tile.rows.isEmpty ? 168 : 184)
                .frame(maxHeight: .infinity)
        }
    }

    private var mediumRowLimit: Int {
        if !tile.buttons.isEmpty { return 2 }
        return tile.rows.contains { $0.detail != nil && $0.progress != nil } ? 3 : 4
    }

    /// Type-erased on purpose (2026-11-25): its type is not part of the widget's own type. The free version 572 crashed
    /// on the Store and in Créer with a stack overflow of the main thread (1 MB) while the Swift runtime built the type
    /// of this view: one more level of condition here (the rest bar above the buttons of « Prochaine série ») was one
    /// too many under the 800 frames of a page of widgets. Do not turn it back into `some View`.
    private var mediumPanel: AnyView {
        if prefersChosenChart && tile.buttons.isEmpty {
            return AnyView(visual(compact: false))
        }
        if !tile.rows.isEmpty {
            return AnyView(MediumRowsPanel(
                // As many lines as the panel holds under its title and above its buttons (and its rest bar), none cut.
                rows: fitted(mediumRowLimit + s.rowDelta, compact: false,
                             used: headerCost + 4 * sp + (tile.buttons.isEmpty ? 0 : buttonsCost + (hasVisual && isTimer ? 13 : 0))),
                buttons: Array(tile.buttons.prefix(2)), context: context,
                // The rest of « Prochaine série » stays visible above its buttons, as a thin line.
                rest: hasVisual && isTimer && !tile.buttons.isEmpty ? AnyView(visual(compact: true)) : nil
            ))
        }
        if !tile.buttons.isEmpty {
            return AnyView(VStack(spacing: 8) {
                Spacer(minLength: 0)
                if hasVisual {
                    // The rest bar is a thin line: it doesn't take the height of a chart, so the bar and
                    // the buttons of « Prochaine série » and « Repos » fit the smallest medium widget.
                    visual(compact: true)
                        .frame(height: isTimer ? 10 : 44)
                }
                TileButtonsColumn(buttons: Array(tile.buttons.prefix(3)), context: context)
            })
        }
        if hasVisual {
            return AnyView(visual(compact: false))
        }
        return AnyView(Color.clear)
    }

    // MARK: Auto: large

    private var large: some View {
        VStack(alignment: .leading, spacing: 10 * sp) {
            headerBlock
            VStack(alignment: .leading, spacing: 3 * sp) {
                if hasValue {
                    valueText(40)
                }
                captionText(lines: hasValue ? 3 : 6)
                detailText
            }
            if hasVisual {
                visual(compact: segmentsWithRows, namedByRows: segmentsWithRows)
                    .chartHeight(tile.rows.isEmpty ? 150 : (segmentsWithRows ? 14 : 86), fills: fillsHeight || tile.rows.isEmpty)
                    .clipped()
            }
            if !tile.rows.isEmpty {
                // What the chart, the figure and the buttons leave, in whole lines.
                let chartCost: CGFloat = hasVisual ? (segmentsWithRows ? 14 : 86) + 10 * sp : 0
                TileRowsView(rows: fitted((hasVisual ? 5 : 8) + s.rowDelta, compact: false,
                                          used: headerCost + 10 * sp + valueCost(40) + captionCost(hasValue ? 3 : 6) + detailCost + 10 * sp
                                              + chartCost + buttonsCost + footnoteCost),
                             context: context, compact: false)
            }
            Spacer(minLength: 0)
            if !tile.buttons.isEmpty {
                TileButtonsRow(buttons: Array(tile.buttons.prefix(3)), context: context)
            }
            footnoteText
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Vertical: title, value, then the chart below

    /// Medium, everything the widget shows by itself: the title, then the figure, its caption, its detail and its note in
    /// one column, its lines (or its buttons, or its chart) in the other. The chart of a widget that has lines is added
    /// where a strip is free (its own arrangement shows the lines alone). « Liste » has its lines first.
    /// Fixed by size, never measured (Build 354).
    private func completeMedium(linesFirst: Bool) -> some View {
        let gap: CGFloat = 14 * min(1, sp)
        // Long names with long amounts (« Développé couché · 4 × 10 · 35 kg ») keep the width of the widget's own panel.
        let hasLongLines = tile.rows.prefix(4).contains { Self.units($0.title) + Self.units($0.value ?? "") > 20 }
        let side: CGFloat = hasLongLines ? 184 : 164
        let width = 289 - side - gap
        let height = room - headerCost - 4
        let withTimer = hasVisual && isTimer && !tile.buttons.isEmpty
        let above = headerCost + 4 + (tile.buttons.isEmpty ? 0 : buttonsCost + (withTimer ? 13 : 0))
        // Lines a size smaller when the style's font or margins don't leave the room for the full ones.
        let compact = !(s.showsDetails && tile.rows.contains { $0.detail != nil }) && fitted(ownLines, compact: false, used: above).count < ownLines
        let lines = kept(mediumRowLimit + max(0, s.rowDelta), compact: compact, used: above)
        let words = textCost(tile.caption, size: 12, width: width, most: hasValue ? 2 : 5)
            + textCost(s.showsDetails ? tile.detail : nil, size: 11, width: width, most: 2)
            + textCost(tile.footnote, size: 9, width: width, most: 2) + 9
        let size = figureSize(30, width: width, height: max(18, height - words))
        let left = height - words - figureHeight(size, width: width)
        // When they fit, the texts keep their size and their two lines: the empty space shrank the note.
        let keepsSize = left >= 0
        let linesHeight = lines.reduce(CGFloat(0)) { $0 + rowCost($1, compact: compact) + 7 }
        let canStrip = !lines.isEmpty && tile.buttons.isEmpty
        let under = canStrip ? stripUnder(left) : nil
        let underLines = canStrip && under == nil ? stripUnder(height - linesHeight) : nil
        let figure = VStack(alignment: s.horizontalAlignment, spacing: 3) {
            if hasValue { valueText(size).layoutPriority(1) }
            captionText(lines: hasValue ? 2 : 5).fixedSize(horizontal: false, vertical: keepsSize)
            detailText.fixedSize(horizontal: false, vertical: keepsSize)
            if let under {
                Spacer(minLength: 0)
                under
            }
            footnoteText.fixedSize(horizontal: false, vertical: keepsSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: s.alignment == .center ? .top : .topLeading)
        let panel = completePanel(lines, compact: compact, strip: underLines, withTimer: withTimer)
            .frame(width: side)
            .frame(maxHeight: .infinity)
        return VStack(alignment: s.horizontalAlignment, spacing: 4) {
            headerBlock
            HStack(alignment: .top, spacing: gap) {
                if linesFirst { panel }
                figure
                if !linesFirst { panel }
            }
        }
    }

    /// Erased, as `mediumPanel`.
    private func completePanel(_ lines: [TileRow], compact: Bool, strip: AnyView?, withTimer: Bool) -> AnyView {
        guard !lines.isEmpty else { return mediumPanel }
        guard let strip else {
            return AnyView(MediumRowsPanel(rows: lines, buttons: Array(tile.buttons.prefix(2)), context: context, compact: compact,
                                           rest: withTimer ? AnyView(visual(compact: true)) : nil))
        }
        return AnyView(VStack(alignment: .leading, spacing: 0) {
            TileRowsView(rows: lines, context: context, compact: compact)
            Spacer(minLength: 0)
            strip
        })
    }

    /// The chart of a widget that shows its lines, as a strip in the height left; nil when it can't be read there.
    private func stripUnder(_ left: CGFloat) -> AnyView? {
        guard hasVisual, !fillsHeight, !isTimer else { return nil }
        let needed: CGFloat
        switch tile.visual {
        case .grid, .month, .sun, .symbol: return nil
        case .segments: needed = segmentsWithRows ? 14 : 46
        case .bar: needed = drawsComparison ? 46 : (chosenChartIsRound ? 34 : 14)
        case .ring: needed = 34
        default: needed = drawsComparison ? 46 : 34
        }
        guard left >= needed + 4 else { return nil }
        return AnyView(visual(compact: true, namedByRows: segmentsWithRows).frame(height: min(left - 4, max(needed, 40))))
    }

    /// Medium, with a chart: it goes beside the figure. In the strip of 42 points
    /// under it, « 43 % » was wider than the hole of the ring, and the bar and its legend (74 points) covered the caption.
    /// For « Carte Noire » alone at first (2026-12-22), for every style since the 2026-12-29: the « progress » styles too,
    /// sent to this layout when the widget has lines (those never fitted under a chart in a medium widget).
    /// The curves and the bars too: the title, the figure, two captions and a strip are taller than a medium widget, whose
    /// title went over the edge. Only the week's schedule and a timer's thin line stay under the figure.
    private var putsChartBeside: Bool {
        context.isMedium && hasValue && hasVisual && tile.buttons.isEmpty && !fillsHeight && !isTimer
    }

    /// A round chart is what the widget draws for a progress: its own ring, or the ring, pie or gauge picked.
    private var drawsRing: Bool {
        guard tile.visual.progressValue != nil else { return false }
        return [.ring, .pie, .gauge].contains(s.options.chart) || (isRing && !prefersChosenChart)
    }

    /// A round chart or bars for the parts, not their bar with its names under it.
    private var drawsOtherParts: Bool { [.ring, .pie, .bars].contains(s.options.chart) }

    /// « Cours de 14:05 · Yahoo Finance · CoinGecko · Sans prix : compté au prix payé » takes two lines on the smallest
    /// iPhone. Estimated, never measured; a Japanese sign is as wide as two letters.
    private var noteTakesTwoLines: Bool {
        guard showsFootnote, let note = tile.footnote else { return false }
        return note.unicodeScalars.reduce(0) { $0 + ($1.value >= 0x2E80 ? 2 : 1) } > 60
    }

    /// Medium: the title over the whole width (with the scanner's button), then the figure and its captions on the left,
    /// the chart on the right with the height left (77 points at least, on the smallest iPhone), and the note under both
    /// (the time of the prices of « Placements », « pas un conseil financier » of « Répartition »).
    private var verticalBesideChart: some View {
        let width: CGFloat = drawsRing ? 183 : 137
        let words = textCost(tile.caption, size: 12, width: width, most: noteTakesTwoLines ? 1 : 2)
            + textCost(s.showsDetails ? tile.detail : nil, size: 11, width: width, most: 2) + 6 * sp
        let height = room - headerCost - 4 * sp - words - (tile.footnote == nil ? 0 : (noteTakesTwoLines ? 26 : 15))
        return VStack(alignment: s.horizontalAlignment, spacing: 4 * sp) {
            headerBlock
            HStack(alignment: .top, spacing: 14 * sp) {
                VStack(alignment: s.horizontalAlignment, spacing: 3 * sp) {
                    valueText(figureSize(tile.value.count > 7 ? 27 : 34, width: width, height: height))
                    // The words first: on the smallest iPhone the figure gets smaller, never « until August 20, 2027 » cut.
                    // Above a note of two lines, one line: « +1 234 567 $US (+250,0 %) » smaller, not on two lines nor cut.
                    captionText(lines: noteTakesTwoLines ? 1 : 2, smallest: noteTakesTwoLines ? 0.7 : 0.85).layoutPriority(1)
                    detailText.layoutPriority(1)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: s.alignment == .center ? .top : .topLeading)
                besideChart
            }
            if showsFootnote { footnoteText }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: s.alignment == .center ? .top : .topLeading)
    }

    /// Erased, as `mediumPanel`: its type is not nested in the widget's.
    private var besideChart: AnyView {
        if drawsRing {
            // Wide enough for « 100 % » inside the ring: 92 points less its line on both sides.
            return AnyView(visual(compact: false).frame(width: 92).frame(maxHeight: .infinity))
        }
        // The names of the parts and their shares beside a round chart: half the width cut them after three letters.
        if isSegments && [.ring, .pie].contains(s.options.chart) {
            return AnyView(visual(compact: false).frame(width: 160).frame(maxHeight: .infinity))
        }
        // Seven squares a line take 112 points: the habits' names get what is left.
        if case .grid = tile.visual { return AnyView(visual(compact: false).frame(width: 184).frame(maxHeight: .infinity)) }
        if !isSegments || drawsOtherParts { return AnyView(visual(compact: false).frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)) }
        // The bar starts at the height of the figure, not of its line's top; at the top when a long note needs the room.
        // `minHeight: 0`: the blank under the legend (8 points of spacing) never pushes the note out of the widget.
        // Half the width: a long name (« iShares Core Equity ») gets a little smaller before it is cut.
        // Above a note, a bar made thicker (Studio: up to 2.5 times) leaves room for two names, not three.
        // For « Répartition » and « Placements » only, their note hidden or not: the other widgets keep their legend.
        let isThickAboveNote = tile.footnote != nil && s.options.chartThickness > 1.1
        let names: Int? = LivePrices.follows(context.design.kind) ? (isThickAboveNote ? 2 : 3) : nil
        return AnyView(visual(compact: false, legendLines: names).minimumScaleFactor(0.8).padding(.top, noteTakesTwoLines ? 0 : 6)
            .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity, alignment: .top))
    }

    private var verticalStack: some View {
        let gap = 5 * min(1, sp)
        let width: CGFloat = context.isSmall ? 126 : (context.isLarge ? 293 : 289)
        let largest: CGFloat = (context.isSmall ? 30 : (context.isLarge ? 46 : 34)) * (tile.value.count > 7 ? 0.8 : 1)
        // A small widget keeps its lines under one line of caption, as it does by itself.
        let captionLines = wordsLines(context.isSmall ? (ownLines > 0 ? 1 : 2) : 3)
        let showsChart = hasVisual && (tile.buttons.isEmpty || !context.isSmall)
        // A parts bar whose lines are under it is named by them (with their amounts), as a thin bar.
        let named = segmentsWithRows && showsChart
        let fixed = headerCost + captionCost(captionLines) + (context.isSmall ? 0 : detailCost + footnoteCost) + buttonsCost
            + ownLinesCost(compact: !context.isLarge) + gap * 6
        // The chart gives height to the widget's own lines, then the figure does.
        let smallUsed = headerCost + valueCost(largest) + captionCost(captionLines) + 4 * gap
        let standard: CGFloat = context.isSmall ? smallChartHeight(30, used: smallUsed) : (context.isLarge ? (tile.rows.isEmpty ? 120 : 80) : 42)
        // Under these heights a chart covers the caption or can't be read.
        let least: CGFloat = context.isLarge ? 48 : (drawsComparison ? 46 : (context.isSmall && !isRing && !chosenChartIsRound ? 36 : 28))
        let chartHeight: CGFloat = !showsChart ? 0 : (named ? 14 : min(standard, max(least, room - fixed - (context.isLarge ? 36 : 26))))
        let size = figureSize(largest, width: width, height: max(20, room - fixed - chartHeight))
        let used = headerCost + figureHeight(size, width: width) + captionCost(captionLines) + (context.isSmall ? 0 : detailCost + footnoteCost)
            + chartHeight + buttonsCost + gap * 6
        let shownRows: [TileRow] = tile.rows.isEmpty || (context.isSmall && !tile.buttons.isEmpty) ? []
            : kept((context.isLarge ? (hasVisual ? 5 : 8) : 4) + s.rowDelta, compact: !context.isLarge, used: used)
        let isNameAboveLines: Bool = context.isSmall && valueIsWords && tile.timer == nil && !shownRows.isEmpty
        let holdsTwoLines: Bool = isNameAboveLines && wordsHoldTwoLines(size * 0.7, width: width)
        return VStack(alignment: s.horizontalAlignment, spacing: gap) {
            headerBlock
            // A name above lines keeps its two lines, a little smaller, and the smaller texts give way (« Château Saint-Geo… »).
            // Never three: they pushed the title out of the widget (2026-12-30).
            if hasValue {
                valueText(size, wordLines: holdsTwoLines ? 2 : 3)
                    .fixedSize(horizontal: false, vertical: holdsTwoLines)
                    .layoutPriority(1)
            }
            captionText(lines: captionLines, smallest: context.isSmall ? 0.6 : 0.7)
            if !context.isSmall { detailText }
            if showsChart {
                visual(compact: context.isSmall || named, namedByRows: named)
                    // A large widget's chart takes the height left (bars on a third, two thirds empty below).
                    .chartHeight(chartHeight, fills: fillsHeight || (growsInRoom && !named) || (context.isLarge && tile.rows.isEmpty))
                    .frame(maxWidth: .infinity)
            }
            if !shownRows.isEmpty {
                TileRowsView(rows: shownRows, context: context, compact: !context.isLarge)
            }
            Spacer(minLength: 0)
            buttonsRow(context.isSmall ? 2 : 3)
            if showsFootnote { footnoteText }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: s.alignment == .center ? .top : .topLeading)
    }

    // MARK: Horizontal: icon | value | progress

    private var horizontalLayout: some View {
        VStack(alignment: .leading, spacing: 8 * sp) {
            titleLine
            Spacer(minLength: 0)
            HStack(alignment: .center, spacing: 10 * sp) {
                // The title line has the icon already when it holds a button.
                if showsIcon && !context.isSmall && tile.headerButton == nil {
                    StyledIcon(symbol: tile.symbol, style: s, size: context.isLarge ? 20 : 16)
                }
                VStack(alignment: .leading, spacing: 2) {
                    if hasValue {
                        valueText(figureSize(context.isSmall ? 24 : (context.isLarge ? 38 : 30), width: context.isSmall ? 66 : 150,
                                             height: context.isSmall ? 60 : (context.isLarge ? 70 : 46)))
                            .layoutPriority(1)
                    }
                    captionText(lines: wordsLines(2))
                    if context.isLarge { detailText }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // The widget's own progress only: the progress of one of its lines drew a ring that said nothing (« Ma journée »).
                if let progress = tile.visual.progressValue {
                    miniProgress(progress)
                        .frame(width: context.isSmall ? 50 : 66, height: context.isSmall ? 50 : 66)
                        .marksElement(.chart)
                } else if hasVisual, let values = tile.visual.seriesValues {
                    noted(.chart, SeriesLineChart(values: values, style: s, fillOpacity: 0, lineWidth: 2, showsEndDot: true, showsEndValue: true, showsStartValue: true))
                        .frame(width: context.isSmall ? 64 : 128, height: context.isSmall ? 42 : 58)
                        .styleDepth(s)
                        .marksElement(.chart)
                }
            }
            // The lines (the widget's subject) that fit under the title, the figure and the chart.
            if context.isLarge {
                if horizontalChart > 0 {
                    visual(compact: segmentsWithRows, namedByRows: segmentsWithRows).chartHeight(horizontalChart, fills: fillsHeight)
                }
                if !tile.rows.isEmpty {
                    TileRowsView(rows: kept(5 + s.rowDelta, compact: false, used: horizontalUsed), context: context, compact: false)
                }
            }
            Spacer(minLength: 0)
            if !context.isSmall { buttonsRow(3) }
            if context.isLarge { footnoteText }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The title alone; with the icon and the button when the widget has one (« Commencer »).
    @ViewBuilder private var titleLine: some View {
        if tile.headerButton != nil {
            headerBlock
        } else if s.showsTitle {
            WLabel(text: tile.title, style: s)
        }
    }

    /// A small ring (or the chosen progress chart) next to the value.
    private func miniProgress(_ progress: Double) -> some View { noted(.chart, miniProgressChart(progress)) }

    @ViewBuilder private func miniProgressChart(_ progress: Double) -> some View {
        switch s.options.chart {
        case .pie: ProgressPieChart(progress: progress, style: s, showsValue: true)
        case .gauge: GaugeArcChart(progress: progress, style: s, lineWidth: 6 * CGFloat(s.options.chartThickness), showsValue: true)
        default:
            ZStack {
                RingView(progress: progress, lineWidth: 6 * CGFloat(s.options.chartThickness), color: s.chart, track: s.options.chartFill ? s.track : .clear)
                // The ring always says its percentage: a ring alone explains nothing.
                Text(Fmt.percent(progress))
                    .font(s.text(10, .semibold).monospacedDigit())
                    .foregroundStyle(s.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .padding(.horizontal, 8)
            }
            .styleDepth(s)
        }
    }

    // MARK: Minimal: one big value

    /// The width and the height of the figure's column in Minimal and Focus.
    private var columnWidth: CGFloat {
        if context.isSmall { return 126 }
        return tile.rows.isEmpty && !hasVisual ? 289 : 130
    }
    private var columnHeight: CGFloat { room - (context.isLarge ? buttonsCost + footnoteCost : 0) }

    /// The chart of Minimal and Focus when it has no place beside the figure: in a small widget, and in a large one whose
    /// lines are beside.
    private var columnChart: CGFloat {
        guard hasVisual, context.isSmall || (context.isLarge && !tile.rows.isEmpty) else { return 0 }
        if context.isLarge { return segmentsWithRows ? 14 : 96 }
        return min(drawsComparison ? 46 : 38, stripHeight(28))
    }

    private var columnWords: CGFloat {
        textCost(tile.caption, size: 12, width: columnWidth, most: 2)
            + (context.isSmall || !s.showsDetails ? 0 : textCost(tile.detail, size: 11, width: columnWidth, most: 2))
    }

    @ViewBuilder private var columnChartStrip: some View {
        if columnChart > 0 {
            visual(compact: context.isSmall || segmentsWithRows, namedByRows: segmentsWithRows)
                .frame(height: columnChart)
        }
    }

    private var minimalLayout: some View {
        let largest: CGFloat = context.isSmall ? 46 : (context.isLarge ? 84 : 58)
        let size = figureSize(largest, width: columnWidth, height: max(20, columnHeight - headerCost - columnWords - columnChart - 16 * sp))
        return VStack(alignment: s.horizontalAlignment, spacing: 4 * sp) {
            titleLine
            Spacer(minLength: 0)
            if hasValue {
                // The figure takes its height before the empty space does (« Full b… », 2026-12-30).
                valueText(size).layoutPriority(1)
            }
            captionText(lines: hasValue ? 2 : 4)
            if !context.isSmall { detailText }
            columnChartStrip
            if context.isLarge { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: s.alignment == .center ? .center : .bottomLeading)
    }

    /// A medium or large widget in Minimal or Focus: the figure on the left, the lines (the three macros, the session's
    /// exercises) or the chart on the right, instead of two thirds left empty; the buttons and the note under both.
    private func besideLines<Figure: View>(_ figure: Figure) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            besideColumns(figure)
            if context.isLarge { buttonsRow(3) }
            if showsFootnote { footnoteText }
        }
    }

    @ViewBuilder private func besideColumns<Figure: View>(_ figure: Figure) -> some View {
        if !context.isSmall && (!tile.rows.isEmpty || hasVisual) {
            // A line's second text is only written in the full lines.
            let compact = context.isMedium && !(s.showsDetails && tile.rows.contains { $0.detail != nil })
            HStack(alignment: .center, spacing: 14 * sp) {
                figure
                    .frame(maxWidth: .infinity)
                Rectangle()
                    .fill(s.secondary.opacity(0.22))
                    .frame(width: 1)
                    .padding(.vertical, 6)
                Group {
                    if !tile.rows.isEmpty {
                        // The whole height is the lines' (the title sits in the figure's column): whole lines only.
                        TileRowsView(rows: kept((context.isLarge ? 8 : 4) + s.rowDelta, compact: compact, used: room - columnHeight),
                                     context: context, compact: compact)
                    } else {
                        // Half the width and the whole height: room for the days, the values and the names of the parts.
                        visual(compact: false)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            }
        } else {
            figure
        }
    }

    // MARK: Focus: icon and value at the center

    private var centeredLayout: some View {
        // A small widget with a long caption or a chart gives its icon's line to them (fixed by the text, not measured).
        let givesIcon = (context.isSmall && ((tile.caption?.count ?? 0) > 20 || columnChart > 0))
            || (context.isMedium && tile.detail != nil && s.showsDetails)
        let icon: CGFloat = showsIcon && !givesIcon ? (context.isSmall ? 22 : 27) : 0
        let largest: CGFloat = context.isSmall ? 30 : (context.isLarge ? 52 : 38)
        let size = figureSize(largest, width: columnWidth - 8, height: max(20, columnHeight - headerCost - icon - columnWords - columnChart - 26 * sp))
        return VStack(spacing: (columnChart > 0 ? 3 : 5) * sp) {
            Spacer(minLength: 0)
            if icon > 0 {
                StyledIcon(symbol: tile.symbol, style: s, size: context.isSmall ? 16 : 20)
            }
            if hasValue { valueText(size).layoutPriority(1) }
            if s.showsTitle { WLabel(text: tile.title, style: s) }
            captionText(lines: 2)
            if !context.isSmall { detailText }
            if columnChart > 0 {
                columnChartStrip
            } else if context.isLarge, !hasVisual, let progress = progressFraction {
                BarView(progress: progress, color: s.chart, track: s.track, height: 8 * CGFloat(s.options.chartThickness), radius: s.radius(4))
                    .frame(maxWidth: 200)
                    .marksElement(.chart)
                    .padding(.top, 8)
            }
            Spacer(minLength: 0)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: Two columns

    /// Medium and large only (a small widget goes to the vertical layout).
    private var splitLayout: some View {
        let width: CGFloat = 132
        let chart: CGFloat = context.isLarge && hasVisual && !tile.rows.isEmpty ? (isSegments ? 120 : 90) : 0
        // Without lines or chart the detail has the other column.
        let detailBeside = tile.rows.isEmpty && !hasVisual
        let detail = detailBeside || !s.showsDetails ? nil : tile.detail
        let bottom = context.isLarge ? buttonsCost + footnoteCost : 0
        let words = textCost(tile.caption, size: 12, width: width, most: hasValue ? 3 : 8) + textCost(detail, size: 11, width: width, most: 2)
        let size = figureSize(context.isLarge ? 36 : 30, width: width, height: max(20, room - bottom - headerCost - words - chart - 15 * sp))
        return VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 10 * sp) {
                // The figure right under the title, not at the bottom of an empty column.
                VStack(alignment: .leading, spacing: 3 * sp) {
                    headerBlock
                    if hasValue { valueText(size).layoutPriority(1) }
                    captionText(lines: hasValue ? (context.isLarge ? 4 : 3) : (context.isLarge ? 10 : 5))
                    if !detailBeside { detailText }
                    // A large widget has room under the figure for the widget's chart (its lines are in the other column).
                    if chart > 0 {
                        visual(compact: false)
                            .frame(height: chart)
                            .clipped()
                            .padding(.top, 6)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                Rectangle()
                    .fill(s.secondary.opacity(0.25))
                    .frame(width: 1)
                VStack(alignment: .leading, spacing: 6 * sp) {
                    if !tile.rows.isEmpty {
                        let compact = context.isMedium && !(s.showsDetails && tile.rows.contains { $0.detail != nil })
                        TileRowsView(rows: kept((context.isLarge ? 9 : 4) + s.rowDelta, compact: compact, used: bottom),
                                     context: context, compact: compact)
                    } else if hasVisual {
                        visual(compact: false)
                    } else {
                        detailText
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            if context.isLarge {
                buttonsRow(3)
                footnoteText
            }
        }
    }

    // MARK: Data: several statistics

    private struct Stat: Identifiable {
        let id: String
        let label: String
        let value: String
        var color: Color?
        var progress: Double?
        var isDone: Bool?
    }

    private var stats: [Stat] {
        var result: [Stat] = []
        if hasValue && tile.timer == nil {
            result.append(Stat(id: "value", label: tile.caption ?? tile.title, value: [tile.value, tile.unit].compactMap { $0 }.joined(separator: " "), color: valueColor))
        }
        for row in tile.rows {
            let value = row.value ?? row.progress.map { Fmt.percent($0) } ?? row.detail
            if let value {
                result.append(Stat(id: row.id, label: row.title, value: value, color: row.colorHex.map { Color(hex: $0) },
                                   progress: row.value == nil ? nil : row.progress, isDone: row.isDone))
            }
        }
        if result.count < 2, let detail = tile.detail, s.showsDetails {
            result.append(Stat(id: "detail", label: tr("Détail"), value: detail))
        }
        return result
    }

    private var dataLayout: some View {
        // A medium widget shows every figure that fits in two rows (the three macros, the session's exercises), not two.
        // Medium: one row of figures (four at most) under a chart, two rows without (a second row under the chart was cut off).
        // The chart of a medium widget leaves its height to the lines and to the detail, as in its own arrangement.
        let writesDetail = tile.detail != nil && s.showsDetails && !context.isSmall && !stats.contains { $0.id == "detail" }
        let drawsChart = hasVisual && !(context.isMedium && !tile.rows.isEmpty && (writesDetail || tile.rows.count > 3))
        let limit = max(1, (context.isSmall ? 2 : (context.isLarge ? 8 : (drawsChart ? 4 : 6))) + (context.isLarge ? max(0, s.rowDelta) : 0))
        let named = isSegments && !tile.rows.isEmpty && s.options.chart == .auto
        let shown = Array(stats.prefix(limit))
        let columns = context.isSmall ? 1 : (context.isLarge ? 2 : (shown.count <= 4 ? max(1, shown.count) : 3))
        let chunks = stride(from: 0, to: shown.count, by: columns).map { Array(shown[$0..<min($0 + columns, shown.count)]) }
        // One row of figures in a medium widget has the room for larger figures.
        let oneRow = context.isMedium && chunks.count == 1 && !drawsChart
        return VStack(alignment: .leading, spacing: 8 * sp) {
            headerBlock
            // Without a chart below them, the figures sit at the bottom: no empty half under one row of figures.
            if context.isSmall || (context.isMedium && !drawsChart) { Spacer(minLength: 0) }
            if context.isSmall && stats.count > 2 {
                // Small: the main figure, then the others two by two (one row, two when dense).
                let others = Array(stats.dropFirst().prefix(s.rowDelta > 0 ? 4 : 2))
                let pairs = stride(from: 0, to: others.count, by: 2).map { Array(others[$0..<min($0 + 2, others.count)]) }
                statGrid([[stats[0]]] + pairs, value: 22, other: 15)
            } else {
                statGrid(chunks, value: context.isSmall ? 26 : (oneRow ? 26 : 22), other: context.isSmall ? 17 : (oneRow ? 20 : 18))
            }
            if writesDetail { detailText }
            if !context.isSmall, drawsChart {
                visual(compact: context.isMedium, namedByRows: named)
                    .frame(minHeight: fillsHeight ? 110 : (growsInRoom ? 40 : nil),
                           maxHeight: fillsHeight || growsInRoom ? .infinity : (context.isLarge ? 110 : (isSegments && !named ? 36 : 30)))
                    .layoutPriority(fillsHeight || growsInRoom ? 1 : 0)
            }
            Spacer(minLength: 0)
            if context.isLarge { buttonsRow(3) }
            if showsFootnote { footnoteText }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    /// The bar a line has under it, kept under its figure.
    @ViewBuilder private func statProgress(_ stat: Stat) -> some View {
        if let progress = stat.progress {
            BarView(progress: progress, color: s.isAccented ? s.chart : (stat.color ?? s.chart), track: s.track, height: 3, radius: s.radius(1.5))
        }
    }

    /// The check of a line (an exercise done), kept before its name.
    @ViewBuilder private func statCheck(_ stat: Stat) -> some View {
        if let done = stat.isDone {
            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 9, weight: .semibold))
                .foregroundStyle(done ? s.accent : s.secondary)
        }
    }

    private func statGrid(_ chunks: [[Stat]], value: CGFloat, other: CGFloat) -> some View {
        TileProbe.note(chunks.joined().map(\.id), caption: tile.caption)
        return Grid(alignment: .leading, horizontalSpacing: 12 * sp, verticalSpacing: (context.isSmall ? 6 : 10) * sp) {
            ForEach(Array(chunks.enumerated()), id: \.offset) { chunk in
                GridRow {
                    ForEach(chunk.element) { stat in
                        VStack(alignment: .leading, spacing: 1) {
                            statLabel(stat)
                            Text(stat.value)
                                .font(s.number(stat.id == "value" ? value : other))
                                .foregroundStyle(s.numberColor)
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                                .styleDepth(s)
                                .privacySensitive(tile.isSensitive)
                            statProgress(stat)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        // The main figure alone on its row spans the two columns of the pairs below it.
                        .gridCellColumns(chunk.element.count == 1 && chunks.contains { $0.count > 1 } ? 2 : 1)
                    }
                }
                if chunk.offset < chunks.count - 1 {
                    Rectangle().fill(s.secondary.opacity(0.18)).frame(height: 1).gridCellUnsizedAxes(.horizontal)
                }
            }
        }
        .marksElement(.text)
    }

    // MARK: List: the lines first

    /// Small and large (medium: `completeMedium`).
    private var listLayout: some View {
        let gap = 7 * min(1, sp)
        let figure = [tile.value, tile.unit].compactMap { $0 }.joined(separator: " ")
        // A small widget made of its lines writes its figure only when they leave it the room.
        let showsFigure = hasValue && (!showsLinesOnly || headerCost + ownLinesCost(compact: true) + 24 + 2 * gap <= room)
        let showsCaption = !showsLinesOnly
        let captionLines = context.isLarge ? (hasValue ? 2 : 4) : (hasValue ? 1 : 2)
        let chart: CGFloat = context.isLarge && hasVisual ? (segmentsWithRows ? 14 : 80) : 0
        let used = headerCost + (context.isSmall && showsFigure ? 24 + gap : 0) + (showsCaption ? captionCost(captionLines) + gap : 0)
            + (context.isLarge ? detailCost + buttonsCost + footnoteCost + chart + 3 * gap : 0) + gap
        let compact = context.isSmall
        return VStack(alignment: .leading, spacing: gap) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                headerBlock
                // A small widget keeps its width for the title and the lines.
                if showsFigure && !context.isSmall { listFigure(figure, size: 18).fixedSize(horizontal: Self.units(figure) <= 14, vertical: false) }
            }
            if context.isSmall && showsFigure { listFigure(figure, size: 20) }
            if showsCaption { captionText(lines: captionLines) }
            if context.isLarge {
                detailText
                if chart > 0 {
                    visual(compact: segmentsWithRows, namedByRows: segmentsWithRows).chartHeight(chart, fills: fillsHeight)
                }
            }
            // Dense styles add lines, never more than the size holds (the sixth line was cut off).
            TileRowsView(rows: kept((context.isLarge ? 10 : 4) + s.rowDelta, compact: compact, used: used), context: context, compact: compact)
            Spacer(minLength: 0)
            if context.isLarge {
                buttonsRow(3)
                footnoteText
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private func listFigure(_ figure: String, size: CGFloat) -> some View {
        if tile.timer != nil {
            valueText(size)
        } else {
            noted(.value, Text(figure)
                .font(s.number(size))
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .privacySensitive(tile.isSensitive))
        }
    }

    // MARK: Progress: a big bar

    private var progressLayout: some View {
        let progress = progressFraction ?? 0
        let height: CGFloat = (context.isSmall ? 12 : (context.isLarge ? 22 : 16)) * CGFloat(s.options.chartThickness)
        return VStack(alignment: .leading, spacing: 6 * sp) {
            headerBlock
            Spacer(minLength: 0)
            HStack(alignment: .firstTextBaseline) {
                if hasValue {
                    valueText(figureSize(context.isSmall ? 24 : (context.isLarge ? 40 : 32), width: context.isSmall ? 86 : 230,
                                         height: context.isSmall ? 44 : (context.isLarge ? 60 : 46)))
                        .layoutPriority(1)
                }
                Spacer(minLength: 4)
                Text(Fmt.percent(progress))
                    .font(s.text(context.isSmall ? 12 : 14, .bold).monospacedDigit())
                    .foregroundStyle(s.chart)
            }
            noted(.chart, BarView(progress: progress, color: s.chart, track: s.options.chartFill ? s.track : s.track.opacity(0.4), height: height, radius: s.radius(height / 2)))
                .styleDepth(s)
                .marksElement(.chart)
            captionText(lines: 2)
            if context.isLarge {
                detailText
                // Whole lines under the figure, the bar and the caption, above the buttons.
                let used = headerCost + valueCost(40) + height + captionCost(2) + detailCost + 36 * sp + 6 + buttonsCost + footnoteCost
                if !tile.rows.isEmpty {
                    TileRowsView(rows: kept(4 + s.rowDelta, compact: false, used: used), context: context, compact: false)
                        .padding(.top, 6)
                }
                Spacer(minLength: 0)
            }
            if !context.isSmall { buttonsRow(3) }
            if context.isLarge { footnoteText }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Graph: the value and a large chart

    /// A small or medium widget has no lines here (`keepsEverything`); a large one keeps all it shows by itself.
    private var graphLayout: some View {
        // A parts bar is named by the widget's own lines (the macros with their grams) when there are some.
        let named = segmentsWithRows
        let largest: CGFloat = context.isSmall ? 22 : (context.isLarge ? 36 : 26)
        let captionBelow = context.isSmall || context.isLarge
        let chart: CGFloat = !hasVisual ? 0 : (named ? 30 : 86)
        let fixed = headerCost + captionCost(wordsLines(2)) + detailCost + buttonsCost + footnoteCost + chart + 36 * min(1, sp)
        let size = context.isLarge ? figureSize(largest, width: 293, height: max(20, room - fixed - ownLinesCost(compact: false)))
            : figureSize(largest, width: context.isSmall ? 126 : 180, height: 44)
        return VStack(alignment: .leading, spacing: 6 * min(1, sp)) {
            headerBlock
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if hasValue { valueText(size).layoutPriority(1) }
                if !captionBelow { captionText(lines: wordsLines(2)) }
            }
            if captionBelow { captionText(lines: wordsLines(2)) }
            if context.isLarge { detailText }
            if let progress = tile.visual.progressValue, s.options.chart == .auto {
                // A single value as a large ring.
                noted(.chart, ZStack {
                    RingView(progress: progress, lineWidth: (context.isSmall ? 8 : 12) * CGFloat(s.options.chartThickness), color: s.chart, track: s.options.chartFill ? s.track : .clear)
                    Text(Fmt.percent(progress))
                        .font(s.number(context.isSmall ? 15 : 20))
                        .foregroundStyle(s.numberColor)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, context.isSmall ? 12 : 16)
                })
                .styleDepth(s)
                .frame(idealHeight: TileProbe.chartHeight)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .marksElement(.chart)
            } else if hasVisual {
                // A thin parts bar has its names right under it, not after the height of a chart.
                visual(compact: context.isSmall || named, namedByRows: named)
                    .frame(maxWidth: .infinity, maxHeight: named ? 24 : .infinity)
            }
            if context.isLarge, !tile.rows.isEmpty {
                // Under the chart (which keeps the height left): the lines that fit, whole.
                TileRowsView(rows: kept((hasVisual ? 3 : 8) + s.rowDelta, compact: false, used: fixed + figureHeight(size, width: 293)),
                             context: context, compact: false)
                if !hasVisual || named { Spacer(minLength: 0) }
            }
            if context.isLarge {
                buttonsRow(3)
                footnoteText
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    // MARK: Cards: each information on its own card

    private var cardsLayout: some View {
        // A medium widget shows up to 4 figures beside the main one (the three macros, the session's exercises).
        let others = Array(stats.filter { $0.id != "value" }.prefix(max(0, (context.isLarge ? 4 + max(0, s.rowDelta / 2) : (context.isMedium ? 4 : 1)))))
        TileProbe.note(others.map(\.id), caption: nil)
        return VStack(alignment: .leading, spacing: 6 * sp) {
            if !context.isSmall { headerBlock }
            if context.isMedium {
                HStack(spacing: 6 * sp) {
                    mainCard.frame(maxWidth: .infinity)
                    if others.count > 2 {
                        // Two rows of two beside the main card.
                        let pairs = stride(from: 0, to: others.count, by: 2).map { Array(others[$0..<min($0 + 2, others.count)]) }
                        VStack(spacing: 6 * sp) {
                            ForEach(Array(pairs.enumerated()), id: \.offset) { pair in
                                HStack(spacing: 6 * sp) {
                                    ForEach(pair.element) { statCard($0, small: true) }
                                    if pair.element.count == 1 { Color.clear.frame(maxWidth: .infinity) }
                                }
                            }
                        }
                        .frame(maxWidth: .infinity)
                    } else {
                        ForEach(others) { statCard($0) }
                    }
                    if others.isEmpty && hasVisual {
                        card { visual(compact: true) }
                    }
                }
            } else {
                mainCard
                if context.isLarge && hasVisual {
                    // The cards below name the parts of a bar: it stays thin; the chart is shorter when two rows of cards follow.
                    let named = segmentsWithRows && !others.isEmpty
                    card { visual(compact: named, namedByRows: named) }
                        .frame(minHeight: fillsHeight ? 110 : nil,
                               maxHeight: fillsHeight || growsInRoom ? .infinity : (named ? 50 : (others.count > 2 ? 85 : 110)))
                        .layoutPriority(fillsHeight || growsInRoom ? 1 : 0)
                }
                if !others.isEmpty {
                    let pairs = stride(from: 0, to: others.count, by: 2).map { Array(others[$0..<min($0 + 2, others.count)]) }
                    ForEach(Array(pairs.enumerated()), id: \.offset) { pair in
                        HStack(spacing: 6 * sp) {
                            ForEach(pair.element) { statCard($0) }
                        }
                    }
                } else if context.isSmall && hasVisual {
                    card { visual(compact: true) }
                }
            }
            if context.isLarge { buttonsRow(3) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var mainCard: some View {
        card {
            VStack(alignment: .leading, spacing: 2) {
                if context.isSmall {
                    HStack(spacing: 4) {
                        if showsIcon { StyledIcon(symbol: tile.symbol, style: s, size: 10) }
                        if s.showsTitle { WLabel(text: tile.title, style: s) }
                    }
                }
                // The figure at the top of its card, under its name, not at the bottom of an empty card.
                if hasValue {
                    valueText(figureSize(context.isSmall ? 26 : (context.isLarge ? 34 : 24), width: context.isSmall ? 110 : (context.isLarge ? 277 : 85),
                                         height: context.isSmall ? 44 : (context.isLarge ? 60 : 48)))
                        .layoutPriority(1)
                }
                captionText(lines: 2)
                if !context.isSmall, !stats.contains(where: { $0.id == "detail" }) { detailText }
                Spacer(minLength: 0)
            }
        }
    }

    /// A stat's name, after a dot of its line's color: the amount keeps the style's number color (readable on its panels).
    private func statLabel(_ stat: Stat) -> some View {
        HStack(spacing: 4) {
            statCheck(stat)
            if stat.isDone == nil, let color = stat.color { Circle().fill(color).frame(width: 5, height: 5) }
            Text(s.labelText(stat.label))
                .font(s.label(10))
                .foregroundStyle(s.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
        }
    }

    /// `small`: one of four figures in a medium widget, a line shorter and a size smaller.
    private func statCard(_ stat: Stat, small: Bool = false) -> some View {
        card {
            VStack(alignment: .leading, spacing: small ? 1 : 2) {
                HStack(spacing: 4) {
                    // The line's own color as a dot: on the style's panels the amount keeps the style's number color.
                    statCheck(stat)
                    if stat.isDone == nil, let color = stat.color { Circle().fill(color).frame(width: 6, height: 6) }
                    Text(stat.label)
                        .font(s.text(10, .medium))
                        .foregroundStyle(s.secondary)
                        .lineLimit(context.isSmall || small ? 1 : 2)
                        .minimumScaleFactor(0.85)
                }
                Text(stat.value)
                    .font(s.number(context.isSmall ? 15 : (small ? 14 : 16)))
                    .foregroundStyle(s.numberColor)
                    .lineLimit(context.isLarge ? 2 : 1)
                    .minimumScaleFactor(0.5)
                    .privacySensitive(tile.isSensitive)
                    .marksElement(.text)
                statProgress(stat)
                Spacer(minLength: 0)
            }
        }
    }
}

// MARK: - Rows

struct TileRowsView: View {
    let rows: [TileRow]
    let context: RenderContext
    let compact: Bool

    private var s: ResolvedStyle { context.style }

    var body: some View {
        TileProbe.note(rows.map(\.id), caption: nil)
        return VStack(alignment: .leading, spacing: (compact ? 5 : 7) * min(1, s.spacing)) {
            ForEach(rows) { row in
                rowView(row)
            }
        }
        .marksElement(.text)
    }

    /// One word that fits a line once smaller. Japanese has no spaces and breaks anywhere: it keeps its second line.
    private static func isShortWord(_ text: String) -> Bool {
        text.count <= 16 && !text.contains(" ") && !text.unicodeScalars.contains { $0.value >= 0x2E80 }
    }

    @ViewBuilder private func rowView(_ row: TileRow) -> some View {
        if let action = row.action {
            TileActionButton(action: action, isEnabled: context.isInteractive) {
                rowContent(row)
            }
        } else {
            rowContent(row)
        }
    }

    private func rowContent(_ row: TileRow) -> some View {
        // Without colors, only opacity remains of the line's own color: the style's white is used instead.
        let rowColor = s.isAccented ? nil : row.colorHex.map { Color(hex: $0) }
        let color = rowColor ?? s.icon
        return VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 7) {
                if let done = row.isDone {
                    Image(systemName: done ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: compact ? 13 : 15, weight: .medium))
                        .foregroundStyle(done ? (rowColor ?? s.accent) : s.secondary)
                } else if let symbol = row.symbol, !s.options.isHidden("icon") {
                    Image(systemName: s.symbol(symbol))
                        .font(.system(size: (compact ? 10 : 12) * CGFloat(s.options.iconScale), weight: .semibold))
                        .foregroundStyle(color)
                        .frame(width: (compact ? 14 : 18) * CGFloat(s.options.iconScale))
                        .marksElement(rowColor == nil ? .iconColor : .text)
                } else if row.colorHex != nil {
                    Circle().fill(color).frame(width: 7, height: 7)
                }
                RowSplit(gap: 6, sharesWidth: compact || rows.count > 3 || Self.isShortWord(row.title)) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(row.title)
                            .font(s.text(compact ? 12 : 13, row.isHighlighted ? .semibold : .regular))
                            .foregroundStyle(row.isDone == true ? s.secondary : s.primary)
                            .strikethrough(row.isDone == true, color: s.secondary)
                            // Short lists have room for a second line.
                            // A single word gets smaller: on two lines it was broken (« Consomm-ation »).
                            .lineLimit(rows.count <= 3 && !Self.isShortWord(row.title) ? 2 : 1)
                            .minimumScaleFactor(0.7)
                        if let detail = row.detail, !compact, s.showsDetails {
                            Text(detail)
                                .font(s.text(10))
                                .foregroundStyle(s.secondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                    }
                    if let value = row.value {
                        Text(value)
                            .font(s.text(compact ? 11 : 12, .semibold).monospacedDigit())
                            .foregroundStyle(row.isHighlighted ? s.accent : s.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.55)
                            .privacySensitive(row.isSensitive)
                    }
                }
            }
            if let progress = row.progress {
                let height = (compact ? 3 : 4) * CGFloat(s.options.chartThickness)
                BarView(progress: progress, color: rowColor ?? s.chart, track: s.track, height: height, radius: s.radius(height / 2))
                    .marksElement(rowColor == nil ? .chartColor : .text)
            }
        }
        .contentShape(Rectangle())
    }
}

// MARK: - Buttons

struct TileActionButton<Label: View>: View {
    let action: TileAction
    let isEnabled: Bool
    @ViewBuilder let label: () -> Label

    var body: some View {
        switch action {
        case let .completeSet(position):
            IntentButton(intent: CompleteSetIntent(expecting: position), isEnabled: isEnabled, label: label)
        case let .skipSet(position):
            IntentButton(intent: SkipSetIntent(expecting: position), isEnabled: isEnabled, label: label)
        case let .undoSet(position):
            IntentButton(intent: UndoSetIntent(expecting: position), isEnabled: isEnabled, label: label)
        case .cancelWorkout:
            IntentButton(intent: CancelWorkoutIntent(), isEnabled: isEnabled, label: label)
        case .startWorkout:
            IntentButton(intent: StartWorkoutIntent(), isEnabled: isEnabled, label: label)
        case let .logFood(id):
            IntentButton(intent: LogFoodIntent(foodID: id), isEnabled: isEnabled, label: label)
        case let .quickExpense(id):
            IntentButton(intent: QuickExpenseIntent(expenseID: id), isEnabled: isEnabled, label: label)
        case let .counter(id, delta):
            IntentButton(intent: CounterStepIntent(counterID: id, delta: delta), isEnabled: isEnabled, label: label)
        case let .toggleProjectTask(project, task):
            IntentButton(intent: ToggleProjectTaskIntent(projectID: project, taskID: task), isEnabled: isEnabled, label: label)
        case .revealCard:
            IntentButton(intent: RevealCardIntent(), isEnabled: isEnabled, label: label)
        case let .gradeCard(known):
            IntentButton(intent: GradeCardIntent(known: known), isEnabled: isEnabled, label: label)
        case let .toggleAssignment(id):
            IntentButton(intent: ToggleAssignmentIntent(assignmentID: id), isEnabled: isEnabled, label: label)
        case let .startFocus(minutes):
            IntentButton(intent: StartFocusIntent(minutes: minutes), isEnabled: isEnabled, label: label)
        case let .toggleHabit(id):
            IntentButton(intent: ToggleHabitIntent(habitID: UUID(uuidString: id) ?? UUID()), isEnabled: isEnabled, label: label)
        case .scanFood:
            if isEnabled {
                Link(destination: DeepLink.scanFood.url) { label() }
            } else {
                label()
            }
        case .addExpense:
            if isEnabled {
                Link(destination: DeepLink.addExpense.url) { label() }
            } else {
                label()
            }
        }
    }
}

struct TileButtonLabel: View {
    let button: TileButton
    let style: ResolvedStyle
    var expands = true
    var iconOnly = false

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: style.symbol(button.symbol))
                .font(.system(size: 11, weight: .bold))
            if !iconOnly {
                Text(button.title)
                    .font(style.text(12, .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .layoutPriority(1)
            }
        }
        .foregroundStyle(button.isProminent ? style.onAccent : style.primary)
        .padding(.horizontal, iconOnly ? 11 : 8)
        .frame(maxWidth: expands ? .infinity : nil, minHeight: 30)
        .accessibilityLabel(Text(button.title))
        .background {
            let shape = RoundedRectangle(cornerRadius: style.radius(15), style: .continuous)
            if button.isProminent {
                shape.textBackdrop(style.accent, isAccented: style.isAccented, isProminent: true)
            } else {
                shape.fill(style.panel).marksElement(.surface)
            }
        }
    }
}

/// The compact pill at the top right of a widget.
struct TileHeaderButtonLabel: View {
    let button: TileButton
    let style: ResolvedStyle
    var iconOnly = false

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: style.symbol(button.symbol))
                .font(.system(size: 10, weight: .bold))
            if !iconOnly {
                Text(button.title)
                    .font(style.text(11, .semibold))
                    .lineLimit(1)
            }
        }
        .foregroundStyle(style.onAccent)
        .padding(.horizontal, iconOnly ? 7 : 9)
        .frame(minHeight: 24)
        .background {
            RoundedRectangle(cornerRadius: style.radius(12), style: .continuous)
                .textBackdrop(style.accent, isAccented: style.isAccented, isProminent: true)
        }
        .accessibilityLabel(Text(button.title))
    }
}

struct TileButtonsRow: View {
    let buttons: [TileButton]
    let context: RenderContext

    /// Two buttons don't fit side by side with text in a small widget.
    private var isTight: Bool { context.isSmall && buttons.count > 1 }

    /// The small icon-only buttons (the fitness back arrow) come first, the main action last.
    private var ordered: [TileButton] { buttons.filter(\.isIconOnly) + buttons.filter { !$0.isIconOnly } }

    var body: some View {
        TileProbe.note(buttons: buttons)
        return HStack(spacing: 6) {
            ForEach(Array(ordered.enumerated()), id: \.offset) { pair in
                let iconOnly = pair.element.isIconOnly || (isTight && !pair.element.isProminent)
                TileActionButton(action: pair.element.action, isEnabled: context.isInteractive) {
                    TileButtonLabel(button: pair.element, style: context.style, expands: !iconOnly, iconOnly: iconOnly)
                }
            }
        }
    }
}

/// The right side of a medium widget that has lines: the lines, then (if any) the rest bar and the buttons.
private struct MediumRowsPanel: View {
    let rows: [TileRow]
    let buttons: [TileButton]
    let context: RenderContext
    var compact = false
    let rest: AnyView?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TileRowsView(rows: rows, context: context, compact: compact)
            Spacer(minLength: 0)
            if !buttons.isEmpty {
                if let rest {
                    rest
                        .frame(height: 8)
                        .padding(.bottom, 5)
                }
                TileButtonsRow(buttons: buttons, context: context)
            }
        }
    }
}

/// The buttons beside the figure of a medium widget: one line per button with text, and the small
/// icon-only ones (the fitness back arrow, « Passer la série ») on the last line, before the main action.
/// One line each, « Série faite », the arrow and « Passer » were taller than the widget: its title and
/// its last line were cut off.
struct TileButtonsColumn: View {
    let buttons: [TileButton]
    let context: RenderContext

    var body: some View {
        let icons = buttons.filter(\.isIconOnly)
        let texts = buttons.filter { !$0.isIconOnly }
        TileProbe.note(buttons: buttons)
        return VStack(spacing: 6) {
            ForEach(Array(texts.dropLast().enumerated()), id: \.offset) { pair in
                button(pair.element, expands: true)
            }
            HStack(spacing: 6) {
                ForEach(Array(icons.enumerated()), id: \.offset) { pair in
                    // Alone (no button with text), the icons share the width as before.
                    button(pair.element, expands: texts.isEmpty)
                }
                if let last = texts.last {
                    button(last, expands: true)
                }
            }
        }
    }

    private func button(_ button: TileButton, expands: Bool) -> some View {
        TileActionButton(action: button.action, isEnabled: context.isInteractive) {
            TileButtonLabel(button: button, style: context.style, expands: expands, iconOnly: button.isIconOnly)
        }
    }
}

// MARK: - Visuals

struct TileVisualView: View {
    let visual: TileVisual
    let context: RenderContext
    let compact: Bool
    var ringHex: String? = nil
    /// The widget's own lines name the parts (the three macros under their bar): no legend of its own.
    var namedByRows = false
    /// The names there is room for, set by the widget: the largest parts then, never « 70 %, en crypto » without « Crypto ».
    var legendLines: Int? = nil
    /// The dots of the seven days (`Tile.weekMarks`).
    var weekMarks: [String?] = []

    private var s: ResolvedStyle { context.style }
    private var thickness: CGFloat { CGFloat(s.options.chartThickness) }

    /// Names of parts: more of them where there is room (fixed by size, never measured).
    private var legendLimit: Int { legendLines ?? (compact ? 2 : (context.isMedium ? 3 : 5)) }

    /// A medium widget: the round chart leaves the width of the names and the shares.
    private var roundSide: CGFloat? { context.isMedium && !namedByRows ? 64 : nil }

    /// Labels under the bars. A small chart keeps them only when they are few and short (three letters).
    private func shownLabels(_ labels: [String]) -> [String] {
        guard compact else { return labels }
        // Many bars (a month of days): the days stay, `BarsChart` writes one in three under them.
        guard (labels.map(\.count).max() ?? 0) <= 12 else { return [] }
        return labels.map { String($0.prefix(3)) }
    }

    /// The widget's own bar labels (the days), when it has some.
    private var ownLabels: [String] {
        if case let .bars(_, labels, _) = visual { return shownLabels(labels) }
        return []
    }

    /// A ring: its percentage at the center when there is room, else beside it.
    @ViewBuilder private func ring(_ progress: Double) -> some View {
        if compact {
            HStack(spacing: 6) {
                RingView(progress: progress, lineWidth: 5 * thickness, color: s.chartColor(default: ringHex), track: s.options.chartFill ? s.track : .clear)
                    .aspectRatio(1, contentMode: .fit)
                Text(Fmt.percent(progress))
                    .font(s.number(13))
                    .foregroundStyle(s.numberColor)
                    .lineLimit(1)
                    .fixedSize()
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ZStack {
                RingView(progress: progress, lineWidth: 10 * thickness, color: s.chartColor(default: ringHex), track: s.options.chartFill ? s.track : .clear)
                Text(Fmt.percent(progress))
                    .font(s.number(18))
                    .foregroundStyle(s.numberColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    var body: some View {
        let kind = s.options.chart
        if kind != .auto && ChartKind.options(for: visual.chartFamily).contains(kind) {
            chosen(kind)
        } else {
            original
        }
    }

    // MARK: The widget's own chart

    @ViewBuilder private var original: some View {
        switch visual {
        case .none:
            EmptyView()
        case let .ring(progress):
            ring(progress)
        case let .bar(progress):
            VStack {
                Spacer(minLength: 0)
                let height = (compact ? 6 : 10) * thickness
                // A bar says how far along it is: its percentage beside it.
                HStack(spacing: 6) {
                    BarView(progress: progress, color: s.chart, track: s.track, height: height, radius: s.radius(height / 2))
                    Text(Fmt.percent(progress)).font(s.text(compact ? 10 : 11, .bold).monospacedDigit()).foregroundStyle(s.chart).lineLimit(1).fixedSize()
                }
            }
        case let .bars(values, labels, highlight):
            BarsChart(values: values, labels: shownLabels(labels), highlight: highlight, style: s, showsValues: !compact)
        case let .line(values):
            // The first and the last value written on the line: a curve alone, without a day under it, says nothing.
            SeriesLineChart(values: values, style: s, fillOpacity: s.options.chartFill ? (compact ? 0.12 : 0.18) : 0,
                            lineWidth: 2 * thickness, showsEndDot: true, showsEndValue: true, showsStartValue: true)
        case let .segments(segments):
            SegmentsChart(segments: segments, showsLegend: !namedByRows, style: s, inline: compact, legendLimit: legendLimit, namesLargest: legendLines != nil)
        case let .week(days):
            WeekStrip(days: days, marks: weekMarks, showsLabels: !compact, style: s)
        case let .month(days, offset, marked, today):
            MonthDots(days: days, offset: offset, marked: marked, today: today, style: s)
        case let .grid(names, rows, colors):
            // Fixed by size: a medium widget holds three habits (two when compact, four when dense), the large all six.
            HabitGrid(names: names, rows: rows, colors: colors, style: s,
                      maxRows: context.isLarge ? 6 : (context.isMedium ? 3 + (s.rowDelta > 0 ? 1 : s.rowDelta) : 3))
        case let .schedule(blocks, today, dates, first, last):
            ScheduleWeek(blocks: blocks, today: today, dates: dates, firstMinute: first, lastMinute: last,
                         uses24Hour: context.settings.uses24HourClock, style: s)
        case let .symbol(name):
            Image(systemName: s.symbol(name))
                .resizable()
                .scaledToFit()
                .foregroundStyle(s.primary)
                .widgetAccentable()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case let .sun(progress, sunrise, sunset):
            SunArc(progress: progress, sunrise: sunrise, sunset: sunset, compact: compact, style: s)
        case let .timer(start, end):
            VStack {
                Spacer(minLength: 0)
                ProgressView(timerInterval: start...max(end, start.addingTimeInterval(1)), countsDown: true, label: { EmptyView() }, currentValueLabel: { EmptyView() })
                    .tint(s.chart)
            }
        }
    }

    // MARK: The chart the person picked

    @ViewBuilder private func chosen(_ kind: ChartKind) -> some View {
        switch visual.chartFamily {
        case .series:
            let values = visual.seriesValues ?? []
            series(kind, values: values)
        case .progress:
            progress(kind, value: visual.progressValue ?? 0)
        case .segments:
            if case let .segments(segments) = visual {
                parts(kind, segments: segments)
            }
        case .none:
            original
        }
    }

    @ViewBuilder private func series(_ kind: ChartKind, values: [Double]) -> some View {
        // The values are written whenever the chart is not tiny: a chart without figures or labels explains nothing.
        let showsValues = !compact
        let labels = ownLabels
        switch kind {
        case .line:
            SeriesLineChart(values: values, style: s, fillOpacity: s.options.chartFill ? 0.18 : 0, lineWidth: 2 * thickness, showsEndDot: true, showsEndValue: true, showsStartValue: true)
        case .area:
            SeriesLineChart(values: values, style: s, fillOpacity: s.options.chartFill ? 0.5 : 0.25, lineWidth: 1.5 * thickness, showsEndValue: true, showsStartValue: true)
        case .bars:
            BarsChart(values: values, labels: labels, highlight: values.indices.last, style: s, showsValues: showsValues)
        case .histogram:
            BarsChart(values: values, labels: labels, highlight: values.indices.last, style: s, showsValues: showsValues, spacing: 1, corner: 0.5)
        case .dots:
            SeriesDotsChart(values: values, style: s, dotSize: (compact ? 4 : 6) * thickness)
        case .sparkline:
            SeriesLineChart(values: values, style: s, fillOpacity: 0, lineWidth: 1.4 * thickness, showsEndDot: true, showsEndValue: true, showsStartValue: true)
        case .evolution:
            SeriesLineChart(values: values, style: s, fillOpacity: s.options.chartFill ? 0.18 : 0, lineWidth: 2 * thickness, showsEndDot: true, showsChange: !compact)
        case .comparison:
            let last = values.last ?? 0
            let previous = values.dropLast()
            let average = previous.isEmpty ? last : previous.reduce(0, +) / Double(previous.count)
            ComparisonChart(current: last, reference: average, currentLabel: tr("Dernier"), referenceLabel: tr("Moyenne"), style: s)
        default:
            original
        }
    }

    @ViewBuilder private func progress(_ kind: ChartKind, value: Double) -> some View {
        let showsValues = !compact
        switch kind {
        case .ring:
            ring(value)
        case .pie:
            // Its percentage is always written, even in a strip: a pie or an arc alone explains nothing.
            ProgressPieChart(progress: value, style: s, showsValue: true)
        case .gauge:
            GaugeArcChart(progress: value, style: s, lineWidth: (compact ? 5 : 10) * thickness, showsValue: true)
        case .progress:
            if compact {
                HStack(spacing: 6) {
                    let height = 8 * thickness
                    BarView(progress: value, color: s.chart, track: s.options.chartFill ? s.track : s.track.opacity(0.4), height: height, radius: s.radius(height / 2))
                    Text(Fmt.percent(value)).font(s.text(11, .bold).monospacedDigit()).foregroundStyle(s.chart).lineLimit(1).fixedSize()
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Spacer(minLength: 0)
                    if showsValues {
                        Text(Fmt.percent(value)).font(s.text(12, .bold).monospacedDigit()).foregroundStyle(s.chart)
                    }
                    let height = 14 * thickness
                    BarView(progress: value, color: s.chart, track: s.options.chartFill ? s.track : s.track.opacity(0.4), height: height, radius: s.radius(height / 2))
                }
            }
        case .comparison:
            ComparisonChart(current: value, reference: 1, currentLabel: tr("Actuel"), referenceLabel: tr("Objectif"), style: s, asPercent: true)
        default:
            original
        }
    }

    @ViewBuilder private func parts(_ kind: ChartKind, segments: [TileSegment]) -> some View {
        switch kind {
        case .ring:
            SegmentsRoundChart(segments: segments, style: s, hole: 0.62, showsLegend: !namedByRows, legendLimit: legendLimit, largest: roundSide)
        case .pie:
            SegmentsRoundChart(segments: segments, style: s, hole: 0, showsLegend: !namedByRows, legendLimit: legendLimit, largest: roundSide)
        case .bars:
            if compact {
                // Bars without names in a tiny strip: the colored strip with its names instead.
                SegmentsChart(segments: segments, showsLegend: !namedByRows, style: s, inline: true)
            } else {
                SegmentsBarsChart(segments: segments, style: s, showsNames: !namedByRows)
            }
        default:
            SegmentsChart(segments: segments, showsLegend: !namedByRows, style: s, inline: compact, legendLimit: legendLimit, namesLargest: legendLines != nil)
        }
    }
}

struct BarsChart: View {
    let values: [Double]
    let labels: [String]
    let highlight: Int?
    let style: ResolvedStyle
    var showsValues = false
    var spacing: CGFloat?
    var corner: CGFloat?

    var body: some View {
        let top = max(values.max() ?? 0, 0.000_1)
        let gap = spacing ?? (values.count > 14 ? 2 : 4) / CGFloat(style.options.chartThickness)
        let radius = corner ?? style.radius(values.count > 14 ? 1.5 : 3)
        VStack(spacing: 4) {
            GeometryReader { geo in
                // The values above the bars only when the chart is tall enough to keep real bars under them.
                // And only when the longest one fits over its bar (« 94,9G » over eight bars in half a medium widget was cut).
                let barWidth = (geo.size.width + gap) / CGFloat(max(values.count, 1)) - gap
                let widest = values.map { ChartText.width(ChartText.short($0), size: 8) }.max() ?? 0
                let labelled = showsValues && values.count <= 10 && geo.size.height >= 56 && widest * 0.7 <= barWidth
                HStack(alignment: .bottom, spacing: gap) {
                    ForEach(Array(values.enumerated()), id: \.offset) { pair in
                        let ratio = max(0, pair.element) / top
                        let isHighlight = pair.offset == highlight
                        VStack(spacing: 2) {
                            if labelled {
                                Text(ChartText.short(pair.element))
                                    .font(style.text(8, isHighlight ? .bold : .medium).monospacedDigit())
                                    .foregroundStyle(isHighlight ? style.primary : style.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.6)
                            }
                            bar(isHighlight: isHighlight, radius: radius)
                                .frame(height: max(3, (geo.size.height - (labelled ? 12 : 0)) * CGFloat(ratio)))
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
                .frame(maxHeight: .infinity, alignment: .bottom)
            }
            if labels.isEmpty, values.count >= 3, let first = values.first, let last = values.last, values.count > 10 || !showsValues {
                // No day names: at least the first and the last value, so the bars have two marks.
                HStack {
                    Text(ChartText.short(first))
                    Spacer(minLength: 2)
                    Text(ChartText.short(last))
                }
                .font(style.text(9).monospacedDigit())
                .foregroundStyle(style.secondary)
                .lineLimit(1)
            }
            if !labels.isEmpty {
                GeometryReader { geo in
                    let step = labelStep(pitch: (geo.size.width + gap) / CGFloat(labels.count))
                    HStack(spacing: gap) {
                        ForEach(Array(labels.enumerated()), id: \.offset) { pair in
                            // In an overlay: a label wider than its bar (a day among thirty) must not widen the row.
                            Color.clear
                                .frame(maxWidth: .infinity, minHeight: 11, maxHeight: 11)
                                .overlay {
                                    Text(showsLabel(pair.offset, step: step) ? pair.element : " ")
                                        .font(style.text(9, pair.offset == highlight ? .bold : .regular))
                                        .foregroundStyle(pair.offset == highlight ? style.primary : style.secondary)
                                        .lineLimit(1)
                                        .fixedSize()
                                }
                        }
                    }
                }
                .frame(height: 11)
            }
        }
    }

    /// Up to eight labels: all of them, or one in two (three…) when they are wider than their bar (« T1 24 », « janv. » in
    /// half a medium widget). More: one in three.
    private func labelStep(pitch: CGFloat) -> Int {
        guard labels.count <= 8 else { return 3 }
        // Three points between two labels, so that they never touch.
        let widest = (labels.map { ChartText.width($0, size: 9) }.max() ?? 0) + 3
        guard pitch > 0, widest > pitch else { return 1 }
        return min(labels.count, Int((widest / pitch).rounded(.up)))
    }

    private func showsLabel(_ index: Int, step: Int) -> Bool {
        if index == highlight { return true }
        // Up to eight, counted from the highlighted one, or from the last (the most recent).
        guard labels.count > 8 else { return abs(index - (highlight ?? labels.count - 1)) % step == 0 }
        // One in three, never against the highlighted day (« 12 » over « 13 »).
        return index % step == 0 && abs(index - (highlight ?? -9)) >= step
    }

    @ViewBuilder private func bar(isHighlight: Bool, radius: CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if style.options.chartFill || isHighlight {
            shape.fill(isHighlight ? style.chart : style.chart.opacity(0.35))
        } else {
            shape.strokeBorder(style.chart.opacity(0.7), lineWidth: 1)
        }
    }
}

struct LineChart: View {
    let values: [Double]
    let style: ResolvedStyle

    var body: some View {
        ZStack {
            if style.options.chartFill {
                SparklineShape(values: values, closed: true)
                    .fill(LinearGradient(colors: [style.chart.opacity(0.28), style.chart.opacity(0.02)], startPoint: .top, endPoint: .bottom))
            }
            SparklineShape(values: values)
                .stroke(style.chart, style: StrokeStyle(lineWidth: 2 * CGFloat(style.options.chartThickness), lineCap: .round, lineJoin: .round))
        }
    }
}

struct SegmentsChart: View {
    let segments: [TileSegment]
    let showsLegend: Bool
    let style: ResolvedStyle
    /// A strip too small for the full legend: the names on one line (no percentages).
    var inline = false
    var legendLimit = 5
    /// The largest parts are named (in the order of the bar), not the first ones.
    var namesLargest = false

    /// The parts of the legend, by their place in the bar (it gives their color).
    static func named(_ segments: [TileSegment], limit: Int, largest: Bool) -> [Int] {
        guard largest else { return Array(segments.indices.prefix(limit)) }
        return segments.indices.sorted { (segments[$0].value, -$0) > (segments[$1].value, -$1) }.prefix(limit).sorted()
    }

    var body: some View {
        let total = max(segments.reduce(0) { $0 + max(0, $1.value) }, 0.000_1)
        VStack(alignment: .leading, spacing: inline ? 5 : 8) {
            GeometryReader { geo in
                HStack(spacing: 2) {
                    ForEach(Array(segments.enumerated()), id: \.offset) { pair in
                        Rectangle()
                            .fill(style.partColor(pair.element.colorHex, at: pair.offset))
                            .frame(width: max(2, (geo.size.width - CGFloat(segments.count) * 2) * CGFloat(max(0, pair.element.value) / total)))
                    }
                    Spacer(minLength: 0)
                }
                .clipShape(RoundedRectangle(cornerRadius: style.radius(5 * CGFloat(style.options.chartThickness)), style: .continuous))
            }
            .frame(height: 10 * CGFloat(style.options.chartThickness))
            if showsLegend && inline {
                HStack(spacing: 6) {
                    ForEach(Array(segments.prefix(3).enumerated()), id: \.offset) { pair in
                        HStack(spacing: 3) {
                            Circle().fill(style.partColor(pair.element.colorHex, at: pair.offset)).frame(width: 6, height: 6)
                            Text(pair.element.label)
                                .font(style.text(9))
                                .foregroundStyle(style.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.6)
                        }
                    }
                    Spacer(minLength: 0)
                }
            } else if showsLegend {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Self.named(segments, limit: legendLimit, largest: namesLargest), id: \.self) { index in
                        HStack(spacing: 6) {
                            Circle().fill(style.partColor(segments[index].colorHex, at: index)).frame(width: 7, height: 7)
                            Text(segments[index].label)
                                .font(style.text(11))
                                .foregroundStyle(style.primary)
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            Text(Fmt.percent(max(0, segments[index].value) / total))
                                .font(style.text(11, .semibold).monospacedDigit())
                                .foregroundStyle(style.secondary)
                        }
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

struct WeekStrip: View {
    let days: [Bool?]
    /// A dot in this color on the days with something in the Apple calendar (« Ma semaine »).
    var marks: [String?] = []
    let showsLabels: Bool
    let style: ResolvedStyle

    var body: some View {
        let symbols = DateMath.weekdaySymbols()
        HStack(spacing: 4) {
            ForEach(Array(days.prefix(7).enumerated()), id: \.offset) { pair in
                VStack(spacing: 3) {
                    ZStack {
                        let shape = RoundedRectangle(cornerRadius: style.options.shape == .square ? 3 : 999, style: .continuous)
                        if pair.element == true {
                            shape.textBackdrop(style.chart, isAccented: style.isAccented, isProminent: true)
                            Image(systemName: "checkmark")
                                .font(.system(size: 8, weight: .heavy))
                                .foregroundStyle(style.onAccent)
                        } else {
                            shape.fill(style.track.opacity(pair.element == nil ? 0.5 : 1))
                        }
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .overlay(alignment: .topTrailing) {
                        if let hex = marks[safe: pair.offset] ?? nil {
                            Circle()
                                .fill(style.isAccented ? style.primary : Color(hex: hex))
                                .overlay { Circle().strokeBorder(.white.opacity(0.8), lineWidth: 0.75) }
                                .frame(width: 7, height: 7)
                        }
                    }
                    if showsLabels, pair.offset < symbols.count {
                        Text(symbols[pair.offset])
                            .font(style.text(9, .medium))
                            .foregroundStyle(style.secondary)
                    }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

struct MonthDots: View {
    let days: Int
    let offset: Int
    let marked: Set<Int>
    let today: Int?
    let style: ResolvedStyle

    var body: some View {
        let cells = offset + days
        let rows = Int(ceil(Double(cells) / 7))
        GeometryReader { geo in
            let size = min(geo.size.width / 7, geo.size.height / CGFloat(max(rows, 1)))
            VStack(spacing: 0) {
                ForEach(0..<rows, id: \.self) { row in
                    HStack(spacing: 0) {
                        ForEach(0..<7, id: \.self) { column in
                            let day = row * 7 + column - offset + 1
                            ZStack {
                                if day >= 1 && day <= days {
                                    Circle()
                                        .fill(marked.contains(day) ? style.chart : style.track)
                                        .padding(size * 0.2)
                                    if day == today {
                                        Circle()
                                            .strokeBorder(style.primary, lineWidth: 1.5)
                                            .padding(size * 0.08)
                                    }
                                }
                            }
                            .frame(width: size, height: size)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

private extension View {
    /// A chart at `height`; the week's schedule (`fills`) is at least that tall and takes all the height left.
    @ViewBuilder func chartHeight(_ height: CGFloat, fills: Bool) -> some View {
        if fills {
            frame(minHeight: height, maxHeight: .infinity).layoutPriority(1)
        } else {
            frame(height: height)
        }
    }
}

/// The week's schedule in a large widget: a column a day, each entry a block in its color, with its
/// name when the block is tall enough.
/// A week at a glance: each day with its letter and its date, the hours down the side with a line
/// across, each entry a block with its name, its room and its start time when there is room.
struct ScheduleWeek: View {
    let blocks: [ScheduleBlock]
    let today: Int?
    var dates: [Int] = []
    var firstMinute = 8 * 60
    var lastMinute = 18 * 60
    var uses24Hour = true
    let style: ResolvedStyle

    private let gutter: CGFloat = 20

    var body: some View {
        let symbols = DateMath.weekdaySymbols()
        let span = max(60, lastMinute - firstMinute)
        let step = span > 8 * 60 ? 120 : 60
        let hours = Array(stride(from: firstMinute, through: lastMinute, by: step))
        let whole = blocks.filter(\.isWholeDay)
        VStack(spacing: 4) {
            HStack(spacing: 3) {
                Color.clear.frame(width: gutter, height: 1)
                ForEach(0..<7, id: \.self) { day in
                    VStack(spacing: 0) {
                        Text(day < symbols.count ? symbols[day] : "")
                            .font(style.text(8, .medium))
                            .foregroundStyle(day == today ? style.chart : style.secondary)
                        if let date = dates[safe: day] {
                            Text("\(date)")
                                .font(style.text(11, day == today ? .bold : .semibold))
                                .foregroundStyle(day == today ? style.chart : style.primary)
                        }
                    }
                    .widgetAccentable(day == today)
                    .frame(maxWidth: .infinity)
                }
            }
            if !whole.isEmpty {
                HStack(spacing: 3) {
                    Color.clear.frame(width: gutter, height: 1)
                    ForEach(0..<7, id: \.self) { day in
                        wholeDay(whole.filter { $0.day == day })
                    }
                }
            }
            GeometryReader { proxy in
                let height = proxy.size.height
                let width = max(0, proxy.size.width - gutter - 3)
                // Six gaps of 3 points between the seven days.
                let dayWidth = max(0, (width - 18) / 7)
                ZStack(alignment: .topLeading) {
                    ForEach(hours, id: \.self) { minute in
                        let y = CGFloat(minute - firstMinute) / CGFloat(span) * height
                        Rectangle()
                            .fill(style.track)
                            .frame(width: width, height: 0.6)
                            .offset(x: gutter + 3, y: y)
                        Text(Fmt.hourMark(minute, uses24Hour: uses24Hour))
                            .font(style.text(7, .medium))
                            .foregroundStyle(style.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(width: gutter, alignment: .leading)
                            .offset(y: min(max(0, y - 5), max(0, height - 10)))
                    }
                    HStack(alignment: .top, spacing: 3) {
                        ForEach(0..<7, id: \.self) { day in
                            column(day, width: dayWidth, height: height)
                        }
                    }
                    .frame(width: width, height: height)
                    .offset(x: gutter + 3)
                }
            }
        }
    }

    /// The events of the whole day, in one line: the first one's name (« +1 » when there are others).
    @ViewBuilder private func wholeDay(_ events: [ScheduleBlock]) -> some View {
        if let first = events.first {
            Text(events.count > 1 ? "+\(events.count - 1) \(first.title)" : first.title)
                .font(.system(size: 7, weight: .bold))
                .foregroundStyle(.white)
                .lineLimit(1)
                .padding(.horizontal, 2)
                .frame(maxWidth: .infinity, minHeight: 11, maxHeight: 11, alignment: .leading)
                .background {
                    RoundedRectangle(cornerRadius: style.blockRadius(3), style: .continuous)
                        .textBackdrop(Color(hex: first.colorHex), isAccented: style.isAccented)
                }
                .accessibilityLabel(Text(events.map(Self.spoken).joined(separator: ", ")))
        } else {
            Color.clear.frame(maxWidth: .infinity, minHeight: 11, maxHeight: 11)
        }
    }

    private func column(_ day: Int, width: CGFloat, height: CGFloat) -> some View {
        let shown = blocks.filter { $0.day == day && !$0.isWholeDay }
        let places = Self.places(shown, height: height)
        return ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: style.radius(4), style: .continuous)
                .fill(style.track.opacity(day == today ? 0.9 : 0.3))
            ForEach(Array(shown.enumerated()), id: \.offset) { item in
                let block = item.element
                let blockHeight = places[item.offset].height
                let lines = Self.lines(height: blockHeight, hasRoom: block.room != nil)
                // Side by side when several share the same hours; alone, the whole column.
                let share: CGFloat = width / CGFloat(max(1, block.lanes))
                let shift: CGFloat = (CGFloat(block.lane) - CGFloat(block.lanes - 1) / 2) * share
                // Without colors, a block in its color would be a solid white shape hiding its white text.
                RoundedRectangle(cornerRadius: style.blockRadius(3), style: .continuous)
                    .textBackdrop(Color(hex: block.colorHex), isAccented: style.isAccented)
                    .frame(width: block.lanes > 1 ? max(4, share - 1) : nil, height: blockHeight)
                    .overlay(alignment: .topLeading) {
                        if lines.title > 0 {
                            VStack(alignment: .leading, spacing: 0) {
                                Text(block.title)
                                    .font(.system(size: 7, weight: .bold))
                                    .lineLimit(lines.title)
                                if lines.room, let room = block.room {
                                    Text(room)
                                        .font(.system(size: 6, weight: .semibold))
                                        .lineLimit(1)
                                }
                                if lines.time, let time = block.time {
                                    Text(time)
                                        .font(.system(size: 6, weight: .semibold))
                                        .opacity(0.85)
                                        .lineLimit(1)
                                }
                            }
                            .foregroundStyle(.white)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 2)
                            .padding(.vertical, blockHeight < 14 ? 1 : 2)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(Self.spoken(block)))
                    .offset(x: block.lanes > 1 ? shift : 0, y: places[item.offset].y)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: height, alignment: .top)
    }

    /// The height under which a block can't write its name.
    static let namedHeight: CGFloat = 11

    /// Where each block of a day is drawn. An event too short for its name (an hour of a long day, half an hour) takes
    /// `namedHeight`: events that follow each other give way by a few points, down first, then up from the bottom of the
    /// grid; none covers another. A day too full for every name keeps the exact hours.
    static func places(_ blocks: [ScheduleBlock], height: CGFloat) -> [(y: CGFloat, height: CGFloat)] {
        var tops = blocks.map { CGFloat($0.start) * height }
        var bottoms = blocks.map { CGFloat($0.end) * height }
        let order = blocks.indices.sorted { (blocks[$0].start, $0) < (blocks[$1].start, $1) }
        /// `first` ends before `second` starts, in the same part of the column (not side by side).
        func precedes(_ first: Int, _ second: Int) -> Bool {
            let a = blocks[first], b = blocks[second]
            return a.start < b.start && a.end <= b.start + 0.0001 && (a.lanes != b.lanes || a.lane == b.lane)
        }
        for index in order {
            let above = order.filter { precedes($0, index) }.map { bottoms[$0] }.max() ?? 0
            tops[index] = max(tops[index], above)
            bottoms[index] = max(bottoms[index], tops[index] + namedHeight)
        }
        for index in order.reversed() {
            let below = order.filter { precedes(index, $0) }.map { tops[$0] }.min() ?? height
            bottoms[index] = min(bottoms[index], below)
            tops[index] = min(tops[index], bottoms[index] - namedHeight)
        }
        guard tops.allSatisfy({ $0 >= -0.01 }) else {
            return blocks.map { block in
                let own = max(4, CGFloat(block.end - block.start) * height)
                return (max(0, min(CGFloat(block.start) * height, height - own)), own)
            }
        }
        return blocks.indices.map { (tops[$0], bottoms[$0] - tops[$0]) }
    }

    /// What a block writes, by its height in points (lines of 8 points for the name, 7 under it,
    /// padding included): its name from 10.5 (on two lines from 34, from 38 with its room), its room
    /// under the name from 24, its start time from 24 (from 30 under its room). Too short, it says nothing.
    static func lines(height: CGFloat, hasRoom: Bool) -> (title: Int, room: Bool, time: Bool) {
        guard height >= 10.5 else { return (0, false, false) }
        guard hasRoom, height > 24 else { return (height > 34 ? 2 : 1, false, height > 24) }
        return (height > 38 ? 2 : 1, true, height > 30)
    }

    /// What VoiceOver says of a block: its name, its start time and its room, even when the block is
    /// too short to show them.
    static func spoken(_ block: ScheduleBlock) -> String {
        [block.title, block.time, block.room].compactMap { $0 }.joined(separator: ", ")
    }
}

struct HabitGrid: View {
    let names: [String]
    let rows: [[Bool?]]
    let colors: [String]
    let style: ResolvedStyle
    /// A medium widget holds three or four habits under its title and figure, not six (the last was cut off).
    var maxRows = 6

    var body: some View {
        let symbols = DateMath.weekdaySymbols()
        VStack(spacing: 6) {
            HStack(spacing: 3) {
                Text("").frame(maxWidth: .infinity, alignment: .leading)
                ForEach(0..<7, id: \.self) { index in
                    Text(index < symbols.count ? symbols[index] : "")
                        .font(style.text(9, .medium))
                        .foregroundStyle(style.secondary)
                        .frame(width: 13)
                }
            }
            ForEach(Array(rows.prefix(max(1, maxRows)).enumerated()), id: \.offset) { pair in
                let color = style.isAccented ? style.chart : Color(hex: colors[safe: pair.offset] ?? "7FA33A")
                HStack(spacing: 3) {
                    Text(names[safe: pair.offset] ?? "")
                        .font(style.text(11))
                        .foregroundStyle(style.primary)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(Array(pair.element.prefix(7).enumerated()), id: \.offset) { day in
                        RoundedRectangle(cornerRadius: style.radius(3.5), style: .continuous)
                            .fill(day.element == true ? color : style.track.opacity(day.element == nil ? 0.45 : 1))
                            .frame(width: 13, height: 13)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }
}

struct SunArc: View {
    let progress: Double?
    let sunrise: String
    let sunset: String
    let compact: Bool
    let style: ResolvedStyle

    var body: some View {
        VStack(spacing: 4) {
            GeometryReader { geo in
                let rect = CGRect(origin: .zero, size: geo.size).insetBy(dx: 6, dy: 6)
                let center = CGPoint(x: rect.midX, y: rect.maxY)
                let radiusX = rect.width / 2
                let radiusY = rect.height
                ZStack {
                    Path { path in
                        for step in 0...40 {
                            let angle = Double.pi * (1 - Double(step) / 40)
                            let point = CGPoint(x: center.x + radiusX * CGFloat(cos(angle)), y: center.y - radiusY * CGFloat(sin(angle)))
                            if step == 0 { path.move(to: point) } else { path.addLine(to: point) }
                        }
                    }
                    .stroke(style.track, style: StrokeStyle(lineWidth: 2, dash: [3, 4]))
                    Rectangle()
                        .fill(style.track)
                        .frame(height: 1)
                        .position(x: rect.midX, y: rect.maxY)
                    if let progress {
                        let angle = Double.pi * (1 - min(1, max(0, progress)))
                        Circle()
                            .fill(style.chart)
                            .frame(width: compact ? 10 : 14, height: compact ? 10 : 14)
                            .shadow(color: style.chart.opacity(0.6), radius: 6)
                            .position(x: center.x + radiusX * CGFloat(cos(angle)), y: center.y - radiusY * CGFloat(sin(angle)))
                    }
                }
            }
            if !compact {
                HStack {
                    Label(sunrise, systemImage: "sunrise.fill")
                    Spacer()
                    Label(sunset, systemImage: "sunset.fill")
                }
                .font(style.text(11, .medium))
                .foregroundStyle(style.secondary)
                .labelStyle(.titleAndIcon)
            }
        }
    }
}

// MARK: - Lock Screen

struct TileAccessoryView: View {
    let tile: Tile
    let family: WidgetFamily
    /// False in app previews (see `TimerRing`).
    var isLive = true
    var now = Date()

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        default: inline
        }
    }

    @ViewBuilder private var circular: some View {
        if let timer = tile.timer {
            TimerRing(range: timer, symbol: tile.symbol, isLive: isLive, now: now)
        } else if let gauge = tile.gauge {
            Gauge(value: min(1, max(0, gauge))) {
                Image(systemName: tile.symbol)
            } currentValueLabel: {
                Text(tile.shortValue ?? tile.value)
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 3)
                    .privacySensitive(tile.isSensitive)
            }
            .gaugeStyle(.accessoryCircular)
            .widgetAccentable()
        } else {
            ZStack {
                AccessoryWidgetBackground()
                VStack(spacing: 0) {
                    Image(systemName: tile.symbol)
                        .font(.system(size: 13, weight: .semibold))
                    Text(tile.shortValue ?? tile.value)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                        .privacySensitive(tile.isSensitive)
                }
                .padding(4)
                .widgetAccentable()
            }
        }
    }

    /// The main action (« Série faite »…), usable right from the Lock Screen (iOS 17 interactive widgets).
    private var lockAction: TileButton? {
        // The small back arrow is never the Lock Screen's one action.
        tile.buttons.first(where: \.isProminent) ?? tile.buttons.first(where: { !$0.isIconOnly })
    }

    @ViewBuilder private var rectangular: some View {
        if !tile.lockColumns.isEmpty, tile.empty == nil {
            lockColumns
        } else {
            rectangularWithAction
        }
    }

    /// The title, then a few figures side by side, each with its bar (the macros).
    private var lockColumns: some View {
        VStack(alignment: .leading, spacing: 5) {
            Label(tile.title, systemImage: tile.symbol)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .widgetAccentable()
            HStack(alignment: .top, spacing: 8) {
                ForEach(tile.lockColumns) { column in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(column.title)
                                .font(.system(size: 11, weight: .bold))
                                .widgetAccentable()
                            Text(column.value ?? "")
                                .font(.system(size: 14, weight: .semibold, design: .rounded))
                                .privacySensitive(column.isSensitive)
                        }
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        if let progress = column.progress {
                            GeometryReader { geo in
                                ZStack(alignment: .leading) {
                                    Capsule().opacity(0.3)
                                    Capsule()
                                        .frame(width: max(4, geo.size.width * min(1, max(0, progress))))
                                        .widgetAccentable()
                                }
                            }
                            .frame(height: 4)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var rectangularWithAction: some View {
        HStack(alignment: .center, spacing: 6) {
            rectangularText
            if let button = lockAction, button.action != .scanFood && button.action != .addExpense {
                TileActionButton(action: button.action, isEnabled: isLive) {
                    Image(systemName: button.symbol)
                        .font(.system(size: 15, weight: .bold))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(.white.opacity(0.22)))
                        .widgetAccentable()
                        .accessibilityLabel(Text(button.title))
                }
            }
        }
    }

    private var rectangularText: some View {
        VStack(alignment: .leading, spacing: 1) {
            Label(tile.title, systemImage: tile.symbol)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .widgetAccentable()
            if let timer = tile.timer {
                Text(timerInterval: timer, countsDown: true)
                    .font(.system(.title3, design: .rounded).monospacedDigit())
            } else if tile.empty == nil && !tile.value.isEmpty {
                Text([tile.value, tile.unit].compactMap { $0 }.joined(separator: " "))
                    .font(.system(.body, design: .rounded).weight(.semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .privacySensitive(tile.isSensitive)
            }
            if let caption = tile.empty?.message ?? tile.caption {
                Text(caption)
                    .font(.caption)
                    .lineLimit(tile.empty == nil && !tile.value.isEmpty ? 1 : 3)
                    .minimumScaleFactor(0.75)
                    .privacySensitive(tile.isSensitive && tile.empty == nil)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var inline: some View {
        Label(tile.inline ?? "\(tile.title) · \(tile.value)\(tile.unit.map { " " + $0 } ?? "")", systemImage: tile.symbol)
            .privacySensitive(tile.isSensitive)
    }
}

/// Circular countdown for the Lock Screen. WidgetKit animates `ProgressView(timerInterval:)`, but inside
/// the app the circular style is drawn as a spinner, so previews show a gauge set at the current time.
struct TimerRing: View {
    let range: ClosedRange<Date>
    let symbol: String
    let isLive: Bool
    var now = Date()

    var body: some View {
        if isLive {
            ProgressView(timerInterval: range, countsDown: true) {
                Image(systemName: symbol)
            } currentValueLabel: {
                Text(timerInterval: range, countsDown: true)
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
            }
            .progressViewStyle(.circular)
            .widgetAccentable()
        } else {
            let total = max(1, range.upperBound.timeIntervalSince(range.lowerBound))
            let left = min(max(0, range.upperBound.timeIntervalSince(now)), total)
            Gauge(value: left / total) {
                Image(systemName: symbol)
            } currentValueLabel: {
                Text(timerInterval: range, countsDown: true)
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
            }
            .gaugeStyle(.accessoryCircularCapacity)
            .widgetAccentable()
        }
    }
}

/// A line's name and its value side by side: when both don't fit, the value gives up its width first (smaller,
/// then cut) but the name always keeps at least half the line. Before, the value never shrank and could leave its
/// name a single letter (« D… 4 × 10 · 35 kg »).
struct RowSplit: Layout {
    var gap: CGFloat = 6
    /// Both get smaller together; not where the name has a second line and the height for it.
    var sharesWidth = true

    private func finite(_ value: CGFloat) -> CGFloat { value.isFinite ? value : 0 }

    private func widths(_ width: CGFloat, _ subviews: Subviews) -> (title: CGFloat, value: CGFloat) {
        guard subviews.count > 1 else { return (width, 0) }
        let title = finite(subviews[0].sizeThatFits(.unspecified).width)
        let value = finite(subviews[1].sizeThatFits(.unspecified).width)
        let room = max(0, width - gap)
        guard room > 0 else { return (0, 0) }
        if title + value <= room { return (room - value, value) }
        // Nearly fitting: both a little smaller (the texts go down to 0.7), rather than a name cut (« BTC +2,4… »).
        let ratio = room / (title + value)
        // A short name stays whole: only the amount gives way.
        if sharesWidth, ratio >= 0.74, title > room * 0.5 { return (title * ratio, value * ratio) }
        let valueWidth = min(value, max(room - min(title, room * 0.5), room * 0.3))
        return (room - valueWidth, valueWidth)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let ideal = subviews.reduce(CGFloat(0)) { $0 + finite($1.sizeThatFits(.unspecified).width) } + (subviews.count > 1 ? gap : 0)
        // Measured without a limit (nil or infinite width), the line asks its natural width: an infinite answer
        // made SwiftUI measure again and again (the export froze, run 605).
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? ideal
        let (t, v) = widths(width, subviews)
        let heights = [subviews.first?.sizeThatFits(ProposedViewSize(width: t, height: proposal.height)).height ?? 0,
                       subviews.count > 1 ? subviews[1].sizeThatFits(ProposedViewSize(width: v, height: proposal.height)).height : 0]
        return CGSize(width: width, height: finite(heights.max() ?? 0))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (t, v) = widths(bounds.width.isFinite ? bounds.width : 0, subviews)
        subviews.first?.place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: ProposedViewSize(width: t, height: bounds.height))
        if subviews.count > 1 {
            subviews[1].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: ProposedViewSize(width: v, height: bounds.height))
        }
    }
}

extension LayoutKind {
    /// A style changes the look, never the content (PDG, 2026-12-02): a layout that would drop the lines the widget
    /// shows in its own arrangement for this size (the macros under the calories, 2026-12-02: « Focus » and « Minimal »
    /// in a small widget kept the figure alone) gives way to the vertical one, which keeps them.
    static func keepingLines(_ layout: LayoutKind, isSmall: Bool, isMedium: Bool, hasRows: Bool) -> LayoutKind {
        guard hasRows else { return layout }
        switch layout {
        case .centered, .minimal, .horizontal, .graph: return isSmall ? .vertical : layout
        case .progress: return isSmall || isMedium ? .vertical : layout
        default: return layout
        }
    }
}

/// The height of a line and the usual width of a letter in a font, for one point of its size. Read once per font.
struct FaceSize {
    var line: CGFloat = 1.2
    var letter: CGFloat = 0.52

    private static let lock = NSLock()
    nonisolated(unsafe) private static var known: [String: FaceSize] = [:]

    static func of(_ entry: FontEntry?) -> FaceSize {
        guard let entry else { return FaceSize() }
        lock.lock()
        defer { lock.unlock() }
        if let size = known[entry.id] { return size }
        var size = FaceSize()
        if let font = UIFont(name: entry.boldID ?? entry.id, size: 100) ?? UIFont(name: entry.id, size: 100) {
            let sample = "En cours 3/6 séries restantes"
            size.line = min(1.6, max(1.15, font.lineHeight / 100))
            size.letter = min(0.8, max(0.4, (sample as NSString).size(withAttributes: [.font: font]).width / CGFloat(sample.count) / 100))
        }
        known[entry.id] = size
        return size
    }
}

/// What the last widget drew, written by `TileView` for the tests: every style is compared with the widget's own
/// arrangement (`Tests/StylesKeepEverythingTests`). Off by default, and empty in Release.
enum TileProbe {
    enum Part: String { case value, caption, detail, chart, footnote }

    #if DEBUG
    nonisolated(unsafe) static var isOn = false
    nonisolated(unsafe) static var parts: Set<String> = []
    #endif

    /// A ring without a height takes its width: the tests measure the texts with a chart as short as it can be read.
    static var chartHeight: CGFloat? {
        #if DEBUG
        return isOn ? 26 : nil
        #else
        return nil
        #endif
    }

    static func note(_ part: Part) {
        #if DEBUG
        if isOn { parts.insert(part.rawValue) }
        #endif
    }

    /// The lines drawn, by their id. A grid of figures writes the caption as the name of its main one.
    static func note(_ rows: [String], caption: String?) {
        #if DEBUG
        guard isOn else { return }
        for id in rows { parts.insert(id == "value" || id == "detail" ? id : "row:" + id) }
        if caption != nil, rows.contains("value") { parts.insert(Part.caption.rawValue) }
        #endif
    }

    static func note(buttons: [TileButton]) {
        #if DEBUG
        guard isOn else { return }
        for button in buttons { parts.insert("button:" + button.title) }
        #endif
    }
}

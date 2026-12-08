import Charts
import SwiftUI

/// « Placements », the page under « Opérations et relevé » in Finances (PDG, 2026-12-06): the value of what the
/// person holds, the gain, the day's move, the split by type, the value of each placement and the list to change
/// them. Everything comes from the placements the person entered (stocks and ETFs and crypto at their live price,
/// the last price given when none is found); Ardane gives no investment advice.
struct FinancesInvestmentsPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.appStyle) private var style
    @State private var sheet: FinanceSheet?
    @State private var pendingHolding: UUID?

    /// One placement (or the « Autres » group) and what it is worth: a slice of the ring.
    private struct Slice: Identifiable {
        let id: String
        let name: String
        let value: Double
        let hex: String
    }

    /// The ring shows this many placements, then groups the rest in « Autres ».
    private static let ringLimit = 7

    /// Ads (`-screenshotInvest`, made-up portfolio and fixed prices): no price provider named under figures it did not give.
    /// Always false in Release.
    private static var hidesPriceSource: Bool {
        #if DEBUG
        return ScreenshotMode.isActive && UserDefaults.standard.object(forKey: "screenshotInvest") != nil
        #else
        return false
        #endif
    }

    /// The colour of a placement: the same in the widgets (`PlacementColors`, shared); it doesn't change when
    /// values move.
    private func hex(of holding: Holding) -> String {
        PlacementColors.hex(of: holding, in: model.portfolio.holdings)
    }

    private var currency: String { model.settings.currencyCode }
    private var palette: CristalPalette { CristalPalette.of(style.id) }

    var body: some View {
        let positions = PortfolioMath.positions(model.portfolio, prices: model.prices).sorted { $0.value > $1.value }
        let summary = PortfolioMath.summary(positions)
        MiniAppScroll {
            if positions.isEmpty {
                emptyState
            } else {
                header(summary: summary, positions: positions)
                allocationCard(positions: positions, total: summary.value)
                valueCard(positions: positions)
                holdingsList(positions: positions)
            }
            if !Self.hidesPriceSource {
                MiniFootnote(text: tr("Cours : Yahoo Finance, possiblement différés."))
            }
            MiniFootnote(text: tr("À titre informatif seulement : Ardane ne donne aucun conseil d'investissement."))
        }
        .navigationTitle(tr("Placements"))
        .navigationBarTitleDisplayMode(.large)
        .sheet(item: $sheet) { $0.editor }
        .confirmDelete($pendingHolding, title: tr("Supprimer ce placement ?"), button: tr("Supprimer le placement"),
                       message: tr("Cette action ne peut pas être annulée.")) { id in
            model.update(\.portfolio) { $0.holdings.removeAll { $0.id == id } }
        }
        .task { await model.refreshMarkets() }
    }

    // MARK: Empty

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label(tr("Aucun placement"), systemImage: "chart.pie.fill")
                .font(.headline)
            Text(tr("Ajoute tes actions, ETF, cryptos et liquidités : écris le début du nom, choisis dans la liste, puis indique combien tu as investi. Les cours se mettent à jour en direct (Yahoo Finance, CoinGecko)."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            addButton
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .miniCard()
        .accessibilityIdentifier("investments-empty")
    }

    private var addButton: some View {
        Button { sheet = .holding(Holding(kind: .etf, name: "", symbol: "", quantity: 0, costBasis: 0)) } label: {
            Label(tr("Ajouter un placement"), systemImage: "plus.circle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(palette.strong(Finances.accentHex))
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.pressable)
        .accessibilityIdentifier("investments-add")
    }

    // MARK: Header

    /// The value of the portfolio, the total gain (amount and share of what was paid) and the day's move.
    private func header(summary: PortfolioMath.Summary, positions: [PortfolioMath.Position]) -> some View {
        let gainHex = summary.gain >= 0 ? Finances.incomeHex : Finances.overHex
        return VStack(alignment: .leading, spacing: 6) {
            Text(tr("Valeur du portefeuille").uppercased())
                .font(.caption.weight(.bold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
            Text(TF.money(summary.value, currency))
                .font(.system(size: 40, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(tr("\(Fmt.signedMoney(summary.gain, currency: currency, decimals: 0)) au total"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(palette.strong(gainHex))
                if let share = summary.gainPercent {
                    Text(PriceChange.percent(share * 100))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
            }
            .monospacedDigit()
            if let change = summary.dayChangePercent {
                Text(PriceChange.text(change, PortfolioMath.period(positions),
                                      amount: Fmt.signedMoney(summary.dayChange, currency: currency, decimals: 0)))
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(palette.strong(change >= 0 ? Finances.incomeHex : Finances.overHex))
                    .monospacedDigit()
            }
            if summary.estimatedCount > 0 {
                Label(Fmt.plural(summary.estimatedCount, tr("placement"), tr("placements")) + " · " + tr("prix à renseigner"),
                      systemImage: "exclamationmark.circle")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .miniCard()
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("investments-summary")
    }

    // MARK: Charts

    /// The split of the value by placement (the seven biggest, then « Autres »): a ring and its legend, and the
    /// split by type in one line.
    private func allocationCard(positions: [PortfolioMath.Position], total: Double) -> some View {
        let valued = positions.filter { $0.value > 0 }
        var slices = valued.prefix(Self.ringLimit).map {
            Slice(id: $0.holding.id.uuidString, name: $0.holding.name, value: $0.value, hex: hex(of: $0.holding))
        }
        let rest = valued.dropFirst(Self.ringLimit).reduce(0) { $0 + $1.value }
        if rest > 0 { slices.append(Slice(id: "others", name: tr("Autres"), value: rest, hex: PlacementColors.othersHex)) }
        let byType = PortfolioMath.allocation(positions)
            .map { "\($0.kind.title) \(Fmt.percent(total > 0 ? $0.value / total : 0))" }
            .joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 10) {
            MiniSectionTitle(title: tr("Répartition"))
            VStack(alignment: .leading, spacing: 14) {
                Chart(slices) { slice in
                    SectorMark(angle: .value("Valeur", slice.value), innerRadius: .ratio(0.62), angularInset: 1.5)
                        .cornerRadius(4)
                        .foregroundStyle(palette.category(slice.hex))
                }
                .accessibilityLabel(tr("Répartition"))
                .frame(height: 170)
                VStack(spacing: 8) {
                    ForEach(slices) { slice in
                        HStack(spacing: 8) {
                            Circle().fill(palette.category(slice.hex)).frame(width: 10, height: 10)
                            Text(slice.name)
                                .font(.subheadline)
                                .lineLimit(1)
                                .minimumScaleFactor(0.8)
                            Spacer(minLength: 8)
                            Text(TF.money(slice.value, currency))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                                .lineLimit(1)
                                .layoutPriority(1)
                            Text(Fmt.percent(total > 0 ? slice.value / total : 0))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .lineLimit(1)
                                .layoutPriority(1)
                                .frame(minWidth: 44, alignment: .trailing)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                if !byType.isEmpty {
                    Text(byType)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .miniCard()
        }
        .accessibilityIdentifier("investments-allocation")
    }

    /// The value of each placement as a horizontal bar, the biggest first (the eight biggest).
    private func valueCard(positions: [PortfolioMath.Position]) -> some View {
        let shown = Array(positions.filter { $0.value > 0 }.prefix(8))
        // The axis is keyed by the unique id of the placement, so two placements with one name stay two bars.
        let names = Dictionary(uniqueKeysWithValues: shown.map { ($0.holding.id.uuidString, $0.holding.name) })
        return VStack(alignment: .leading, spacing: 10) {
            MiniSectionTitle(title: tr("Valeur par placement"))
            Chart(shown, id: \.holding.id) { position in
                BarMark(x: .value("Valeur", position.value), y: .value("Placement", position.holding.id.uuidString))
                    .foregroundStyle(palette.category(hex(of: position.holding)))
                    .cornerRadius(4)
            }
            .accessibilityLabel(tr("Valeur par placement"))
            .chartYAxis {
                AxisMarks { value in
                    AxisValueLabel {
                        if let key = value.as(String.self) {
                            Text(names[key] ?? "")
                        }
                    }
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 3)) { value in
                    AxisGridLine().foregroundStyle(palette.gridColor)
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(TF.money(amount, currency))
                        }
                    }
                }
            }
            .frame(height: CGFloat(shown.count) * 34 + 30)
            .padding(16)
            .miniCard()
        }
        .accessibilityIdentifier("investments-values")
    }

    // MARK: List

    private func holdingsList(positions: [PortfolioMath.Position]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            MiniSectionTitle(title: tr("Mon portefeuille"))
            MiniRowsCard {
                ForEach(Array(positions.enumerated()), id: \.element.holding.id) { index, position in
                    if index > 0 { MiniDivider() }
                    Button { sheet = .holding(position.holding) } label: { row(position) }
                        .buttonStyle(.pressable)
                        .accessibilityIdentifier("investments-row")
                        .contextMenu {
                            Button(role: .destructive) {
                                pendingHolding = position.holding.id
                            } label: {
                                Label(tr("Supprimer"), systemImage: "trash")
                            }
                        }
                }
                MiniDivider()
                addButton
            }
        }
    }

    private func row(_ position: PortfolioMath.Position) -> some View {
        let holding = position.holding
        let tint = palette.category(hex(of: holding))
        let icon = Image(systemName: symbol(holding.kind))
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 36, height: 36)
            .background(tint.opacity(0.14), in: Circle())
            .accessibilityHidden(true)
        let title = Text(holding.name)
            .font(.body.weight(.semibold))
            .foregroundStyle(.primary)
        let lines = VStack(alignment: .leading, spacing: 2) {
            Text(detail(holding))
                .font(.caption)
                .foregroundStyle(.secondary)
            if let since = sinceText(holding) {
                Text(since)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        let amounts = VStack(alignment: .trailing, spacing: 2) {
            Text(TF.money(position.value, currency))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.primary)
                .monospacedDigit()
            gainLine(position)
        }
        // Side by side when it all fits; otherwise (long name, large text) the figures go under the name.
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                icon
                VStack(alignment: .leading, spacing: 2) {
                    title.lineLimit(1)
                    lines.lineLimit(1)
                }
                Spacer(minLength: 8)
                amounts.lineLimit(1)
            }
            HStack(alignment: .top, spacing: 12) {
                icon
                VStack(alignment: .leading, spacing: 4) {
                    title.lineLimit(2)
                    lines
                    VStack(alignment: .leading, spacing: 2) {
                        Text(TF.money(position.value, currency))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.primary)
                            .monospacedDigit()
                        gainLine(position)
                    }
                }
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// « 50,49 parts · Actions »: the number of parts (four decimals at most) and the type.
    private func detail(_ holding: Holding) -> String {
        guard holding.kind != .cash else { return holding.kind.title }
        let quantity = TF.quantity(holding.quantity)
        let amount: String
        if holding.kind == .crypto {
            amount = quantity
        } else {
            let one = Localization.isFrench ? holding.quantity <= 1 : holding.quantity == 1
            amount = one ? tr("\(quantity) part") : tr("\(quantity) parts")
        }
        return "\(amount) · \(holding.kind.title)"
    }

    /// « depuis le 3 mars 2025 » when the purchase day is known (on its own line).
    private func sinceText(_ holding: Holding) -> String? {
        guard holding.kind != .cash, let date = holding.purchaseDate else { return nil }
        return tr("depuis le \(Fmt.format(date, template: "dMMMyyyy"))")
    }

    /// The gain of a placement; « prix à renseigner » when its price is unknown (the gain would measure nothing);
    /// nothing for cash.
    @ViewBuilder
    private func gainLine(_ position: PortfolioMath.Position) -> some View {
        if position.isEstimated {
            Text(tr("prix à renseigner"))
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        } else if position.holding.kind != .cash {
            let share = position.holding.costBasis > 0 ? "  " + PriceChange.percent(position.gain / position.holding.costBasis * 100) : ""
            Text(Fmt.signedMoney(position.gain, currency: currency, decimals: 0) + share)
                .font(.caption)
                .foregroundStyle(palette.strong(position.gain >= 0 ? Finances.incomeHex : Finances.overHex))
                .monospacedDigit()
                .lineLimit(1)
        }
    }

    private func symbol(_ kind: AssetKind) -> String {
        switch kind {
        case .stock: "chart.line.uptrend.xyaxis"
        case .etf: "chart.pie.fill"
        case .crypto: "bitcoinsign.circle.fill"
        case .cash: "banknote.fill"
        }
    }
}

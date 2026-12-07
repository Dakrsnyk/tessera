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

    /// One type of placement and what it is worth (a slice of the ring).
    private struct Slice: Identifiable {
        let kind: AssetKind
        let value: Double
        var id: AssetKind { kind }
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
            MiniFootnote(text: tr("Cours : Yahoo Finance, possiblement différés."))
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

    /// The split of the value by type (actions, ETF, crypto, cash): a ring and its legend.
    private func allocationCard(positions: [PortfolioMath.Position], total: Double) -> some View {
        let slices = PortfolioMath.allocation(positions).map { Slice(kind: $0.kind, value: $0.value) }
        return VStack(alignment: .leading, spacing: 10) {
            MiniSectionTitle(title: tr("Répartition"))
            VStack(alignment: .leading, spacing: 14) {
                Chart(slices) { slice in
                    SectorMark(angle: .value("Valeur", slice.value), innerRadius: .ratio(0.62), angularInset: 1.5)
                        .cornerRadius(4)
                        .foregroundStyle(palette.category(slice.kind.colorHex))
                }
                .accessibilityLabel(tr("Répartition"))
                .frame(height: 170)
                VStack(spacing: 8) {
                    ForEach(slices) { slice in
                        HStack(spacing: 8) {
                            Circle().fill(palette.category(slice.kind.colorHex)).frame(width: 10, height: 10)
                            Text(slice.kind.title).font(.subheadline)
                            Spacer(minLength: 8)
                            Text(TF.money(slice.value, currency))
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .monospacedDigit()
                            Text(Fmt.percent(total > 0 ? slice.value / total : 0))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                                .frame(minWidth: 44, alignment: .trailing)
                        }
                        .accessibilityElement(children: .combine)
                    }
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
        return VStack(alignment: .leading, spacing: 10) {
            MiniSectionTitle(title: tr("Valeur par placement"))
            Chart(shown, id: \.holding.id) { position in
                BarMark(x: .value("Valeur", position.value), y: .value("Placement", position.holding.name))
                    .foregroundStyle(palette.category(position.holding.kind.colorHex))
                    .cornerRadius(4)
            }
            .accessibilityLabel(tr("Valeur par placement"))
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
        let tint = palette.category(holding.kind.colorHex)
        return HStack(spacing: 12) {
            Image(systemName: symbol(holding.kind))
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(tint.opacity(0.14), in: Circle())
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(holding.name)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(detail(holding))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 2) {
                Text(TF.money(position.value, currency))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .monospacedDigit()
                    .lineLimit(1)
                gainLine(position)
            }
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    /// « 12,5 · Action », followed by « depuis le 3 mars 2025 » when the purchase day is known.
    private func detail(_ holding: Holding) -> String {
        var text = "\(TF.quantity(holding.quantity)) · \(holding.kind.title)"
        if holding.kind != .cash, let date = holding.purchaseDate {
            text += " · " + tr("depuis le \(Fmt.format(date, template: "dMMMyyyy"))")
        }
        return text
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

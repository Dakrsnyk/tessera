import Foundation

enum MoneyTiles {
    static let disclaimer = tr("À titre informatif, pas un conseil financier.")

    static func make(_ context: RenderContext) -> Tile {
        let now = context.date
        let data = context.payload.domains
        let currency = context.settings.currencyCode
        let target = context.options.targetID
        let clock = PriceClock(now: now, uses24Hour: context.settings.uses24HourClock)
        switch context.design.kind {
        case .budgetLeft: return budgetLeft(data.budget, now: now, currency: currency, knowsBudget: data.knows(.monthlyBudget), isLarge: context.isLarge)
        case .spendingByCategory: return byCategory(data.budget, now: now, currency: currency, isLarge: context.isLarge)
        case .billsUpcoming: return bills(data.budget, now: now, currency: currency, isLarge: context.isLarge)
        case .savingsGoal: return savings(data.budget, target: target, now: now, currency: currency, isLarge: context.isLarge)
        case .netWorth: return netWorth(data.budget, now: now, currency: currency, isLarge: context.isLarge)
        case .balance: return balance(data.budget, now: now, currency: currency, isLarge: context.isLarge)
        case .subscriptions: return subscriptions(data.budget, currency: currency, isLarge: context.isLarge)
        case .quickExpense: return quickExpense(data.budget, now: now, currency: currency, knowsBudget: data.knows(.monthlyBudget), isLarge: context.isLarge)
        case .portfolio: return portfolio(data, currency: currency, clock: clock, isLarge: context.isLarge)
        case .investments: return investments(data, currency: currency, clock: clock, isSmall: context.isSmall, isLarge: context.isLarge)
        case .allocation: return allocation(data, currency: currency, isLarge: context.isLarge)
        case .topMover: return topMover(data, currency: currency, clock: clock, isLarge: context.isLarge)
        case .watchlist: return watchlist(data, currency: context.settings.cryptoCurrency.uppercased(), clock: clock, isSmall: context.isSmall, isLarge: context.isLarge)
        case .marketOverview: return market(data, currency: context.settings.cryptoCurrency.uppercased(), clock: clock, isLarge: context.isLarge)
        default: return TileFactory.placeholder(context.design.kind)
        }
    }

    /// A line or bars chart says something only when its values differ; a flat one is left out.
    static func varies(_ values: [Double]) -> Bool {
        guard let low = values.min(), let high = values.max() else { return false }
        return high - low > 0.005
    }

    // MARK: Budget

    static func budgetLeft(_ state: BudgetState, now: Date, currency: String, knowsBudget: Bool = true, isLarge: Bool = false) -> Tile {
        let spent = BudgetMath.spentThisMonth(state, at: now)
        guard knowsBudget else {
            // No budget given: what was spent, never a remainder of a made-up budget.
            var tile = Tile(title: tr("Dépenses du mois"), symbol: "creditcard")
            tile.value = TF.money(spent, currency)
            tile.caption = tr("dépensés ce mois-ci")
            tile.detail = tr("Budget mensuel à définir dans Ardane")
            tile.rows = BudgetMath.byCategory(state, in: BudgetMath.monthInterval(now), now: now).prefix(isLarge ? 8 : 4).map { item in
                TileRow(id: item.name, title: item.name, value: TF.money(item.amount, currency), colorHex: item.colorHex)
            }
            tile.shortValue = TF.money(spent, currency)
            tile.inline = tr("Dépensé \(TF.money(spent, currency))")
            return tile
        }
        let remaining = BudgetMath.remaining(state, at: now)
        let budget = max(1, state.monthlyBudget)
        var tile = Tile(title: tr("Reste du mois"), symbol: "creditcard")
        tile.value = TF.money(remaining, currency)
        tile.trend = remaining < 0 ? false : nil
        tile.caption = remaining >= 0 ? tr("soit \(TF.money(BudgetMath.perDayLeft(state, at: now), currency)) par jour") : tr("au-dessus du budget")
        tile.detail = tr("Dépensé : \(TF.money(spent, currency)) sur \(TF.money(budget, currency))")
        tile.visual = .bar(spent / budget)
        // The categories that weigh on what is left; a large widget adds the days still to go.
        tile.rows = BudgetMath.byCategory(state, in: BudgetMath.monthInterval(now), now: now).prefix(isLarge ? 7 : 4).map { item in
            TileRow(id: item.name, title: item.name, value: TF.money(item.amount, currency), colorHex: item.colorHex)
        }
        if isLarge {
            let daysLeft = BudgetMath.daysLeftInMonth(now)
            tile.rows.append(TileRow(id: "days", title: tr("Jours restants"), value: "\(daysLeft)", symbol: "calendar"))
        }
        tile.gauge = max(0, 1 - spent / budget)
        tile.shortValue = TF.money(remaining, currency)
        tile.inline = tr("Reste \(TF.money(remaining, currency))")
        return tile
    }

    static func byCategory(_ state: BudgetState, now: Date, currency: String, isLarge: Bool = false) -> Tile {
        let items = BudgetMath.byCategory(state, in: BudgetMath.monthInterval(now), now: now)
        guard !items.isEmpty else { return .empty(tr("Dépenses"), symbol: "chart.bar.doc.horizontal", message: tr("Note tes dépenses dans Ardane, espace Budget.")) }
        let total = items.reduce(0) { $0 + $1.amount }
        var tile = Tile(title: tr("Dépenses du mois"), symbol: "chart.bar.doc.horizontal")
        tile.value = TF.money(total, currency)
        tile.caption = tr("\(Fmt.month(now)) · \(items.count) catégories")
        // Only a large widget has the width for the whole sentence; cut short, it would compare with the whole month.
        if isLarge { tile.detail = monthComparison(state, now: now, currency: currency) }
        tile.visual = .segments(items.prefix(isLarge ? 8 : 6).map { TileSegment(label: $0.name, value: $0.amount, colorHex: $0.colorHex) })
        tile.rows = items.prefix(isLarge ? 8 : 6).map { item -> TileRow in
            let limit = item.category?.monthlyLimit ?? 0
            return TileRow(
                id: item.name, title: item.name,
                value: TF.money(item.amount, currency),
                detail: limit > 0 ? tr("sur \(TF.money(limit, currency))") : nil,
                colorHex: item.colorHex,
                progress: limit > 0 ? item.amount / limit : nil
            )
        }
        tile.inline = tr("\(TF.money(total, currency)) ce mois-ci")
        return tile
    }

    static func bills(_ state: BudgetState, now: Date, currency: String, isLarge: Bool = false) -> Tile {
        let upcoming = BudgetMath.upcomingBills(state, at: now, within: 31)
        guard let next = upcoming.first else { return .empty(tr("Factures"), symbol: "doc.text", message: tr("Ajoute tes factures dans Ardane, espace Budget.")) }
        let total = upcoming.reduce(0) { $0 + $1.bill.amount }
        var tile = Tile(title: tr("Factures à venir"), symbol: "doc.text")
        tile.value = TF.money(next.bill.amount, currency, decimals: 2)
        tile.caption = "\(next.bill.name) · \(TF.relativeDay(next.due, from: now))"
        tile.detail = tr("30 prochains jours : \(TF.money(total, currency))")
        tile.rows = upcoming.prefix(isLarge ? 8 : 5).map { item in
            TileRow(id: item.bill.id.uuidString, title: item.bill.name, value: TF.money(item.bill.amount, currency, decimals: 2), detail: item.days <= 7 ? TF.relativeDay(item.due, from: now).capitalizedFirst : Fmt.shortDay(item.due), symbol: item.bill.symbol, isHighlighted: item.days <= 2)
        }
        tile.compactRows = true
        tile.inline = "\(next.bill.name) \(TF.relativeDay(next.due, from: now))"
        return tile
    }

    static func savings(_ state: BudgetState, target: String?, now: Date, currency: String, isLarge: Bool = false) -> Tile {
        guard let goal = state.goals.first(where: { $0.id.uuidString == target }) ?? state.goals.first else {
            return .empty(tr("Épargne"), symbol: "banknote", message: tr("Crée un objectif d'épargne dans Ardane, espace Budget."))
        }
        var tile = Tile(title: goal.name, symbol: "banknote")
        tile.value = Fmt.percent(goal.progress)
        tile.caption = tr("\(TF.money(goal.saved, currency)) sur \(TF.money(goal.target, currency))")
        let left = max(0, goal.target - goal.saved)
        var perMonth: Double?
        if let deadline = goal.deadline, left > 0 {
            let months = max(1, DateMath.calendar.dateComponents([.month], from: now, to: deadline).month ?? 1)
            perMonth = left / Double(months)
            tile.detail = tr("\(TF.money(left / Double(months), currency)) par mois jusqu'au \(Fmt.format(deadline, template: "dMMMMyyyy"))")
        } else {
            tile.detail = left == 0 ? tr("Objectif atteint") : tr("Reste \(TF.money(left, currency))")
        }
        tile.visual = .ring(goal.progress)
        // This goal only (other goals are other widgets): what is left and the pace to reach it; a large widget adds the whole count.
        var rows: [TileRow] = []
        if isLarge { rows.append(TileRow(id: "saved", title: tr("Épargné"), value: TF.money(goal.saved, currency), symbol: "banknote", isSensitive: true)) }
        if isLarge { rows.append(TileRow(id: "target", title: tr("Objectif"), value: TF.money(goal.target, currency), symbol: "target", isSensitive: true)) }
        if left > 0 { rows.append(TileRow(id: "left", title: tr("Reste à épargner"), value: TF.money(left, currency), symbol: "arrow.up.right", isSensitive: true)) }
        if let perMonth { rows.append(TileRow(id: "permonth", title: tr("Par mois"), value: TF.money(perMonth, currency), symbol: "calendar", isSensitive: true)) }
        if isLarge, let deadline = goal.deadline {
            rows.append(TileRow(id: "deadline", title: tr("Échéance"), value: Fmt.format(deadline, template: "dMMMMyyyy"), symbol: "flag"))
        }
        tile.rows = rows
        tile.gauge = goal.progress
        tile.shortValue = Fmt.percent(goal.progress)
        tile.inline = "\(goal.name) · \(Fmt.percent(goal.progress))"
        return tile
    }

    static func netWorth(_ state: BudgetState, now: Date, currency: String, isLarge: Bool = false) -> Tile {
        guard !state.accounts.isEmpty else { return .empty(tr("Valeur nette"), symbol: "building.columns", message: tr("Ajoute tes comptes et tes dettes dans Ardane, espace Budget.")) }
        let worth = BudgetMath.netWorth(state)
        var tile = Tile(title: tr("Valeur nette"), symbol: "building.columns")
        tile.value = TF.money(worth, currency)
        let history = state.netWorthHistory.map(\.value)
        if let evolution = netWorthEvolution(state, worth: worth, now: now, currency: currency) {
            tile.caption = evolution.text
            tile.trend = evolution.trend
        } else {
            tile.caption = tr("actifs moins dettes")
        }
        let assets = state.accounts.filter { !$0.isLiability }.reduce(0) { $0 + $1.balance }
        let debts = state.accounts.filter(\.isLiability).reduce(0) { $0 + $1.balance }
        tile.detail = tr("Actifs \(TF.money(assets, currency)) · Dettes \(TF.money(debts, currency))")
        if history.count >= 2, varies(history) { tile.visual = .line(Array(history.suffix(60))) }
        if isLarge {
            // The accounts behind the figure, the biggest first; the split above already says assets and debts.
            tile.rows = state.accounts.sorted { $0.balance > $1.balance }.prefix(6).map { account in
                TileRow(id: account.id.uuidString, title: account.name, value: (account.isLiability ? "−" : "") + TF.money(account.balance, currency),
                        detail: account.isLiability ? tr("dette") : nil, isSensitive: true)
            }
        }
        tile.inline = tr("Valeur nette \(TF.money(worth, currency))")
        return tile
    }

    /// « Solde »: the account's balance today, counted like the « Solde » figure of the Budget mini-app (from the
    /// « Solde de départ » when there is one, otherwise from zero at the start of the month), its move since the
    /// 1st and its line over the month.
    static func balance(_ state: BudgetState, now: Date, currency: String, isLarge: Bool = false) -> Tile {
        let symbol = "chart.line.uptrend.xyaxis"
        let hasData = state.openingBalance != nil || !state.expenses.isEmpty || !state.incomes.isEmpty
            || !state.fixedFlows.isEmpty || !state.bills.isEmpty
        guard hasData else {
            return .empty(tr("Solde"), symbol: symbol, message: tr("Note ton solde de départ, tes revenus et tes dépenses dans Ardane, espace Budget."))
        }
        let month = BudgetMath.monthInterval(now)
        let points = BudgetMath.balanceHistory(state, from: month.start, now: now)
        let current = points.last?.balance ?? 0
        let atStart = BudgetMath.balance(atStartOf: month.start, state, now: now)
        let monthSoFar = DateInterval(start: month.start, end: max(month.start, now))
        let earned = BudgetMath.earned(state, in: monthSoFar, now: now)
        let spent = BudgetMath.spent(state, in: monthSoFar, now: now)
        func signed(_ value: Double) -> String { (value < 0 ? "−" : "") + TF.money(abs(value), currency) }

        var tile = Tile(title: tr("Solde"), symbol: symbol)
        tile.value = signed(current)
        tile.trend = current < 0 ? false : nil
        let change = current - atStart
        tile.caption = abs(change) >= 1 ? tr("\(Fmt.signedMoney(change, currency: currency, decimals: 0)) ce mois-ci") : tr("aujourd'hui")
        tile.detail = tr("Revenus \(TF.money(earned, currency)) · Dépenses \(TF.money(spent, currency))")
        if points.count >= 2, varies(points.map(\.balance)) { tile.visual = .line(points.map(\.balance)) }
        tile.rows = [
            TileRow(id: "start", title: tr("Début du mois"), value: signed(atStart), symbol: "calendar"),
            TileRow(id: "in", title: tr("Revenus"), value: "+" + TF.money(earned, currency), symbol: "arrow.down.left"),
            TileRow(id: "out", title: tr("Dépenses"), value: (spent > 0 ? "−" : "") + TF.money(spent, currency), symbol: "arrow.up.right"),
        ]
        if isLarge, points.count >= 2, let low = points.map(\.balance).min() {
            tile.rows.append(TileRow(id: "low", title: tr("Point le plus bas"), value: signed(low), symbol: "arrow.down.to.line"))
        }
        if state.openingBalance == nil {
            tile.footnote = tr("Sans solde de départ, le calcul part de zéro au début du mois.")
        }
        tile.shortValue = signed(current)
        tile.inline = tr("Solde \(signed(current))")
        return tile
    }

    /// The month's spending against last month's up to the same day (« 45 $ de plus que le mois dernier
    /// à la même date »). Only when expenses were already noted when last month began: a month noted
    /// from its middle on, or holding only the bills, would make the comparison lie.
    static func monthComparison(_ state: BudgetState, now: Date, currency: String) -> String? {
        let monthStart = BudgetMath.monthInterval(now).start
        guard let lastMonth = DateMath.calendar.date(byAdding: .month, value: -1, to: monthStart),
              let firstDayEnd = DateMath.calendar.date(byAdding: .day, value: 1, to: lastMonth),
              state.expenses.contains(where: { $0.date < firstDayEnd }) else { return nil }
        let comparison = BudgetMath.monthToDate(state, at: now)
        let difference = comparison.current - comparison.previous
        guard comparison.previous > 0, abs(difference) >= 1 else { return nil }
        let amount = TF.money(abs(difference), currency)
        return difference > 0 ? tr("\(amount) de plus que le mois dernier à la même date") : tr("\(amount) de moins que le mois dernier à la même date")
    }

    /// The net worth's move since the oldest value of the last 31 days. « sur 30 jours » only when the
    /// history goes back that far; a younger history gives its first day; nothing before a day has passed.
    static func netWorthEvolution(_ state: BudgetState, worth: Double, now: Date, currency: String) -> (text: String, trend: Bool?)? {
        guard let first = state.netWorthHistory.first(where: { now.timeIntervalSince($0.date) <= 31 * 86_400 }),
              !DateMath.isSameDay(first.date, now), first.date < now else { return nil }
        let change = worth - first.value
        let amount = Fmt.signedMoney(change, currency: currency, decimals: 0)
        let trend: Bool? = abs(change) < 0.5 ? nil : change > 0
        if now.timeIntervalSince(first.date) >= 27 * 86_400 {
            return (tr("\(amount) sur 30 jours"), trend)
        }
        let day = Fmt.format(first.date, template: "dMMM")
        let since = tr("Depuis le \(day)")
        return ("\(since) · \(amount)", trend)
    }

    static func subscriptions(_ state: BudgetState, currency: String, isLarge: Bool = false) -> Tile {
        let subs = state.bills.filter(\.isSubscription)
        guard !subs.isEmpty else { return .empty(tr("Abonnements"), symbol: "repeat.circle", message: tr("Ajoute tes abonnements dans Ardane, espace Budget.")) }
        let monthly = BudgetMath.subscriptionsMonthly(state)
        var tile = Tile(title: tr("Abonnements"), symbol: "repeat.circle")
        tile.value = TF.money(monthly, currency, decimals: 2)
        tile.unit = "/mois"
        tile.caption = tr("\(Fmt.plural(subs.count, tr("abonnement"), tr("abonnements"))) · \(TF.money(monthly * 12, currency))/an")
        tile.rows = subs.sorted { $0.monthlyCost > $1.monthlyCost }.prefix(isLarge ? 8 : 5).map { bill in
            TileRow(id: bill.id.uuidString, title: bill.name, value: TF.money(bill.monthlyCost, currency, decimals: 2), symbol: bill.symbol)
        }
        tile.inline = tr("Abonnements \(TF.money(monthly, currency))/mois")
        return tile
    }

    static func quickExpense(_ state: BudgetState, now: Date, currency: String, knowsBudget: Bool = true, isLarge: Bool = false) -> Tile {
        let today = BudgetMath.spentToday(state, at: now)
        var tile = Tile(title: tr("Dépense rapide"), symbol: "cart.badge.plus")
        tile.value = TF.money(today, currency, decimals: 2)
        tile.caption = tr("dépensé aujourd'hui")
        // One button for any expense (the habitual ones are no longer listed; their intent and model stay for widgets already placed).
        tile.buttons = [TileButton(title: tr("Ajouter une dépense"), symbol: "plus", action: .addExpense, isProminent: true)]
        tile.detail = knowsBudget ? tr("Reste du mois : \(TF.money(BudgetMath.remaining(state, at: now), currency))")
            : tr("Dépensé ce mois-ci : \(TF.money(BudgetMath.spentThisMonth(state, at: now), currency))")
        return tile
    }

    // MARK: Investing

    /// The small print of a widget showing prices: when they were read (« Cours de 14:05 ») and where
    /// from, then the disclaimer where there is room for it (a medium widget keeps two short lines).
    static func priceNote(_ date: Date?, source: String? = nil, clock: PriceClock, isLarge: Bool) -> String {
        var parts = [date.map(clock.asOf), source].compactMap { $0 }
        if isLarge || date == nil { parts.append(disclaimer) }
        return parts.joined(separator: " · ")
    }

    static func portfolio(_ data: DomainData, currency: String, clock: PriceClock = PriceClock(), isLarge: Bool = false) -> Tile {
        let positions = PortfolioMath.positions(data.portfolio, prices: data.prices)
        guard !positions.isEmpty else { return .empty(tr("Portefeuille"), symbol: "chart.line.uptrend.xyaxis", message: tr("Ajoute tes placements dans Ardane, Finances › Placements.")) }
        let summary = PortfolioMath.summary(positions)
        var tile = Tile(title: tr("Portefeuille"), symbol: "chart.line.uptrend.xyaxis")
        tile.value = TF.money(summary.value, currency)
        let percent = summary.gainPercent.map { " (\(Fmt.signedPercent($0 * 100)))" } ?? ""
        let total = tr("\(Fmt.signedMoney(summary.gain, currency: currency, decimals: 0))\(percent) au total")
        if let dayPercent = summary.dayChangePercent {
            // The day's move first, as the prices go; the total gain below it.
            let amount = Fmt.signedMoney(summary.dayChange, currency: currency, decimals: 0)
            tile.caption = PriceChange.text(dayPercent, PortfolioMath.period(positions), amount: amount)
            tile.detail = total
            tile.trend = PriceChange.trend(dayPercent)
        } else {
            tile.caption = total
            tile.trend = summary.gain >= 0
        }
        let history = data.portfolio.history.map(\.value)
        if history.count >= 2, varies(history) { tile.visual = .line(Array(history.suffix(60))) }
        // The colour of each placement is the one of the Placements page (`PlacementColors`).
        let colors = PlacementColors.assignment(for: data.portfolio.holdings)
        tile.rows = positions.sorted { $0.value > $1.value }.prefix(isLarge ? 8 : 5).map { position in
            TileRow(
                id: position.holding.id.uuidString,
                title: position.holding.name,
                value: TF.money(position.value, currency),
                // No price at all: counted at what was paid, and said so rather than shown as a measured gain.
                detail: position.isEstimated ? tr("prix à renseigner") : position.change24h.map { PriceChange.text($0, position.period, arrow: false) },
                colorHex: colors[position.holding.id] ?? position.holding.kind.colorHex
            )
        }
        tile.footnote = priceNote(data.prices.fetchedAt, clock: clock, isLarge: isLarge)
        if summary.estimatedCount > 0 {
            tile.footnote = [tile.footnote, tr("Sans prix : compté au prix payé")].compactMap { $0 }.joined(separator: " · ")
        }
        tile.inline = tr("Portefeuille \(TF.money(summary.value, currency))")
        return tile
    }

    /// « Placements » (the widget of Finances › Placements): the value of everything held, the gain since the purchase,
    /// and one colour per placement, the same as on the page. Small: the figure, the gain and the bar of the parts
    /// (from two valued placements); medium and large add the biggest placements as lines (« prix à renseigner »
    /// when a placement has no price), large the note of the prices.
    static func investments(_ data: DomainData, currency: String, clock: PriceClock = PriceClock(), isSmall: Bool = false, isLarge: Bool = false) -> Tile {
        let symbol = "chart.pie.fill"
        let positions = PortfolioMath.positions(data.portfolio, prices: data.prices).sorted { $0.value > $1.value }
        guard !positions.isEmpty else {
            return .empty(tr("Placements"), symbol: symbol, message: tr("Ajoute tes placements dans Ardane, Finances › Placements."))
        }
        let summary = PortfolioMath.summary(positions)
        let colors = PlacementColors.assignment(for: data.portfolio.holdings)
        func hex(_ position: PortfolioMath.Position) -> String { colors[position.holding.id] ?? position.holding.kind.colorHex }
        var tile = Tile(title: tr("Placements"), symbol: symbol)
        tile.value = TF.money(summary.value, currency)
        let percent = summary.gainPercent.map { " (\(Fmt.signedPercent($0 * 100)))" } ?? ""
        // A small widget hides `detail`: the caption then says since when.
        tile.caption = Fmt.signedMoney(summary.gain, currency: currency, decimals: 0) + percent + (isSmall ? " · " + tr("depuis l'achat") : "")
        tile.trend = abs(summary.gain) < 0.5 ? nil : summary.gain > 0
        tile.detail = tr("depuis l'achat")
        // A single placement would be a bar of 100 %: no chart then. The ring of the page shows the seven biggest, then « Autres ».
        let valued = positions.filter { $0.value > 0 }
        if valued.count >= 2 {
            var segments = valued.prefix(7).map { TileSegment(label: $0.holding.name, value: $0.value, colorHex: hex($0)) }
            let rest = valued.dropFirst(7).reduce(0) { $0 + $1.value }
            if rest > 0 { segments.append(TileSegment(label: tr("Autres"), value: rest, colorHex: PlacementColors.othersHex)) }
            tile.visual = .segments(segments)
        }
        // A small widget has no room for the lines (they would hide the bar): the figure, the gain and the bar.
        if !isSmall {
            tile.rows = positions.prefix(isLarge ? 8 : 4).map { position -> TileRow in
                let holding = position.holding
                let detail: String?
                if position.isEstimated {
                    detail = tr("prix à renseigner")
                } else if holding.kind != .cash, holding.costBasis > 0 {
                    detail = PriceChange.percent(position.gain / holding.costBasis * 100)
                } else {
                    detail = nil
                }
                return TileRow(id: holding.id.uuidString, title: holding.name, value: TF.money(position.value, currency), detail: detail, colorHex: hex(position))
            }
        }
        tile.footnote = priceNote(data.prices.fetchedAt, source: data.prices.fetchedAt == nil ? nil : "Yahoo Finance · CoinGecko", clock: clock, isLarge: isLarge)
        if summary.estimatedCount > 0 {
            tile.footnote = [tile.footnote, tr("Sans prix : compté au prix payé")].compactMap { $0 }.joined(separator: " · ")
        }
        tile.shortValue = TF.money(summary.value, currency)
        tile.inline = tr("Placements \(TF.money(summary.value, currency))")
        return tile
    }

    static func allocation(_ data: DomainData, currency: String, isLarge: Bool = false) -> Tile {
        let positions = PortfolioMath.positions(data.portfolio, prices: data.prices)
        let parts = PortfolioMath.allocation(positions)
        let total = parts.reduce(0) { $0 + $1.value }
        guard let largest = parts.max(by: { $0.value < $1.value }), total > 0 else {
            return .empty(tr("Répartition"), symbol: "chart.pie", message: tr("Ajoute tes placements dans Ardane, Finances › Placements."))
        }
        var tile = Tile(title: tr("Répartition"), symbol: "chart.pie")
        tile.value = Fmt.percent(largest.value / total)
        tile.caption = tr("en \(largest.kind.title.lowercased()) · total \(TF.money(total, currency))")
        // A single class would be a bar of 100 %: no chart then, the line says it.
        if parts.count >= 2 {
            tile.visual = .segments(parts.map { TileSegment(label: $0.kind.title, value: $0.value, colorHex: $0.kind.colorHex) })
        }
        tile.rows = parts.sorted { $0.value > $1.value }.prefix(isLarge ? 8 : 4).map { part in
            TileRow(id: part.kind.title, title: part.kind.title, value: Fmt.percent(part.value / total), detail: TF.money(part.value, currency),
                    colorHex: part.kind.colorHex, progress: part.value / total)
        }
        tile.footnote = disclaimer
        return tile
    }

    static func topMover(_ data: DomainData, currency: String, clock: PriceClock = PriceClock(), isLarge: Bool = false) -> Tile {
        let positions = PortfolioMath.positions(data.portfolio, prices: data.prices)
        guard let mover = PortfolioMath.topMover(positions), let change = mover.change24h else {
            return .empty(tr("Plus forte variation"), symbol: "arrow.up.arrow.down", message: tr("Les variations apparaissent pour les placements cotés en direct."))
        }
        let trend = PriceChange.trend(change)
        var tile = Tile(title: tr("Plus forte variation"), symbol: trend == false ? "arrow.down.right" : "arrow.up.right")
        tile.value = PriceChange.percent(change)
        tile.trend = trend
        tile.caption = "\(mover.holding.name) · \(mover.period.label)"
        tile.detail = tr("Ta position : \(TF.money(mover.value, currency))")
        if isLarge {
            // The next biggest moves, to see the movement of the whole portfolio around the top one.
            tile.rows = positions.filter { $0.change24h != nil && $0.holding.id != mover.holding.id }
                .sorted { abs($0.change24h ?? 0) > abs($1.change24h ?? 0) }.prefix(5).compactMap { position -> TileRow? in
                    guard let move = position.change24h else { return nil }
                    return TileRow(id: position.holding.id.uuidString, title: position.holding.name, value: PriceChange.percent(move),
                                   detail: TF.money(position.value, currency), colorHex: PriceChange.colorHex(move))
                }
        }
        tile.footnote = priceNote(data.prices.fetchedAt, clock: clock, isLarge: isLarge)
        return tile
    }

    static func watchlist(_ data: DomainData, currency: String, clock: PriceClock = PriceClock(), isSmall: Bool = false, isLarge: Bool = false) -> Tile {
        guard !data.quotes.isEmpty else {
            return .empty(tr("Liste de suivi"), symbol: "list.star", message: tr("Les cours s'affichent dès que la connexion est disponible."), emptySymbol: "wifi.slash")
        }
        var tile = Tile(title: tr("Liste de suivi"), symbol: "list.star")
        let first = data.quotes[0]
        tile.value = Fmt.price(first.price, currency: currency)
        tile.caption = "\(first.symbol) · \(PriceChange.text(first.change24h, .day24h))"
        tile.trend = PriceChange.trend(first.change24h)
        // A small widget hides the lines' details: the change goes after the symbol, the price stays on the right.
        // Three lines leave the title two lines (« BTC » over « +1,45 % »).
        tile.rows = data.quotes.prefix(isSmall ? 3 : (isLarge ? 10 : 6)).map { quote -> TileRow in
            let change = PriceChange.percent(quote.change24h)
            return TileRow(
                id: quote.id,
                title: isSmall ? "\(quote.symbol) \(change)" : quote.symbol,
                value: Fmt.price(quote.price, currency: currency),
                detail: PriceChange.text(quote.change24h, .day24h, arrow: false),
                colorHex: PriceChange.colorHex(quote.change24h)
            )
        }
        tile.compactRows = true
        if let fetched = LivePrices.oldest(data.quotes.map(\.fetchedAt)) {
            tile.footnote = "\(clock.asOf(fetched)) · CoinGecko"
        } else {
            tile.footnote = tr("Cours : CoinGecko")
        }
        tile.inline = "\(first.symbol) \(Fmt.price(first.price, currency: currency)) \(PriceChange.percent(first.change24h))"
        return tile
    }

    static func market(_ data: DomainData, currency: String, clock: PriceClock = PriceClock(), isLarge: Bool = false) -> Tile {
        guard let global = data.global else {
            return .empty(tr("Marché crypto"), symbol: "globe.americas", message: tr("Les données du marché s'affichent dès que la connexion est disponible."), emptySymbol: "wifi.slash")
        }
        var tile = Tile(title: tr("Marché crypto"), symbol: "globe.americas")
        tile.value = BigNumber.compact(global.totalMarketCap, currency: currency)
        let arrow = PriceChange.arrow(global.change24h)
        let move = [arrow, PriceChange.percent(global.change24h)].filter { !$0.isEmpty }.joined(separator: " ")
        tile.caption = tr("capitalisation · \(move) sur 24 h")
        tile.trend = PriceChange.trend(global.change24h)
        var rows = [
            TileRow(id: "btc", title: tr("Dominance BTC"), value: Fmt.percent(global.bitcoinDominance / 100, decimals: 1), progress: global.bitcoinDominance / 100),
            TileRow(id: "eth", title: tr("Dominance ETH"), value: Fmt.percent(global.ethereumDominance / 100, decimals: 1), progress: global.ethereumDominance / 100),
        ]
        for quote in data.quotes.prefix(isLarge ? 6 : 3) {
            rows.append(TileRow(id: quote.id, title: quote.symbol, value: Fmt.price(quote.price, currency: currency), detail: PriceChange.text(quote.change24h, .day24h, arrow: false)))
        }
        tile.rows = rows
        tile.footnote = priceNote(global.fetchedAt, source: "CoinGecko", clock: clock, isLarge: isLarge)
        tile.inline = tr("Marché \(PriceChange.percent(global.change24h))")
        return tile
    }
}

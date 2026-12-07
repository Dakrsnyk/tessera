import SwiftUI

/// One line of the list under the search field: a stock, an ETF or a crypto.
private struct HoldingSuggestion: Identifiable, Hashable {
    let id: String
    let name: String
    /// What is stored in the holding: the Yahoo symbol (« XEQT.TO ») or the CoinGecko id.
    let symbol: String
    /// What is shown: « XEQT.TO », « BTC ».
    let ticker: String
    /// The marketplace (« Toronto »); empty for a crypto.
    let place: String
    let kind: AssetKind

    var caption: String {
        let type = kind == .stock ? tr("Action") : kind.title
        return [ticker, place, type].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// The current price of the chosen security: as quoted, and in the currency of the person when a rate exists.
private struct HoldingPrice: Equatable {
    let native: Double
    let currency: String
    let home: Double?
}

/// The price of the chosen security on the purchase day: as quoted, and in the currency of the person when a rate exists.
private struct HoldingPastPrice: Equatable {
    let native: Double
    let currency: String
    let home: Double?
    /// The day (DateMath.dayKey) this price belongs to: a price of another day is never used.
    let day: String
}

/// What a computed number shows: parts with four decimals at most (six under 1, a small crypto amount must not be
/// rounded away), prices with two (four under 1). The stored value keeps its precision; only its display is cut.
private enum HoldingDigits {
    static func parts(_ value: Double) -> Int { abs(value) >= 1 ? 4 : 6 }
    static func price(_ value: Double) -> Int { abs(value) >= 1 ? 2 : 4 }

    /// True when `new` is only the shown (rounded) text of `old` read back: that is not an edit.
    static func isSameShown(_ new: Double, _ old: Double, digits: Int) -> Bool {
        abs(new - old) <= 0.5 / pow(10, Double(digits)) + 1e-9
    }
}

/// A number of parts, shown with at most four decimals (six under 1); typing more precision is kept.
private struct PartsRow: View {
    let title: String
    @Binding var value: Double

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", value: $value, format: .number.precision(.fractionLength(0...HoldingDigits.parts(value))).locale(Fmt.locale))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 120)
        }
    }
}

/// A price per part, shown with two decimals (four under 1); typing more precision is kept.
private struct PriceRow: View {
    let title: String
    @Binding var value: Double
    let unit: String

    var body: some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", value: $value, format: .number.precision(.fractionLength(0...HoldingDigits.price(value))).locale(Fmt.locale))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 120)
            Text(UnitText.display(unit)).foregroundStyle(Color.secondary)
        }
    }
}

/// Adds or changes a placement. A new one starts with a search: the person types the start of a name, picks the
/// security in the list (Yahoo Finance for stocks and ETFs, the local list for crypto), Ardane fetches the current
/// price, and only the amount invested is left to enter. The manual form (name, symbol, quantity, prices) stays
/// one tap away, and is what an existing placement opens.
struct HoldingEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var holding: Holding
    /// True: the search form; false: the manual form.
    @State private var useSearch: Bool
    @State private var query = ""
    @State private var suggestions: [HoldingSuggestion] = []
    @State private var isSearching = false
    @State private var searchFailed = false
    @State private var picked: HoldingSuggestion?
    /// The text put in the field by the choice, so that it doesn't start a search of its own.
    @State private var pickedQuery: String?
    @State private var price: HoldingPrice?
    @State private var priceLoading = false
    @State private var priceFailed = false
    /// Incremented at each choice from the list, so choosing the same security again reloads its price.
    @State private var pickToken = 0
    /// Once the person has typed the number of parts, Ardane stops computing it.
    @State private var quantityEdited: Bool
    /// The person typed the number of parts during this session: the new purchase day never replaces it.
    @State private var quantityTyped = false
    /// The person changed the purchase day during this session (an existing placement is not looked up when opened).
    @State private var dateTouched = false
    @State private var pendingDelete: UUID?
    /// The price on the purchase day (only when it is before today), its search and its failure.
    @State private var pastPrice: HoldingPastPrice?
    @State private var pastLoading = false
    @State private var pastFailed = false
    /// The parts and the purchase day the placement had when the editor opened (restored if the day comes back).
    @State private var originQuantity: Double
    @State private var originDay: String?

    init(holding: Holding) {
        var start = holding
        let isNew = holding.name.trimmed.isEmpty && holding.symbol.trimmed.isEmpty && holding.quantity == 0
        // A new placement starts bought today; one saved without a date keeps none until the person sets it.
        if isNew && start.purchaseDate == nil { start.purchaseDate = DateMath.startOfDay(Date()) }
        _holding = State(initialValue: start)
        _useSearch = State(initialValue: isNew)
        _quantityEdited = State(initialValue: !isNew)
        _originQuantity = State(initialValue: start.quantity)
        // Without a saved date the picker shows today, so today is the original day.
        _originDay = State(initialValue: DateMath.dayKey(start.purchaseDate ?? Date()))
    }

    private var home: String { model.settings.currencyCode }

    /// A placement already saved: it can be deleted.
    private var isExisting: Bool { model.portfolio.holdings.contains { $0.id == holding.id } }

    /// The security whose price on the purchase day is looked up: the one picked in the search, or (manual form) the
    /// symbol of the placement once the person has changed the day.
    private var pastTarget: (symbol: String, kind: AssetKind)? {
        if useSearch { return picked.map { (symbol: $0.symbol, kind: $0.kind) } }
        guard dateTouched, holding.kind != .cash, !holding.symbol.trimmed.isEmpty else { return nil }
        return (symbol: holding.symbol.trimmed, kind: holding.kind)
    }

    private var canSave: Bool { !holding.name.trimmed.isEmpty && holding.quantity > 0 }

    var body: some View {
        SheetForm(title: tr("Placement"), canSave: canSave, onSave: save) {
            if useSearch {
                searchSections
            } else {
                manualSections
            }
            if isExisting {
                Section {
                    Button(role: .destructive) {
                        pendingDelete = holding.id
                    } label: {
                        Text(tr("Supprimer le placement")).frame(maxWidth: .infinity)
                    }
                    .accessibilityIdentifier("holding-delete")
                }
            }
        }
        .confirmDelete($pendingDelete, title: tr("Supprimer ce placement ?"), button: tr("Supprimer le placement"),
                       message: tr("Cette action ne peut pas être annulée.")) { id in
            model.update(\.portfolio) { $0.holdings.removeAll { $0.id == id } }
            dismiss()
        }
        .task(id: query) { await runSearch() }
        .task(id: pickToken) { await loadPrice() }
        .task(id: pastKey) { await loadPastPrice() }
        .onChange(of: holding.costBasis) { _, _ in autoQuantity() }
        .onChange(of: holding.manualPrice) { _, _ in autoQuantity() }
        .onChange(of: holding.purchaseDate) { _, _ in autoQuantity() }
        .onChange(of: holding.symbol) { _, id in
            if !useSearch && holding.kind == .crypto { holding.name = CryptoService.info(id).name }
        }
        .onAppear {
            if !useSearch && holding.kind == .crypto && holding.symbol.isEmpty { holding.symbol = "bitcoin" }
        }
    }

    // MARK: Search form

    private var showsList: Bool { picked == nil || pickedQuery != query }

    @ViewBuilder
    private var searchSections: some View {
        Section {
            TextField(tr("Nom ou symbole"), text: $query)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier("holding-search")
            if isSearching && showsList {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(tr("Recherche…")).foregroundStyle(Color.secondary)
                }
            }
            if showsList {
                ForEach(suggestions) { suggestion in
                    Button { pick(suggestion) } label: {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(suggestion.name).foregroundStyle(Color.primary).lineLimit(2)
                            Text(suggestion.caption).font(.caption).foregroundStyle(Color.secondary).lineLimit(1)
                        }
                    }
                    .accessibilityIdentifier("holding-suggestion")
                }
                if let message = searchMessage {
                    Text(message).font(.footnote).foregroundStyle(Color.secondary)
                }
            }
        } header: {
            Text(tr("Chercher un titre"))
        } footer: {
            Text(tr("Écris le début du nom ou le symbole, puis choisis dans la liste."))
        }

        if let picked {
            Section {
                priceRow
                if priceFailed || (price != nil && price?.home == nil) {
                    PriceRow(title: tr("Dernier prix connu"), value: manualPriceBinding, unit: home)
                }
            } header: {
                Text(picked.name)
            } footer: {
                if priceFailed {
                    Text(tr("Prix indisponible pour l'instant. Indique le dernier prix connu ci-dessus."))
                } else if price != nil && price?.home == nil {
                    Text(tr("Conversion indisponible. Indique le nombre de parts ou le dernier prix connu."))
                }
            }
            Section {
                purchaseDateRow
                pastPriceRow
                NumberRow(title: tr("Montant investi"), value: $holding.costBasis, unit: home)
                PartsRow(title: holding.kind == .crypto ? tr("Quantité") : tr("Nombre de parts"), value: quantityBinding)
                gainPreview
            } footer: {
                if holding.quantity <= 0 && holding.costBasis > 0 && !priceLoading && !pastLoading && holding.manualPrice == nil {
                    Text(tr("Indique aussi le nombre de parts : le prix actuel n'est pas disponible."))
                } else if pastPrice?.home != nil {
                    Text(tr("Le nombre de parts se calcule avec le prix à la date d'achat : tu peux le corriger."))
                } else {
                    Text(tr("Le nombre de parts se calcule avec le prix actuel : tu peux le corriger."))
                }
            }
        }

        Section {
            Button(tr("Saisir à la main")) { useSearch = false }
            Button(tr("Ajouter des liquidités")) { chooseCash() }
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                Text(tr("Cours : Yahoo Finance, possiblement différés."))
                Text(tr("À titre informatif seulement : Ardane ne donne aucun conseil d'investissement."))
            }
        }
    }

    private var searchMessage: String? {
        guard query.trimmed.count >= 2, !isSearching else { return nil }
        if searchFailed { return tr("Recherche impossible pour l'instant. Vérifie ta connexion ou saisis le placement à la main.") }
        if suggestions.isEmpty { return tr("Aucun résultat. Essaie un autre nom ou saisis le placement à la main.") }
        return nil
    }

    @ViewBuilder
    private var priceRow: some View {
        if priceLoading {
            HStack(spacing: 8) {
                ProgressView()
                Text(tr("Recherche du prix…")).foregroundStyle(Color.secondary)
            }
        } else if let price {
            VStack(alignment: .leading, spacing: 2) {
                Text(tr("Prix actuel : \(Fmt.price(price.native, currency: price.currency))"))
                    .monospacedDigit()
                if let converted = price.home, price.currency.uppercased() != home.uppercased() {
                    Text(tr("≈ \(Fmt.price(converted, currency: home)) dans ta devise"))
                        .font(.footnote)
                        .foregroundStyle(Color.secondary)
                        .monospacedDigit()
                }
            }
        }
    }

    // MARK: Purchase date

    private var purchaseDateRow: some View {
        DatePicker(tr("Date d'achat"), selection: purchaseDateBinding, in: ...Date(), displayedComponents: .date)
            .environment(\.locale, Fmt.locale)
            .accessibilityIdentifier("holding-purchase-date")
    }

    /// True when the purchase day is before today: only then is the price of that day looked up.
    private func isPast(_ date: Date?) -> Bool {
        guard let date else { return false }
        return DateMath.startOfDay(date) < DateMath.startOfDay(Date())
    }

    @ViewBuilder
    private var pastPriceRow: some View {
        if let date = holding.purchaseDate, isPast(date), pastTarget != nil {
            let day = Fmt.format(date, template: "dMMMMyyyy")
            if pastLoading {
                HStack(spacing: 8) {
                    ProgressView()
                    Text(tr("Recherche du prix à cette date…")).foregroundStyle(Color.secondary)
                }
            } else if let pastPrice {
                VStack(alignment: .leading, spacing: 2) {
                    Text(tr("Prix le \(day) : \(Fmt.price(pastPrice.native, currency: pastPrice.currency))"))
                        .monospacedDigit()
                    if pastPrice.home == nil {
                        Text(useSearch ? tr("Conversion indisponible à cette date : les parts se calculent avec le prix actuel.")
                                       : tr("Conversion indisponible à cette date : les parts restent inchangées."))
                            .font(.footnote)
                            .foregroundStyle(Color.secondary)
                    } else if let converted = pastPrice.home, pastPrice.currency.uppercased() != home.uppercased() {
                        Text(tr("≈ \(Fmt.price(converted, currency: home)) dans ta devise"))
                            .font(.footnote)
                            .foregroundStyle(Color.secondary)
                            .monospacedDigit()
                    }
                }
            } else if pastFailed {
                Text(useSearch ? tr("Prix introuvable le \(day) : les parts se calculent avec le prix actuel, tu peux les corriger.")
                               : tr("Prix introuvable le \(day) : les parts restent inchangées."))
                    .font(.footnote)
                    .foregroundStyle(Color.secondary)
            }
        }
    }

    /// The gain since the purchase: the parts at today's price, minus the amount invested.
    @ViewBuilder
    private var gainPreview: some View {
        if isPast(holding.purchaseDate), !pastLoading, holding.quantity > 0, holding.costBasis > 0,
           let unit = currentUnit, unit > 0, pastPrice?.home != nil || quantityEdited {
            let gain = holding.quantity * unit - holding.costBasis
            Text(tr("Gain depuis l'achat : \(Fmt.signedMoney(gain, currency: home)) (\(Fmt.signedPercent(gain / holding.costBasis * 100)))"))
                .monospacedDigit()
        }
    }

    /// The price of one part today: the live one when known, else the one entered.
    private var currentUnit: Double? {
        if let live = model.prices.prices[holding.symbol], live > 0, holding.kind != .cash { return live }
        return holding.manualPrice
    }

    // MARK: Manual form

    @ViewBuilder
    private var manualSections: some View {
        Section {
            Picker(tr("Type"), selection: kindBinding) {
                ForEach(AssetKind.allCases) { Text($0.title).tag($0) }
            }
            if holding.kind == .crypto {
                Picker(tr("Crypto"), selection: $holding.symbol) {
                    ForEach(CryptoService.coins) { Text("\($0.name) (\($0.symbol))").tag($0.id) }
                }
            } else {
                TextField(tr("Nom"), text: $holding.name)
                if holding.kind != .cash {
                    TextField(tr("Symbole (XEQT.TO, AAPL…)"), text: $holding.symbol)
                        .textInputAutocapitalization(.characters)
                        .autocorrectionDisabled()
                }
            }
            if holding.kind != .cash {
                Button(tr("Chercher un autre titre")) { startSearch() }
            }
        }
        Section {
            if holding.kind == .cash {
                NumberRow(title: tr("Montant"), value: quantityBinding, unit: home)
            } else {
                PartsRow(title: holding.kind == .crypto ? tr("Quantité") : tr("Nombre de parts"), value: quantityBinding)
                NumberRow(title: tr("Montant investi"), value: $holding.costBasis, unit: home)
                purchaseDateRow
                pastPriceRow
                gainPreview
            }
            if holding.kind == .stock || holding.kind == .etf {
                PriceRow(title: tr("Dernier prix connu"), value: manualPriceBinding, unit: home)
            }
        } footer: {
            VStack(alignment: .leading, spacing: 4) {
                switch holding.kind {
                case .crypto:
                    Text(tr("Le prix se met à jour automatiquement."))
                case .stock, .etf:
                    Text(tr("Le cours se met à jour tout seul quand le symbole est celui de Yahoo Finance (XEQT.TO) ; sinon le dernier prix connu sert à calculer la valeur."))
                case .cash:
                    EmptyView()
                }
                if holding.kind != .cash {
                    Text(tr("Cours : Yahoo Finance, possiblement différés."))
                }
                Text(tr("À titre informatif seulement : Ardane ne donne aucun conseil d'investissement."))
            }
        }
    }

    // MARK: Bindings

    private var kindBinding: Binding<AssetKind> {
        Binding(
            get: { holding.kind },
            set: { newKind in
                let old = holding.kind
                holding.kind = newKind
                if newKind == .crypto {
                    if !CryptoService.coins.contains(where: { $0.id == holding.symbol }) { holding.symbol = "bitcoin" }
                    holding.name = CryptoService.info(holding.symbol).name
                } else if old == .crypto {
                    // A CoinGecko id is not a ticker: nothing carries over.
                    holding.symbol = ""
                    holding.name = ""
                }
                if newKind == .cash {
                    holding.symbol = ""
                    if holding.name.trimmed.isEmpty { holding.name = tr("Liquidités") }
                } else if old == .cash && holding.name == tr("Liquidités") {
                    holding.name = ""
                }
            }
        )
    }

    private var quantityBinding: Binding<Double> {
        Binding(
            get: { holding.quantity },
            set: { value in
                // Re-reading the shown text gives back the same number: that is not an edit.
                if !HoldingDigits.isSameShown(value, holding.quantity, digits: HoldingDigits.parts(holding.quantity)) {
                    quantityEdited = true
                    quantityTyped = true
                    holding.quantity = value
                }
            }
        )
    }

    /// Shows today for a placement without a date, and only writes a date once the person picks one.
    private var purchaseDateBinding: Binding<Date> {
        Binding(
            get: { holding.purchaseDate ?? DateMath.startOfDay(Date()) },
            set: {
                dateTouched = true
                holding.purchaseDate = DateMath.startOfDay($0)
            }
        )
    }

    private var manualPriceBinding: Binding<Double> {
        Binding(
            get: { holding.manualPrice ?? 0 },
            set: { value in
                // Re-reading the shown (rounded) price gives back the same number: that is not an edit.
                if let current = holding.manualPrice, HoldingDigits.isSameShown(value, current, digits: HoldingDigits.price(current)) { return }
                holding.manualPrice = value > 0 ? value : nil
            }
        )
    }

    // MARK: Search and price

    private func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    }

    /// The coins whose name or symbol starts with what was typed (the local list, no network).
    private func cryptoMatches(_ text: String) -> [HoldingSuggestion] {
        let needle = fold(text)
        return CryptoService.coins
            .filter { fold($0.name).hasPrefix(needle) || fold($0.symbol).hasPrefix(needle) || fold($0.id).hasPrefix(needle) }
            .map { HoldingSuggestion(id: "crypto-\($0.id)", name: $0.name, symbol: $0.id, ticker: $0.symbol, place: "", kind: .crypto) }
    }

    /// Runs again at each change of the text (the previous run is cancelled): the coins at once, then Yahoo
    /// Finance after 300 ms without typing.
    private func runSearch() async {
        guard useSearch else { return }
        let text = query.trimmed
        if let pickedQuery, pickedQuery.trimmed == text { return }
        guard text.count >= 2 else {
            suggestions = []
            isSearching = false
            searchFailed = false
            return
        }
        suggestions = cryptoMatches(text)
        searchFailed = false
        isSearching = true
        try? await Task.sleep(for: .milliseconds(300))
        guard !Task.isCancelled else { return }
        do {
            let found = try await StockSearchService.search(text)
            guard !Task.isCancelled else { return }
            suggestions = cryptoMatches(text) + found.map {
                HoldingSuggestion(id: $0.symbol, name: $0.name, symbol: $0.symbol, ticker: $0.symbol, place: $0.exchange, kind: $0.kind)
            }
        } catch {
            guard !Task.isCancelled else { return }
            searchFailed = true
        }
        isSearching = false
    }

    private func pick(_ suggestion: HoldingSuggestion) {
        pickedQuery = suggestion.name
        query = suggestion.name
        picked = suggestion
        holding.kind = suggestion.kind
        holding.name = suggestion.name
        holding.symbol = suggestion.symbol
        holding.manualPrice = nil
        holding.quantity = 0
        quantityEdited = false
        isSearching = false
        price = nil
        priceFailed = false
        priceLoading = true
        pastPrice = nil
        pastFailed = false
        pastLoading = isPast(holding.purchaseDate)
        pickToken += 1
    }

    /// The current price of the chosen security, converted into the currency of the person.
    private func loadPrice() async {
        guard let target = picked else { return }
        priceLoading = true
        priceFailed = false
        price = nil
        var native: Double?
        var currency = ""
        if target.kind == .crypto {
            native = await MarketService.coinQuotes([target.symbol], allowNetwork: true).first?.price
            currency = model.settings.cryptoCurrency.uppercased()
        } else if let quote = try? await StockSearchService.quote(target.symbol) {
            native = quote.price
            currency = (quote.currency ?? "USD").uppercased()
        }
        guard !Task.isCancelled else { return }
        guard let amount = native, amount > 0, !currency.isEmpty else {
            priceFailed = true
            priceLoading = false
            return
        }
        let homeCode = home.uppercased()
        var converted: Double? = currency == homeCode ? amount : nil
        if converted == nil {
            let rates = await FXService.rates(base: homeCode, allowNetwork: true)
            guard !Task.isCancelled else { return }
            converted = TravelMath.convert(amount, from: currency, to: homeCode, rates: rates)
        }
        price = HoldingPrice(native: amount, currency: currency, home: converted)
        priceLoading = false
        if let converted, converted > 0 {
            holding.manualPrice = converted
            autoQuantity()
        }
    }

    /// Changes when the security or the purchase day changes: the price of the day is looked up again.
    private var pastKey: String {
        "\(pickToken)|\(holding.purchaseDate.map { DateMath.dayKey($0) } ?? "")|\(useSearch)|\(dateTouched)"
    }

    /// The price on the purchase day (before today), converted into the currency of the person: the closing price
    /// of Yahoo Finance (last trading day on or before it) or CoinGecko's price of the day, converted at the ECB
    /// rate of that day (Frankfurter) and, if that day has no rate, at today's rate. Waits a moment so that
    /// turning the date picker doesn't send one request per day passed; a change of date cancels the previous run.
    private func loadPastPrice() async {
        pastPrice = nil
        pastFailed = false
        guard let target = pastTarget, let date = holding.purchaseDate, isPast(date) else {
            pastLoading = false
            autoQuantity()
            return
        }
        pastLoading = true
        try? await Task.sleep(for: .milliseconds(400))
        guard !Task.isCancelled else { return }
        var native: Double?
        var currency = ""
        if target.kind == .crypto {
            currency = model.settings.cryptoCurrency.uppercased()
            native = try? await CryptoService.historicalPrice(coinID: target.symbol, on: date, currency: currency)
        } else if let close = try? await StockSearchService.close(target.symbol, on: date) {
            native = close.price
            var code = close.currency ?? price?.currency
            // The manual form has no current price loaded: Yahoo's quote gives the currency of the listing.
            if code == nil { code = (try? await StockSearchService.quote(target.symbol))?.currency }
            currency = (code ?? "").uppercased()
        }
        guard !Task.isCancelled else { return }
        guard let amount = native, amount > 0, !currency.isEmpty else {
            pastFailed = true
            pastLoading = false
            autoQuantity()
            return
        }
        let homeCode = home.uppercased()
        var converted: Double? = currency == homeCode ? amount : nil
        if converted == nil {
            let table = await FXService.history(of: [currency], in: homeCode, from: date, to: date)
            guard !Task.isCancelled else { return }
            if let rate = table.rate(currency, on: DateMath.dayKey(date)) {
                converted = amount * rate.value
            } else {
                let rates = await FXService.rates(base: homeCode, allowNetwork: true)
                guard !Task.isCancelled else { return }
                converted = TravelMath.convert(amount, from: currency, to: homeCode, rates: rates)
            }
        }
        pastPrice = HoldingPastPrice(native: amount, currency: currency, home: converted, day: DateMath.dayKey(date))
        pastLoading = false
        autoQuantity()
    }

    /// The number of parts from the amount invested and the price (of the purchase day when it is known, else the
    /// current one), until the person types their own. Nothing while the price of the day is being fetched.
    private func autoQuantity() {
        guard holding.kind != .cash, !pastLoading else { return }
        if !useSearch && quantityEdited {
            // An existing placement (parts already set): only a purchase day the person has just chosen recomputes the
            // parts, and never over parts typed in this session.
            guard dateTouched, !quantityTyped, let date = holding.purchaseDate else { return }
            let day = DateMath.dayKey(date)
            if day == originDay {
                // Back to the original day: the original parts.
                holding.quantity = originQuantity
            } else if isPast(date) {
                // Only the price of this very day counts (not one left over from the previous day).
                if holding.costBasis > 0, let past = pastPrice, past.day == day, let unit = past.home, unit > 0 {
                    holding.quantity = holding.costBasis / unit
                } else {
                    // No price for this day: never keep the parts of another day, go back to the original ones.
                    holding.quantity = originQuantity
                }
            } else if holding.costBasis > 0, let unit = currentUnit, unit > 0 {
                // Today: the amount invested at the current price.
                holding.quantity = holding.costBasis / unit
            } else {
                holding.quantity = originQuantity
            }
            return
        }
        guard !quantityEdited else { return }
        let currentDay = holding.purchaseDate.map { DateMath.dayKey($0) }
        let pastUnit = pastPrice.flatMap { $0.day == currentDay ? $0.home : nil }
        let unit = pastUnit ?? holding.manualPrice
        guard let unit, unit > 0 else { return }
        holding.quantity = holding.costBasis > 0 ? holding.costBasis / unit : 0
    }

    private func chooseCash() {
        picked = nil
        pickedQuery = nil
        price = nil
        priceFailed = false
        priceLoading = false
        pastPrice = nil
        pastFailed = false
        pastLoading = false
        holding.kind = .cash
        holding.symbol = ""
        holding.manualPrice = nil
        holding.quantity = 0
        holding.costBasis = 0
        if holding.name.trimmed.isEmpty { holding.name = tr("Liquidités") }
        useSearch = false
    }

    /// Back to the search (from the manual form), to change the security of the placement.
    private func startSearch() {
        query = ""
        suggestions = []
        picked = nil
        pickedQuery = nil
        price = nil
        priceFailed = false
        priceLoading = false
        searchFailed = false
        pastPrice = nil
        pastFailed = false
        pastLoading = false
        useSearch = true
    }

    private func save() {
        var saved = holding
        if saved.kind == .crypto {
            if saved.symbol.isEmpty { saved.symbol = "bitcoin" }
            saved.name = CryptoService.info(saved.symbol).name
        }
        if saved.kind == .cash {
            saved.costBasis = saved.quantity
            saved.symbol = model.settings.currencyCode
            saved.manualPrice = nil
            saved.purchaseDate = nil
        }
        saved.name = saved.name.trimmed
        saved.symbol = saved.symbol.trimmed
        // Yahoo symbols are upper case (XEQT.TO); a CoinGecko id is lower case and stays as it is.
        if saved.kind == .stock || saved.kind == .etf { saved.symbol = saved.symbol.uppercased() }
        model.update(\.portfolio) { state in
            if let index = state.holdings.firstIndex(where: { $0.id == saved.id }) {
                state.holdings[index] = saved
            } else {
                state.holdings.append(saved)
            }
        }
        Task { await model.refreshMarkets() }
    }
}

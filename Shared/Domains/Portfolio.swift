import Foundation

enum AssetKind: String, Codable, CaseIterable, Identifiable {
    case stock, etf, crypto, cash
    var id: String { rawValue }

    var title: String {
        switch self {
        case .stock: tr("Actions")
        case .etf: tr("ETF")
        case .crypto: tr("Crypto")
        case .cash: tr("Liquidités")
        }
    }

    var colorHex: String {
        switch self {
        case .stock: "3366FF"
        case .etf: "1E9E75"
        case .crypto: "F2A33A"
        case .cash: "8A94A6"
        }
    }
}

struct Holding: Codable, Hashable, Identifiable {
    var id = UUID()
    var kind: AssetKind
    var name: String
    /// Ticker for stocks and ETFs, CoinGecko id for crypto.
    var symbol: String
    var quantity: Double
    /// Total amount paid, in the portfolio currency.
    var costBasis: Double
    /// Used when no live price is available (stocks without a data key, or cash).
    var manualPrice: Double?
    /// The day the position was bought (start of the day), to show the gain since then; nil when not given
    /// (saved before this field existed: the synthesized decoding reads an absent optional as nil).
    var purchaseDate: Date? = nil
}

/// One colour per placement, the same in the Placements page and in the widgets (PDG, 2026-12-06). Nothing is
/// saved: each placement has a preferred shade drawn from its id (a fixed hash, the same at every launch), takes
/// it when it is free and otherwise the next free one, in the order of the portfolio. Removing a placement only
/// changes the colour of those that had been pushed aside by it.
enum PlacementColors {
    /// Distinct from each other and readable in light and dark (CristalPalette adapts each).
    static let palette = ["3366FF", "E5484D", "F08A24", "2F8F7A", "8E5BD9", "E0559E", "12A4B5", "C9A227", "7FA33A"]
    /// The « Autres » group (the placements beyond the biggest ones).
    static let othersHex = "8A94A6"

    /// The shade a placement would like: a hash of its id's text (never `hashValue`, which changes at each launch).
    static func preferredIndex(for id: UUID) -> Int {
        let hash = id.uuidString.utf8.reduce(0) { ($0 &* 31 &+ Int($1)) & 0x7FFF_FFFF }
        return hash % palette.count
    }

    /// The colour of every placement of the portfolio, by id. Past nine placements the cycle starts again.
    static func assignment(for holdings: [Holding]) -> [UUID: String] {
        var result: [UUID: String] = [:]
        var used = Set<Int>()
        for holding in holdings {
            if used.count >= palette.count { used.removeAll() }
            let preferred = preferredIndex(for: holding.id)
            let index = (0..<palette.count).map { (preferred + $0) % palette.count }.first { !used.contains($0) } ?? preferred
            used.insert(index)
            result[holding.id] = palette[index]
        }
        return result
    }

    /// The colour of one placement among the portfolio's (its preferred shade when it is not in the list).
    static func hex(of holding: Holding, in holdings: [Holding]) -> String {
        assignment(for: holdings)[holding.id] ?? palette[preferredIndex(for: holding.id)]
    }
}

struct PortfolioState: Codable, Hashable {
    var holdings: [Holding] = []
    var watchlist: [String] = ["bitcoin", "ethereum", "solana"]
    var history: [ValuePoint] = []

    enum CodingKeys: String, CodingKey { case holdings, watchlist, history }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        holdings = c.value(.holdings, [])
        watchlist = c.value(.watchlist, ["bitcoin", "ethereum", "solana"])
        history = c.value(.history, [])
    }
}

/// Live prices known for the holdings, keyed by symbol.
struct PriceBook: Hashable {
    var prices: [String: Double] = [:]
    var changes: [String: Double] = [:]
    /// The time of the oldest of these prices (a coin's reading, a stock's last trade); nil without a live price.
    var fetchedAt: Date? = nil
}

enum PortfolioMath {
    struct Position: Hashable {
        let holding: Holding
        let price: Double
        let value: Double
        let gain: Double
        /// The live change in percent: over 24 hours for crypto, since the previous close for stocks and ETFs.
        let change24h: Double?
        /// True when no live price and no price entered by the person exists: the position is counted at what
        /// was paid (a gain of zero that measures nothing) and must be shown as « price to enter ».
        var isEstimated = false

        var period: PriceChange.Period { holding.kind == .crypto ? .day24h : .session }
    }

    static func positions(_ state: PortfolioState, prices: PriceBook) -> [Position] {
        state.holdings.map { holding in
            let price: Double
            var estimated = false
            if holding.kind == .cash {
                price = 1
            } else if let live = prices.prices[holding.symbol], live > 0 {
                // A price of zero is a missing reading, not a price.
                price = live
            } else if let manual = holding.manualPrice {
                price = manual
            } else {
                price = holding.quantity > 0 ? holding.costBasis / holding.quantity : 0
                estimated = holding.quantity > 0
            }
            let value = holding.kind == .cash ? holding.quantity : price * holding.quantity
            return Position(holding: holding, price: price, value: value, gain: value - holding.costBasis,
                            change24h: estimated ? nil : prices.changes[holding.symbol], isEstimated: estimated)
        }
    }

    struct Summary: Hashable {
        let value: Double
        let cost: Double
        let dayChange: Double
        /// At least one position has a live change; otherwise `dayChange` says nothing.
        var hasDayChange = false
        /// How many positions are counted at what was paid, for lack of a price (their gain is zero by construction).
        var estimatedCount = 0
        var gain: Double { value - cost }
        var gainPercent: Double? { cost > 0 ? gain / cost : nil }

        /// The day's move against the value before it, in percent; nil without a live change.
        var dayChangePercent: Double? {
            let previous = value - dayChange
            return hasDayChange && previous > 0 ? dayChange / previous * 100 : nil
        }
    }

    static func summary(_ positions: [Position]) -> Summary {
        let value = positions.reduce(0) { $0 + $1.value }
        let cost = positions.reduce(0) { $0 + ($1.holding.kind == .cash ? $1.value : $1.holding.costBasis) }
        let moving = positions.filter { ($0.change24h ?? -100) > -100 }
        let dayChange = moving.reduce(0.0) { total, position in
            let previous = position.value / (1 + (position.change24h ?? 0) / 100)
            return total + (position.value - previous)
        }
        return Summary(value: value, cost: cost, dayChange: dayChange, hasDayChange: !moving.isEmpty, estimatedCount: positions.filter(\.isEstimated).count)
    }

    /// The period of the day's move: 24 hours when only crypto moved, otherwise the stock market's day.
    static func period(_ positions: [Position]) -> PriceChange.Period {
        positions.contains { $0.change24h != nil && $0.holding.kind != .crypto } ? .session : .day24h
    }

    static func allocation(_ positions: [Position]) -> [(kind: AssetKind, value: Double)] {
        AssetKind.allCases.compactMap { kind -> (kind: AssetKind, value: Double)? in
            let value = positions.filter { $0.holding.kind == kind }.reduce(0) { $0 + $1.value }
            return value > 0 ? (kind, value) : nil
        }
    }

    static func topMover(_ positions: [Position]) -> Position? {
        positions.filter { $0.change24h != nil }.max { abs($0.change24h ?? 0) < abs($1.change24h ?? 0) }
    }
}

/// Crypto market data beyond a single coin: several coins at once and the global market.
struct CoinQuote: Codable, Hashable {
    var id: String
    var symbol: String
    var name: String
    var price: Double
    var change24h: Double
    /// When the price was read. Absent from caches written before it existed.
    var fetchedAt: Date? = nil
}

struct MarketGlobal: Codable, Hashable {
    var totalMarketCap: Double
    var change24h: Double
    var bitcoinDominance: Double
    var ethereumDominance: Double
    var fetchedAt: Date
}

struct MarketCache: Codable {
    var quotes: [String: CoinQuote] = [:]
    var currency = "usd"
    var quotesFetchedAt: Date?
    var global: MarketGlobal?
    var stocks: [String: StockQuote] = [:]
}

struct StockQuote: Codable, Hashable {
    var symbol: String
    var price: Double
    /// Since the previous close.
    var changePercent: Double
    var fetchedAt: Date
    /// When the market set this price (its last trade, the previous close while it is shut).
    /// Absent from caches written before it existed.
    var quotedAt: Date? = nil
    /// The currency of the price (« CAD », « USD »). Absent from caches written before it existed and from
    /// Finnhub's answers: those are US listings, so USD.
    var currency: String? = nil
    /// Where the price comes from (« Yahoo Finance »). Absent: Finnhub, the only source before.
    var source: String? = nil

    /// The time to show with the price.
    var priceTime: Date { quotedAt ?? fetchedAt }
}

enum MarketService {
    static let refreshInterval: TimeInterval = LivePrices.reloadInterval

    static var cache: MarketCache {
        SharedStore.shared.read(MarketCache.self, from: .markets) ?? MarketCache()
    }

    /// Prices for a set of CoinGecko ids, from cache when fresh.
    static func coinQuotes(_ ids: [String], allowNetwork: Bool, now: Date = Date()) async -> [CoinQuote] {
        let wanted = Array(Set(ids)).sorted()
        guard !wanted.isEmpty else { return [] }
        var stored = cache
        let currency = SharedStore.shared.settings.cryptoCurrency
        // Each quote has its own reading time (older caches only kept one for all).
        let fresh = stored.currency == currency
            && wanted.allSatisfy { id in
                stored.quotes[id].map { LivePrices.isFresh($0.fetchedAt ?? stored.quotesFetchedAt, now: now) } ?? false
            }
        if !fresh, allowNetwork, let fetched = try? await fetchQuotes(wanted, currency: currency, now: now) {
            if stored.currency != currency { stored.quotes = [:] }
            for quote in fetched { stored.quotes[quote.id] = quote }
            stored.currency = currency
            stored.quotesFetchedAt = now
            SharedStore.shared.write(stored, to: .markets)
        }
        // Quotes kept in another currency (changed while offline) are never shown as the current one.
        guard stored.currency == currency else { return [] }
        return ids.compactMap { id -> CoinQuote? in
            guard var quote = stored.quotes[id] else { return nil }
            if quote.fetchedAt == nil { quote.fetchedAt = stored.quotesFetchedAt }
            return quote
        }
    }

    static func global(allowNetwork: Bool, now: Date = Date()) async -> MarketGlobal? {
        var stored = cache
        if let global = stored.global, LivePrices.isFresh(global.fetchedAt, now: now) { return global }
        guard allowNetwork, let fetched = try? await fetchGlobal(now: now) else { return stored.global }
        stored.global = fetched
        SharedStore.shared.write(stored, to: .markets)
        return fetched
    }

    /// A Finnhub key (FINNHUB_API_KEY) is optional: stock quotes come from Yahoo Finance (no key) first, and
    /// from Finnhub when Yahoo has nothing and a key exists. Without a quote, stocks use their manual price.
    static var stockKey: String? {
        (Bundle.main.object(forInfoDictionaryKey: "FinnhubAPIKey") as? String)?.trimmed.nonEmpty
    }

    static func stockQuotes(_ symbols: [String], allowNetwork: Bool, now: Date = Date()) async -> [String: StockQuote] {
        var stored = cache
        var result: [String: StockQuote] = [:]
        for symbol in Set(symbols) {
            if let quote = stored.stocks[symbol], LivePrices.isFresh(quote.fetchedAt, now: now) {
                result[symbol] = quote
                continue
            }
            if allowNetwork, let quote = await freshStock(symbol, now: now) {
                stored.stocks[symbol] = quote
                result[symbol] = quote
            } else if let quote = stored.stocks[symbol] {
                result[symbol] = quote
            }
        }
        SharedStore.shared.write(stored, to: .markets)
        return result
    }

    /// A quote read now: Yahoo Finance first, then Finnhub when a key is given.
    private static func freshStock(_ symbol: String, now: Date) async -> StockQuote? {
        if let quote = try? await StockSearchService.quote(symbol, now: now) { return quote }
        if let key = stockKey { return try? await fetchStock(symbol, key: key, now: now) }
        return nil
    }

    /// Adds a price quoted in `currency` to the book, converted into `home` with the reference rates. Without a
    /// rate the price is left out (the position then falls back to its entered price or its cost, and says so):
    /// never an amount in one currency labelled with another. Returns whether it was added.
    @discardableResult
    static func add(price: Double, change: Double, for symbol: String, quotedIn currency: String, to book: inout PriceBook, home: String, rates: FXRates?) -> Bool {
        guard price > 0, let value = TravelMath.convert(price, from: currency.uppercased(), to: home.uppercased(), rates: rates), value > 0 else { return false }
        book.prices[symbol] = value
        book.changes[symbol] = change
        return true
    }

    /// The prices of the holdings in the currency of the app (`currencyCode`): crypto quotes come in
    /// `cryptoCurrency`, stocks in the currency of their listing (Yahoo Finance; USD for Finnhub and older
    /// caches), both converted with the ECB reference rates.
    static func priceBook(for state: PortfolioState, allowNetwork: Bool, now: Date = Date()) async -> PriceBook {
        var book = PriceBook()
        var times: [Date?] = []
        let settings = SharedStore.shared.settings
        let home = settings.currencyCode.uppercased()
        let cryptoCurrency = settings.cryptoCurrency.uppercased()
        let coinIDs = state.holdings.filter { $0.kind == .crypto }.map(\.symbol)
        let coins = await coinQuotes(coinIDs, allowNetwork: allowNetwork, now: now)
        let tickers = state.holdings.filter { $0.kind == .stock || $0.kind == .etf }.map(\.symbol)
        let stocks = await stockQuotes(tickers, allowNetwork: allowNetwork, now: now)
        let stocksNeedRates = stocks.values.contains { ($0.currency ?? "USD").uppercased() != home }
        let needsRates = (!coins.isEmpty && cryptoCurrency != home) || stocksNeedRates
        let rates = needsRates ? await FXService.rates(base: home, allowNetwork: allowNetwork, now: now) : nil
        for quote in coins {
            if add(price: quote.price, change: quote.change24h, for: quote.id, quotedIn: cryptoCurrency, to: &book, home: home, rates: rates) {
                times.append(quote.fetchedAt)
            }
        }
        for (symbol, quote) in stocks {
            if add(price: quote.price, change: quote.changePercent, for: symbol, quotedIn: quote.currency ?? "USD", to: &book, home: home, rates: rates) {
                // The time of the price: Friday's close stays Friday's on a Sunday.
                times.append(quote.priceTime)
            }
        }
        book.fetchedAt = LivePrices.oldest(times)
        return book
    }

    // MARK: Network

    private static func request(_ url: URL) -> URLRequest {
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let key = (Bundle.main.object(forInfoDictionaryKey: "CoinGeckoAPIKey") as? String)?.trimmed.nonEmpty {
            request.setValue(key, forHTTPHeaderField: "x-cg-demo-api-key")
        }
        return request
    }

    private static func fetchQuotes(_ ids: [String], currency: String, now: Date) async throws -> [CoinQuote] {
        var components = URLComponents(string: "https://api.coingecko.com/api/v3/coins/markets")!
        components.queryItems = [
            URLQueryItem(name: "vs_currency", value: currency),
            URLQueryItem(name: "ids", value: ids.joined(separator: ",")),
            URLQueryItem(name: "price_change_percentage", value: "24h"),
        ]
        let (data, response) = try await URLSession.shared.data(for: request(components.url!))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw ServiceError.badResponse }
        struct Row: Decodable {
            let id: String
            let symbol: String
            let name: String
            let current_price: Double?
            let price_change_percentage_24h: Double?
        }
        // A row without a price (`null`) is left out: a price of zero would be taken for a real one.
        return try JSONDecoder().decode([Row].self, from: data).compactMap { row in
            guard let price = row.current_price, price > 0 else { return nil }
            return CoinQuote(id: row.id, symbol: row.symbol.uppercased(), name: row.name, price: price, change24h: row.price_change_percentage_24h ?? 0, fetchedAt: now)
        }
    }

    private static func fetchGlobal(now: Date) async throws -> MarketGlobal {
        let (data, response) = try await URLSession.shared.data(for: request(URL(string: "https://api.coingecko.com/api/v3/global")!))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw ServiceError.badResponse }
        struct Payload: Decodable {
            struct Inner: Decodable {
                let total_market_cap: [String: Double]
                let market_cap_percentage: [String: Double]
                let market_cap_change_percentage_24h_usd: Double
            }
            let data: Inner
        }
        let payload = try JSONDecoder().decode(Payload.self, from: data).data
        let currency = SharedStore.shared.settings.cryptoCurrency
        return MarketGlobal(
            totalMarketCap: payload.total_market_cap[currency] ?? payload.total_market_cap["usd"] ?? 0,
            change24h: payload.market_cap_change_percentage_24h_usd,
            bitcoinDominance: payload.market_cap_percentage["btc"] ?? 0,
            ethereumDominance: payload.market_cap_percentage["eth"] ?? 0,
            fetchedAt: now
        )
    }

    private static func fetchStock(_ symbol: String, key: String, now: Date) async throws -> StockQuote {
        var components = URLComponents(string: "https://finnhub.io/api/v1/quote")!
        components.queryItems = [URLQueryItem(name: "symbol", value: symbol), URLQueryItem(name: "token", value: key)]
        var req = URLRequest(url: components.url!)
        req.timeoutInterval = 12
        let (data, response) = try await URLSession.shared.data(for: req)
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw ServiceError.badResponse }
        let quote = try JSONDecoder().decode(FinnhubQuote.self, from: data)
        guard let parsed = quote.stockQuote(symbol, fetchedAt: now) else { throw ServiceError.decoding }
        return parsed
    }
}

/// Finnhub's /quote: c = current price, dp = change since the previous close in percent,
/// pc = previous close, t = time of the price (Unix seconds).
struct FinnhubQuote: Decodable {
    let c: Double
    let dp: Double?
    let pc: Double?
    let t: Double?

    /// Nil for an unknown symbol (Finnhub answers zeros). Without dp, the change comes from pc.
    func stockQuote(_ symbol: String, fetchedAt: Date) -> StockQuote? {
        guard c > 0 else { return nil }
        let price = c
        var fromClose: Double?
        if let close = pc, close > 0 { fromClose = (price - close) / close * 100 }
        var quotedAt: Date?
        if let time = t, time > 0 { quotedAt = Date(timeIntervalSince1970: time) }
        return StockQuote(symbol: symbol, price: price, changePercent: dp ?? fromClose ?? 0, fetchedAt: fetchedAt, quotedAt: quotedAt)
    }
}

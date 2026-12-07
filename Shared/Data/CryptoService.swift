import Foundation

struct CoinInfo: Identifiable, Hashable {
    let id: String
    let symbol: String
    let name: String
}

struct CoinSnapshot: Codable, Hashable {
    var id: String
    var symbol: String
    var name: String
    var currency: String
    var price: Double
    var change24h: Double
    /// Last 7 days, downsampled for drawing.
    var sparkline: [Double]
    var fetchedAt: Date
}

struct CryptoCache: Codable {
    var coins: [String: CoinSnapshot] = [:]
}

enum CryptoResult: Hashable {
    case ready(CoinSnapshot)
    case unavailable(CoinSnapshot?)
}

/// Market data from CoinGecko's public API. An optional demo key (COINGECKO_API_KEY) raises the rate limit.
enum CryptoService {
    static let refreshInterval: TimeInterval = LivePrices.reloadInterval

    static let coins: [CoinInfo] = [
        CoinInfo(id: "bitcoin", symbol: "BTC", name: tr("Bitcoin")),
        CoinInfo(id: "ethereum", symbol: "ETH", name: tr("Ethereum")),
        CoinInfo(id: "solana", symbol: "SOL", name: tr("Solana")),
        CoinInfo(id: "ripple", symbol: "XRP", name: tr("XRP")),
        CoinInfo(id: "cardano", symbol: "ADA", name: tr("Cardano")),
        CoinInfo(id: "dogecoin", symbol: "DOGE", name: tr("Dogecoin")),
        CoinInfo(id: "litecoin", symbol: "LTC", name: tr("Litecoin")),
        CoinInfo(id: "polkadot", symbol: "DOT", name: tr("Polkadot")),
    ]

    static func info(_ id: String) -> CoinInfo {
        coins.first { $0.id == id } ?? coins[0]
    }

    private static func cacheKey(_ id: String, _ currency: String) -> String { "\(id)-\(currency)" }

    static func cached(_ id: String, currency: String) -> CoinSnapshot? {
        SharedStore.shared.read(CryptoCache.self, from: .crypto)?.coins[cacheKey(id, currency)]
    }

    static func load(coinID: String, allowNetwork: Bool, now: Date = Date()) async -> CryptoResult {
        let currency = SharedStore.shared.settings.cryptoCurrency
        let cache = cached(coinID, currency: currency)
        if let cache, LivePrices.isFresh(cache.fetchedAt, now: now) {
            return .ready(cache)
        }
        guard allowNetwork else {
            if let cache { return .ready(cache) }
            return .unavailable(nil)
        }
        do {
            let snapshot = try await fetch(coinID: coinID, currency: currency)
            var store = SharedStore.shared.read(CryptoCache.self, from: .crypto) ?? CryptoCache()
            store.coins[cacheKey(coinID, currency)] = snapshot
            SharedStore.shared.write(store, to: .crypto)
            return .ready(snapshot)
        } catch {
            return .unavailable(cache)
        }
    }

    static func fetch(coinID: String, currency: String) async throws -> CoinSnapshot {
        var components = URLComponents(string: "https://api.coingecko.com/api/v3/coins/markets")!
        components.queryItems = [
            URLQueryItem(name: "vs_currency", value: currency),
            URLQueryItem(name: "ids", value: coinID),
            URLQueryItem(name: "sparkline", value: "true"),
            URLQueryItem(name: "price_change_percentage", value: "24h"),
        ]
        var request = URLRequest(url: components.url!)
        request.timeoutInterval = 12
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let key = (Bundle.main.object(forInfoDictionaryKey: "CoinGeckoAPIKey") as? String)?.trimmed.nonEmpty {
            request.setValue(key, forHTTPHeaderField: "x-cg-demo-api-key")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ServiceError.badResponse
        }
        let markets = try JSONDecoder().decode([Market].self, from: data)
        guard let market = markets.first else { throw ServiceError.decoding }
        let coin = Self.info(coinID)
        return CoinSnapshot(
            id: coinID,
            symbol: coin.symbol,
            name: coin.name,
            currency: currency.uppercased(),
            price: market.current_price ?? 0,
            change24h: market.price_change_percentage_24h ?? 0,
            sparkline: downsample(market.sparkline_in_7d?.price ?? [], to: 56),
            fetchedAt: Date()
        )
    }

    /// The price of a coin on a past day, in a currency (CoinGecko /coins/{id}/history, one price per UTC day).
    /// The free public API refuses days more than 365 days back (HTTP 401/10012): that throws, like any failure.
    /// Nil when CoinGecko has no price that day (before the coin existed).
    static func historicalPrice(coinID: String, on date: Date, currency: String) async throws -> Double? {
        let parts = DateMath.calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let day = parts.day,
              let id = coinID.addingPercentEncoding(withAllowedCharacters: CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))),
              !id.isEmpty,
              var components = URLComponents(string: "https://api.coingecko.com/api/v3/coins/\(id)/history") else {
            throw ServiceError.badResponse
        }
        components.queryItems = [
            URLQueryItem(name: "date", value: String(format: "%02d-%02d-%04d", day, month, year)),
            URLQueryItem(name: "localization", value: "false"),
        ]
        guard let url = components.url else { throw ServiceError.badResponse }
        var request = URLRequest(url: url)
        request.timeoutInterval = 12
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        if let key = (Bundle.main.object(forInfoDictionaryKey: "CoinGeckoAPIKey") as? String)?.trimmed.nonEmpty {
            request.setValue(key, forHTTPHeaderField: "x-cg-demo-api-key")
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            throw ServiceError.badResponse
        }
        return historicalPrice(from: data, currency: currency)
    }

    /// The price of a /history answer in a currency (« cad » or « CAD »); nil without market data or price.
    static func historicalPrice(from data: Data, currency: String) -> Double? {
        guard let history = try? JSONDecoder().decode(History.self, from: data),
              let price = history.market_data?.current_price?[currency.lowercased()], price > 0 else { return nil }
        return price
    }

    private struct History: Decodable {
        struct MarketData: Decodable { let current_price: [String: Double]? }
        let market_data: MarketData?
    }

    static func downsample(_ values: [Double], to count: Int) -> [Double] {
        guard values.count > count, count > 1 else { return values }
        let step = Double(values.count - 1) / Double(count - 1)
        return (0..<count).map { values[Int((Double($0) * step).rounded())] }
    }

    private struct Market: Decodable {
        struct Sparkline: Decodable { let price: [Double] }
        let current_price: Double?
        let price_change_percentage_24h: Double?
        let sparkline_in_7d: Sparkline?
    }
}

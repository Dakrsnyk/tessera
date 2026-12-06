import Foundation

/// One security found by the search: a stock or an ETF, as Yahoo Finance names it.
struct StockSearchResult: Hashable, Identifiable {
    /// The Yahoo symbol, exchange suffix included (« XEQT.TO »).
    let symbol: String
    let name: String
    /// The marketplace as shown (« Toronto », « NASDAQ »); empty when unknown.
    let exchange: String
    /// `.stock` or `.etf` (funds count as ETFs).
    let kind: AssetKind
    var id: String { symbol }
}

/// Yahoo Finance's /v1/finance/search. Everything is optional: the service changes its fields without notice.
struct YahooSearchResponse: Decodable {
    struct Item: Decodable {
        let symbol: String?
        let shortname: String?
        let longname: String?
        let quoteType: String?
        let exchange: String?
        let exchDisp: String?
    }

    let quotes: [Item]?

    /// Stocks, ETFs and funds only, North American marketplaces first (the order of Yahoo otherwise).
    func results() -> [StockSearchResult] {
        let found = (quotes ?? []).compactMap { item -> (result: StockSearchResult, local: Bool)? in
            guard let symbol = item.symbol?.trimmed.nonEmpty, let type = item.quoteType?.uppercased() else { return nil }
            let kind: AssetKind
            switch type {
            case "EQUITY": kind = .stock
            case "ETF", "MUTUALFUND": kind = .etf
            default: return nil
            }
            let name = item.longname?.trimmed.nonEmpty ?? item.shortname?.trimmed.nonEmpty ?? symbol
            let place = item.exchDisp?.trimmed ?? ""
            let local = Self.northAmerican.contains((item.exchange ?? "").uppercased())
                || Self.northAmericanNames.contains(place.lowercased())
            return (StockSearchResult(symbol: symbol, name: name, exchange: place, kind: kind), local)
        }
        // Stable: the two groups keep the order of Yahoo.
        return found.filter(\.local).map(\.result) + found.filter { !$0.local }.map(\.result)
    }

    private static let northAmerican: Set<String> = ["TOR", "NEO", "CNQ", "VAN", "NMS", "NGM", "NCM", "NYQ", "ASE", "PCX", "BTS", "NAS", "NYS"]
    private static let northAmericanNames: Set<String> = ["toronto", "neo", "cse", "nasdaq", "nyse", "nyse arca", "nysearca", "nyse american", "tsxv", "cboe bzx"]
}

/// Yahoo Finance's /v8/finance/chart, the part that holds the price (`chart.result[0].meta`).
struct YahooChartResponse: Decodable {
    struct Meta: Decodable {
        let currency: String?
        let symbol: String?
        let regularMarketPrice: Double?
        let regularMarketTime: Double?
        let regularMarketChangePercent: Double?
        let chartPreviousClose: Double?
    }

    struct Entry: Decodable {
        let meta: Meta?
    }

    struct Chart: Decodable {
        let result: [Entry]?
    }

    let chart: Chart?

    /// Nil for an unknown symbol (`result` is null) or a reading without a price. Pence (GBp) and other
    /// hundredths of a currency are given in the whole currency, so one conversion fits all.
    func stockQuote(_ symbol: String, fetchedAt: Date) -> StockQuote? {
        guard let meta = chart?.result?.first?.meta, let rawPrice = meta.regularMarketPrice, rawPrice > 0 else { return nil }
        var currency = (meta.currency ?? "").trimmed
        var divisor = 1.0
        switch currency {
        case "GBp", "GBX": currency = "GBP"; divisor = 100
        case "ZAc": currency = "ZAR"; divisor = 100
        case "ILA": currency = "ILS"; divisor = 100
        default: currency = currency.uppercased()
        }
        let price = rawPrice / divisor
        var change = meta.regularMarketChangePercent
        if change == nil, let close = meta.chartPreviousClose, close > 0 { change = (rawPrice - close) / close * 100 }
        var quotedAt: Date?
        if let time = meta.regularMarketTime, time > 0 { quotedAt = Date(timeIntervalSince1970: time) }
        return StockQuote(symbol: symbol, price: price, changePercent: change ?? 0, fetchedAt: fetchedAt, quotedAt: quotedAt,
                          currency: currency.isEmpty ? nil : currency, source: "Yahoo Finance")
    }
}

/// Search and prices of stocks and ETFs from Yahoo Finance (no key). Yahoo refuses requests without a
/// User-Agent (HTTP 429). Prices can be delayed.
enum StockSearchService {
    static let userAgent = "Ardane/1.0 (iOS)"
    private static let hosts = ["query1.finance.yahoo.com", "query2.finance.yahoo.com"]

    /// The stocks and ETFs matching what was typed (a name or a symbol), at most ten.
    static func search(_ text: String) async throws -> [StockSearchResult] {
        let query = text.trimmed
        guard !query.isEmpty else { return [] }
        let items = [
            URLQueryItem(name: "q", value: query),
            URLQueryItem(name: "quotesCount", value: "10"),
            URLQueryItem(name: "newsCount", value: "0"),
            URLQueryItem(name: "listsCount", value: "0"),
        ]
        let data = try await fetch(path: "/v1/finance/search", items: items)
        guard let response = try? JSONDecoder().decode(YahooSearchResponse.self, from: data) else { throw ServiceError.decoding }
        return response.results()
    }

    /// The current price of a Yahoo symbol, with its currency. Throws for an unknown symbol.
    static func quote(_ symbol: String, now: Date = Date()) async throws -> StockQuote {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/")
        guard let encoded = symbol.trimmed.addingPercentEncoding(withAllowedCharacters: allowed), !encoded.isEmpty else {
            throw ServiceError.badResponse
        }
        let items = [URLQueryItem(name: "range", value: "1d"), URLQueryItem(name: "interval", value: "1d")]
        let data = try await fetch(path: "/v8/finance/chart/\(encoded)", items: items, encodedPath: true)
        guard let response = try? JSONDecoder().decode(YahooChartResponse.self, from: data),
              let quote = response.stockQuote(symbol.trimmed, fetchedAt: now) else { throw ServiceError.decoding }
        return quote
    }

    /// One request, on query1 then query2 if the first fails. A cancelled search stops at once.
    private static func fetch(path: String, items: [URLQueryItem], encodedPath: Bool = false) async throws -> Data {
        var lastError: Error = ServiceError.badResponse
        for host in hosts {
            var components = URLComponents()
            components.scheme = "https"
            components.host = host
            if encodedPath { components.percentEncodedPath = path } else { components.path = path }
            components.queryItems = items
            guard let url = components.url else { continue }
            var request = URLRequest(url: url)
            request.timeoutInterval = 12
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                if let http = response as? HTTPURLResponse, http.statusCode == 404 { throw ServiceError.decoding }
                guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw ServiceError.badResponse }
                return data
            } catch let error as URLError where error.code == .cancelled {
                throw error
            } catch ServiceError.decoding {
                // An unknown symbol: the other host would answer the same.
                throw ServiceError.decoding
            } catch {
                lastError = error
            }
        }
        throw lastError
    }
}

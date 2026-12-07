import XCTest
@testable import Ardane

/// Search and prices of stocks and ETFs (Yahoo Finance): the answers are read without the network, the
/// filter and the order of the list, the currency of the price, and caches written before the currency existed.
final class StockSearchTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_796_420_000)

    private func search(_ json: String) throws -> [StockSearchResult] {
        try JSONDecoder().decode(YahooSearchResponse.self, from: Data(json.utf8)).results()
    }

    private func chart(_ json: String) throws -> YahooChartResponse {
        try JSONDecoder().decode(YahooChartResponse.self, from: Data(json.utf8))
    }

    // MARK: Search

    func testSearchKeepsStocksAndFundsAndPutsNorthAmericaFirst() throws {
        let json = #"""
        {"quotes":[
          {"exchange":"GER","shortname":"APPLE INC","quoteType":"EQUITY","symbol":"APC.F","longname":"Apple Inc.","exchDisp":"Frankfurt"},
          {"exchange":"NMS","shortname":"Apple Inc.","quoteType":"EQUITY","symbol":"AAPL","longname":"Apple Inc.","exchDisp":"NASDAQ"},
          {"exchange":"CCC","shortname":"Bitcoin USD","quoteType":"CRYPTOCURRENCY","symbol":"BTC-USD","exchDisp":"CCC"},
          {"exchange":"TOR","shortname":"ISHARES CORE EQUITY ETF","quoteType":"ETF","symbol":"XEQT.TO","longname":"iShares Core Equity ETF Portfolio","exchDisp":"Toronto"},
          {"exchange":"NAS","shortname":"A FUND","quoteType":"MUTUALFUND","symbol":"AFUND","exchDisp":"Nasdaq"},
          {"exchange":"NYQ","quoteType":"INDEX","symbol":"^GSPC"}
        ],"news":[]}
        """#
        let results = try search(json)
        XCTAssertEqual(results.map(\.symbol), ["AAPL", "XEQT.TO", "AFUND", "APC.F"])
        XCTAssertEqual(results[1].name, "iShares Core Equity ETF Portfolio")
        XCTAssertEqual(results[1].exchange, "Toronto")
        XCTAssertEqual(results[1].kind, .etf)
        XCTAssertEqual(results[0].kind, .stock)
        // A fund counts as an ETF; a missing long name falls back to the short one.
        XCTAssertEqual(results[2].kind, .etf)
        XCTAssertEqual(results[2].name, "A FUND")
    }

    func testSearchWithoutQuotesIsEmpty() throws {
        XCTAssertTrue(try search(#"{"quotes":[]}"#).isEmpty)
        XCTAssertTrue(try search(#"{}"#).isEmpty)
    }

    // MARK: Chart

    func testChartGivesThePriceItsCurrencyAndTheChange() throws {
        let json = #"{"chart":{"result":[{"meta":{"currency":"CAD","symbol":"XEQT.TO","regularMarketTime":1796417984,"regularMarketPrice":44.25,"regularMarketChangePercent":-1.139,"chartPreviousClose":44.76,"longName":"iShares Core Equity ETF Portfolio","shortName":"ISHARES CORE EQUITY ETF"}}],"error":null}}"#
        let quote = try XCTUnwrap(chart(json).stockQuote("XEQT.TO", fetchedAt: now))
        XCTAssertEqual(quote.symbol, "XEQT.TO")
        XCTAssertEqual(quote.price, 44.25, accuracy: 0.0001)
        XCTAssertEqual(quote.currency, "CAD")
        XCTAssertEqual(quote.changePercent, -1.139, accuracy: 0.0001)
        XCTAssertEqual(quote.quotedAt, Date(timeIntervalSince1970: 1_796_417_984))
        XCTAssertEqual(quote.fetchedAt, now)
        XCTAssertEqual(quote.source, "Yahoo Finance")
    }

    func testChartWithoutPercentComputesItFromThePreviousClose() throws {
        let json = #"{"chart":{"result":[{"meta":{"currency":"USD","regularMarketPrice":110,"chartPreviousClose":100}}],"error":null}}"#
        let quote = try XCTUnwrap(chart(json).stockQuote("X", fetchedAt: now))
        XCTAssertEqual(quote.changePercent, 10, accuracy: 0.0001)
        XCTAssertNil(quote.quotedAt)
        XCTAssertEqual(quote.priceTime, now)
    }

    func testChartForAnUnknownSymbolGivesNoQuote() throws {
        let json = #"{"chart":{"result":null,"error":{"code":"Not Found","description":"No data found, symbol may be delisted"}}}"#
        XCTAssertNil(try chart(json).stockQuote("NOPE", fetchedAt: now))
        XCTAssertNil(try chart(#"{"chart":{"result":[{"meta":{"currency":"USD","regularMarketPrice":0}}]}}"#).stockQuote("ZERO", fetchedAt: now))
    }

    func testPenceAreGivenInPounds() throws {
        let json = #"{"chart":{"result":[{"meta":{"currency":"GBp","regularMarketPrice":850,"chartPreviousClose":800}}]}}"#
        let quote = try XCTUnwrap(chart(json).stockQuote("VOD.L", fetchedAt: now))
        XCTAssertEqual(quote.currency, "GBP")
        XCTAssertEqual(quote.price, 8.5, accuracy: 0.0001)
    }

    // MARK: Closing price on a past day

    /// Thursday 6, Friday 7 and Monday 10 March 2025, 14:30 UTC (9:30 in Toronto).
    private let dailyChart = #"""
    {"chart":{"result":[{"meta":{"currency":"CAD","symbol":"XEQT.TO","exchangeTimezoneName":"America/Toronto"},
    "timestamp":[1741271400,1741357800,1741617000],
    "indicators":{"quote":[{"close":[38.1,38.4,39.0]}]}}],"error":null}}
    """#

    func testCloseOnAWeekendIsFridays() throws {
        let close = try XCTUnwrap(chart(dailyChart).close(onOrBefore: "2025-03-08"))
        XCTAssertEqual(close.price, 38.4, accuracy: 0.0001)
        XCTAssertEqual(close.day, "2025-03-07")
        XCTAssertEqual(close.currency, "CAD")
        // The day itself counts; a later day takes the last known close.
        XCTAssertEqual(try XCTUnwrap(chart(dailyChart).close(onOrBefore: "2025-03-06")).price, 38.1, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(chart(dailyChart).close(onOrBefore: "2025-03-10")).price, 39.0, accuracy: 0.0001)
    }

    func testCloseSkipsNullCloses() throws {
        let json = #"{"chart":{"result":[{"meta":{"currency":"USD"},"timestamp":[1741271400,1741357800],"indicators":{"quote":[{"close":[38.1,null]}]}}]}}"#
        let close = try XCTUnwrap(chart(json).close(onOrBefore: "2025-03-08"))
        XCTAssertEqual(close.price, 38.1, accuracy: 0.0001)
        XCTAssertEqual(close.day, "2025-03-06")
    }

    func testCloseBeforeTheFirstCandleIsNil() throws {
        XCTAssertNil(try chart(dailyChart).close(onOrBefore: "2025-03-05"))
        XCTAssertNil(try chart(#"{"chart":{"result":[{"meta":{"currency":"USD"}}]}}"#).close(onOrBefore: "2025-03-05"))
        XCTAssertNil(try chart(#"{"chart":{"result":null}}"#).close(onOrBefore: "2025-03-05"))
    }

    func testCloseReadsTheDayInTheMarketsTimeZone() throws {
        // 23:00 UTC on the 6th is already the 7th in Sydney.
        let json = #"{"chart":{"result":[{"meta":{"currency":"AUD","exchangeTimezoneName":"Australia/Sydney"},"timestamp":[1741302000],"indicators":{"quote":[{"close":[10.5]}]}}]}}"#
        XCTAssertNil(try chart(json).close(onOrBefore: "2025-03-06"))
        XCTAssertEqual(try XCTUnwrap(chart(json).close(onOrBefore: "2025-03-07")).day, "2025-03-07")
    }

    func testCloseInPenceIsGivenInPounds() throws {
        let json = #"{"chart":{"result":[{"meta":{"currency":"GBp"},"timestamp":[1741271400],"indicators":{"quote":[{"close":[850]}]}}]}}"#
        let close = try XCTUnwrap(chart(json).close(onOrBefore: "2025-03-06"))
        XCTAssertEqual(close.currency, "GBP")
        XCTAssertEqual(close.price, 8.5, accuracy: 0.0001)
    }

    func testCoinGeckoHistoryGivesThePriceInTheCurrency() {
        let json = #"{"id":"bitcoin","market_data":{"current_price":{"cad":120000.5,"usd":85000}}}"#
        XCTAssertEqual(CryptoService.historicalPrice(from: Data(json.utf8), currency: "CAD") ?? 0, 120000.5, accuracy: 0.001)
        XCTAssertNil(CryptoService.historicalPrice(from: Data(json.utf8), currency: "EUR"))
        XCTAssertNil(CryptoService.historicalPrice(from: Data(#"{"id":"bitcoin"}"#.utf8), currency: "CAD"))
        XCTAssertNil(CryptoService.historicalPrice(from: Data(#"{"error":{"status":{"error_code":10012}}}"#.utf8), currency: "CAD"))
    }

    // MARK: Holding purchase date

    func testHoldingSavedWithoutPurchaseDateStillReads() throws {
        let old = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","kind":"etf","name":"XEQT","symbol":"XEQT.TO","quantity":10,"costBasis":300}"#
        let holding = try JSONDecoder().decode(Holding.self, from: Data(old.utf8))
        XCTAssertNil(holding.purchaseDate)
        XCTAssertNil(holding.manualPrice)
        XCTAssertEqual(holding.quantity, 10)
    }

    func testHoldingKeepsItsPurchaseDate() throws {
        let day = Date(timeIntervalSince1970: 1_741_230_000)
        let holding = Holding(kind: .stock, name: "A", symbol: "A", quantity: 1, costBasis: 10, purchaseDate: day)
        let back = try JSONDecoder().decode(Holding.self, from: JSONEncoder().encode(holding))
        XCTAssertEqual(back.purchaseDate, day)
        XCTAssertEqual(back, holding)
    }

    // MARK: Caches

    func testOldStockCacheWithoutCurrencyStillReads() throws {
        let old = #"{"symbol":"AAPL","price":190,"changePercent":-0.5,"fetchedAt":1760000000}"#
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .secondsSince1970
        let quote = try decoder.decode(StockQuote.self, from: Data(old.utf8))
        XCTAssertNil(quote.currency)
        XCTAssertNil(quote.source)
        XCTAssertEqual(quote.price, 190)
    }
}

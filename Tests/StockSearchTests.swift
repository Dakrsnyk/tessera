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

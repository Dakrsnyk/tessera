import Foundation
import WidgetKit

/// Builds the tile of every mini-app widget from the payload, at the entry's date.
enum TileFactory {
    static func make(_ context: RenderContext) -> Tile {
        var tile = build(context)
        tile.isSensitive = isSensitive(context.design.kind)
        if let symbol = context.options.iconSymbol { tile.symbol = symbol }
        return tile
    }

    /// Amounts of money are hidden while the iPhone is locked: the widgets of Budget, Placements,
    /// Mon entreprise and Sociétés cotées, the Money dashboard and the finance analysis. Public market
    /// figures that hold none of the person's money (the crypto price, the market) stay readable.
    static func isSensitive(_ kind: WidgetKind) -> Bool {
        switch kind.category {
        case .finance, .business, .markets: return true
        case .investing: return kind != .crypto && kind != .marketOverview
        default: return kind == .moneyDashboard || kind == .aiFinance
        }
    }

    private static func build(_ context: RenderContext) -> Tile {
        let kind = context.design.kind
        switch kind.category {
        case .time: return TimeTiles.make(context)
        case .productivity, .wellbeing: return ProductivityTiles.make(context)
        case .nutrition: return NutritionTiles.make(context)
        case .fitness: return FitnessTiles.make(context)
        case .finance, .investing: return MoneyTiles.make(context)
        case .business, .markets: return BusinessTiles.make(context)
        case .student: return StudentTiles.make(context)
        case .travel: return TravelTiles.make(context)
        case .car: return CarTiles.make(context)
        case .dashboards: return DashboardTiles.make(context)
        // Drawn by their own views (`PhotoCollageView`, `QuoteWidgetView`).
        case .memories: return placeholder(kind)
        }
    }

    static func placeholder(_ kind: WidgetKind) -> Tile {
        Tile(title: kind.title, symbol: kind.symbol)
    }
}

/// Formatting shortcuts shared by the tile builders.
enum TF {
    static func int(_ value: Double) -> String {
        Fmt.number(Int(safely: value.rounded()))
    }

    static func decimal(_ value: Double, _ digits: Int = 1) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Fmt.locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = digits
        formatter.maximumFractionDigits = digits
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    /// "1,2" / "0,08" / "150": up to 4 decimals, without trailing zeros.
    static func quantity(_ value: Double) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Fmt.locale
        formatter.numberStyle = .decimal
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = 4
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    static func money(_ value: Double, _ currency: String, decimals: Int = 0) -> String {
        Fmt.money(value, currency: currency, decimals: decimals)
    }

    static func days(_ count: Int) -> String {
        abs(count) > 1 ? tr("jours") : tr("jour")
    }

    /// "aujourd'hui", "demain", "dans 3 jours", "hier", "il y a 4 jours"
    static func relativeDay(_ date: Date, from now: Date) -> String {
        let days = DateMath.daysBetween(now, date)
        switch days {
        case 0: return tr("aujourd'hui")
        case 1: return tr("demain")
        case -1: return tr("hier")
        case 2...: return tr("dans \(days) jours")
        default: return tr("il y a \(-days) jours")
        }
    }

    /// "Auj." / "Demain" / "3 j" / "En retard", for narrow rows.
    static func shortRelativeDay(_ date: Date, from now: Date) -> String {
        let days = DateMath.daysBetween(now, date)
        switch days {
        case 0: return tr("Auj.")
        case 1: return tr("Demain")
        case 2...: return tr("\(days) j")
        default: return tr("En retard")
        }
    }

    /// "dans 2 h 10" / "dans 12 min" / "dans 3 jours"
    static func relativeTime(_ date: Date, from now: Date) -> String {
        let seconds = date.timeIntervalSince(now)
        if seconds <= 0 { return tr("maintenant") }
        if seconds < 3600 { return tr("dans \(max(1, Int(seconds / 60))) min") }
        // Non-breaking spaces keep "4 h 18" on one line.
        if seconds < 86_400 { return tr("dans \(Fmt.hours(seconds / 3600))").replacingOccurrences(of: " ", with: "\u{00A0}") }
        return relativeDay(date, from: now)
    }

    static func time(_ date: Date, _ context: RenderContext, zone: TimeZone = .current) -> String {
        Fmt.time(date, uses24Hour: context.settings.uses24HourClock, timeZone: zone)
    }

    static func weekdayLetters() -> [String] {
        DateMath.weekdaySymbols()
    }

    /// Index of today in a Monday-first week.
    static func todayIndex(_ now: Date) -> Int {
        FitnessMath.isoWeekday(now) - 1
    }

    static func shortName(_ name: String, words: Int = 2) -> String {
        name.split(separator: " ").prefix(words).joined(separator: " ")
    }
}

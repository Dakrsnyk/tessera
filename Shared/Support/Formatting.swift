import Foundation

/// Formatting helpers shared by the app and the widgets. Three settings, kept apart:
/// - the language (`Localization.language`): which translation the texts use;
/// - the regional format (`locale`): that language with the region of the iPhone, for the way dates and
///   numbers are written (French in Canada: "2 200 $", "sam. 27 sept.");
/// - the time zone (`timeZone`): always the iPhone's own, following it when it changes (travel, daylight
///   saving time). It never comes from the language or the region: switching Ardane from French to English
///   changes how a time is written, never the time itself. Only a feature made for it (a world clock, a
///   trip's local time) shows another zone, passed explicitly.
enum Fmt {
    static let locale: Locale = makeLocale(language: Localization.language, region: Locale.current.region)

    /// The iPhone's time zone, kept up to date by the system.
    static var timeZone: TimeZone { .autoupdatingCurrent }

    static let calendar: Calendar = makeCalendar(locale: locale, timeZone: .autoupdatingCurrent)

    /// The regional format for a language: the language's own words with the iPhone's region. It carries
    /// no time zone.
    static func makeLocale(language: String, region: Locale.Region?) -> Locale {
        var components = Locale.Components(identifier: language)
        if let region { components.region = region }
        components.timeZone = nil
        return Locale(components: components)
    }

    /// The calendar every date is computed with (Monday first, ISO weeks), in the given time zone, whatever
    /// the language.
    static func makeCalendar(locale: Locale, timeZone: TimeZone) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.locale = locale
        cal.firstWeekday = 2
        cal.minimumDaysInFirstWeek = 4
        cal.timeZone = timeZone
        return cal
    }

    static func format(_ date: Date, template: String, timeZone: TimeZone = Fmt.timeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.timeZone = timeZone
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter.string(from: date)
    }

    static func time(_ date: Date, uses24Hour: Bool, timeZone: TimeZone = Fmt.timeZone) -> String {
        time(date, uses24Hour: uses24Hour, timeZone: timeZone, locale: locale)
    }

    /// A time written for a regional format: the language changes the writing, never the hour.
    static func time(_ date: Date, uses24Hour: Bool, timeZone: TimeZone, locale: Locale) -> String {
        let formatter = DateFormatter()
        formatter.locale = uses24Hour ? locale : Locale(identifier: "en_US")
        formatter.timeZone = timeZone
        formatter.dateFormat = uses24Hour ? "HH:mm" : "h:mm"
        return formatter.string(from: date)
    }

    /// « Heure sur 24 h » of the app's settings, for its own screens (`clock`). The widgets read it in their payload.
    static var uses24HourClock = true

    /// A time in a screen of the app, as chosen in the settings: « 14:30 » or « 2:30 PM ».
    static func clock(_ date: Date, timeZone: TimeZone = Fmt.timeZone) -> String {
        let text = time(date, uses24Hour: uses24HourClock, timeZone: timeZone)
        return uses24HourClock ? text : "\(text) \(meridiem(date, timeZone: timeZone))"
    }

    /// The same for an entry of the schedule (minutes after midnight): « 9:00 » or « 9:00 AM ».
    static func clock(minute: Int) -> String {
        let hour = minute / 60, rest = minute % 60
        guard !uses24HourClock else { return String(format: "%d:%02d", hour, rest) }
        return String(format: "%d:%02d", (hour + 11) % 12 + 1, rest) + (hour % 24 < 12 ? " AM" : " PM")
    }

    /// An hour down the side of a schedule: « 14h » or « 2 PM ».
    static func hourMark(_ minute: Int, uses24Hour: Bool) -> String {
        let hour = minute / 60
        guard !uses24Hour else { return "\(hour)h" }
        return "\((hour + 11) % 12 + 1) \(hour % 24 < 12 ? "AM" : "PM")"
    }

    static func meridiem(_ date: Date, timeZone: TimeZone = Fmt.timeZone) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US")
        formatter.timeZone = timeZone
        formatter.dateFormat = "a"
        return formatter.string(from: date)
    }

    /// "samedi 27 septembre"
    static func longDay(_ date: Date) -> String {
        firstOfMonth(format(date, template: "EEEEdMMMM"), date).capitalizedFirst
    }

    /// "sam. 27 sept."
    static func shortDay(_ date: Date) -> String {
        firstOfMonth(format(date, template: "EEEdMMM"), date).capitalizedFirst
    }

    /// French writes the first day of a month "1er".
    static func firstOfMonth(_ text: String, _ date: Date) -> String {
        guard Localization.isFrench, DateMath.calendar.component(.day, from: date) == 1 else { return text }
        return text.replacingOccurrences(of: " 1 ", with: " 1er ")
    }

    static func weekday(_ date: Date) -> String {
        format(date, template: "EEEE").capitalizedFirst
    }

    /// Jour de la semaine au milieu d'une phrase, selon la langue : « dimanche », « Sunday », « Sonntag », « domingo ».
    static func weekdayInSentence(_ date: Date) -> String {
        format(date, template: "EEEE")
    }

    static func month(_ date: Date) -> String {
        format(date, template: "MMMM").capitalizedFirst
    }

    static func monthYear(_ date: Date) -> String {
        format(date, template: "MMMMyyyy").capitalizedFirst
    }

    static func money(_ value: Double, currency: String, decimals: Int = 2) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .currency
        formatter.currencyCode = currency
        formatter.minimumFractionDigits = decimals
        formatter.maximumFractionDigits = decimals
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    static func signedMoney(_ value: Double, currency: String, decimals: Int = 2) -> String {
        let sign = value < 0 ? "−" : "+"
        return sign + money(abs(value), currency: currency, decimals: decimals)
    }

    /// Compact prices for crypto: 64 210 $ / 0,5123 $
    static func price(_ value: Double, currency: String) -> String {
        let decimals: Int
        switch value {
        case 1_000...: decimals = 0
        case 1..<1_000: decimals = 2
        default: decimals = 4
        }
        return money(value, currency: currency, decimals: decimals)
    }

    static func percent(_ fraction: Double, decimals: Int = 0) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .percent
        formatter.roundingMode = .halfUp
        formatter.minimumFractionDigits = decimals
        formatter.maximumFractionDigits = decimals
        return formatter.string(from: NSNumber(value: fraction)) ?? "\(Int(fraction * 100)) %"
    }

    static func signedPercent(_ value: Double, decimals: Int = 1) -> String {
        let sign = value < 0 ? "−" : "+"
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .percent
        formatter.minimumFractionDigits = decimals
        formatter.maximumFractionDigits = decimals
        return sign + (formatter.string(from: NSNumber(value: abs(value) / 100)) ?? "\(abs(value)) %")
    }

    static func number(_ value: Int) -> String {
        let formatter = NumberFormatter()
        formatter.locale = locale
        formatter.numberStyle = .decimal
        return formatter.string(from: NSNumber(value: value)) ?? "\(value)"
    }

    static func plural(_ count: Int, _ singular: String, _ plural: String) -> String {
        // French counts 0 and 1 as singular, the other languages only 1.
        let isSingular = Localization.isFrench ? abs(count) <= 1 : abs(count) == 1
        return "\(number(count)) \(isSingular ? singular : plural)"
    }
}

extension String {
    var capitalizedFirst: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }

    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension Int {
    /// The whole number nearest to a value that may have none (NaN, infinite, or beyond what an Int holds):
    /// entered figures can be anything, and `Int(_:)` would stop the app on them.
    init(safely value: Double) {
        guard value.isFinite else {
            self = 0
            return
        }
        self = Int(Swift.min(Swift.max(value, -9e15), 9e15))
    }
}

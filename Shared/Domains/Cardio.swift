import Foundation

/// The kind of machine or activity of a cardio exercise: it decides what is asked (duration and distance always;
/// incline, floors or level by machine). A cardio exercise never has reps or a load in kg.
enum CardioKind: String, Codable, CaseIterable {
    case run, cycle, stairs, rowing, elliptical

    /// Library exercises that are cardio by machine (ids saved in the sets: never renamed).
    private static let ids: [String: CardioKind] = [
        "treadmill": .run, "running": .run, "walking": .run, "incline-walk": .run,
        "cycling": .cycle, "spinning": .cycle, "rowing-machine": .rowing,
        "elliptical": .elliptical, "stair-climber": .stairs
    ]

    /// Whole words (lowercase, no accents) of a name typed by hand. Whole words only: « développé » holds « velo ».
    private static let words: [(CardioKind, Set<String>)] = [
        (.elliptical, ["elliptique", "elliptical", "eliptica", "ellittica", "crosstrainer"]),
        (.stairs, ["stairmaster", "stepper", "escalier", "escaliers", "stair", "stairs", "escada", "escalera", "treppe"]),
        (.rowing, ["rameur", "rower", "aviron", "remo", "rudergerat", "vogatore"]),
        (.cycle, ["velo", "bike", "cycling", "spinning", "bicicleta", "fahrrad", "bicicletta", "cyclisme"]),
        (.run, ["tapis", "treadmill", "course", "running", "jogging", "footing", "cinta", "laufband", "tapis-roulant", "corrida", "esteira"])
    ]

    /// The cardio kind of an exercise, nil for a strength exercise.
    static func detect(name: String, exerciseID: String? = nil) -> CardioKind? {
        if let exerciseID, let kind = ids[exerciseID] { return kind }
        let folded = name.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased()
        let tokens = Set(folded.split { !$0.isLetter && $0 != "-" }.map(String.init))
        return words.first { !$0.1.isDisjoint(with: tokens) }?.0
    }

    var usesIncline: Bool { self == .run }
    var usesFloors: Bool { self == .stairs }
    var usesLevel: Bool { self == .cycle || self == .elliptical || self == .rowing }
}

/// What a cardio set holds: the duration and distance, and by machine the incline, floors, level and calories.
struct CardioEntry: Codable, Hashable {
    var minutes: Double = 0
    /// Always saved in kilometres: miles are only shown.
    var km: Double = 0
    var incline: Double = 0
    var floors: Int = 0
    var level: Int = 0
    var calories: Int = 0

    init(minutes: Double = 0, km: Double = 0, incline: Double = 0, floors: Int = 0, level: Int = 0, calories: Int = 0) {
        self.minutes = minutes
        self.km = km
        self.incline = incline
        self.floors = floors
        self.level = level
        self.calories = calories
    }

    enum CodingKeys: String, CodingKey { case minutes, km, incline, floors, level, calories }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        minutes = c.value(.minutes, 0)
        km = c.value(.km, 0)
        incline = c.value(.incline, 0)
        floors = c.value(.floors, 0)
        level = c.value(.level, 0)
        calories = c.value(.calories, 0)
    }

    /// km/h from the duration and the distance, nil when one is missing.
    var speedKmh: Double? {
        guard minutes > 0, km > 0 else { return nil }
        return km / (minutes / 60)
    }

    /// Minutes per km, nil when the duration or the distance is missing.
    var paceMinPerKm: Double? {
        guard minutes > 0, km > 0 else { return nil }
        return minutes / km
    }

    static let kmPerMile = 1.609344

    /// A number in the interface's language, up to `digits` decimals.
    static func num(_ value: Double, _ digits: Int = 1) -> String {
        value.formatted(.number.precision(.fractionLength(0...digits)).locale(Fmt.locale))
    }

    static func distanceValue(km: Double, in system: UnitSystem) -> Double {
        system == .imperial ? km / kmPerMile : km
    }

    static func km(fromTyped value: Double, in system: UnitSystem) -> Double {
        system == .imperial ? value * kmPerMile : value
    }

    static func distanceUnit(_ system: UnitSystem) -> String { system == .imperial ? tr("mi") : tr("km") }

    /// "12,5 km" or "7,8 mi" (one decimal).
    static func distanceText(km: Double, in system: UnitSystem) -> String {
        let value = (distanceValue(km: km, in: system) * 10).rounded() / 10
        return "\(Self.num(value)) \(distanceUnit(system))"
    }

    /// "5:24 /km" (or /mi), nil without duration and distance.
    func paceText(in system: UnitSystem) -> String? {
        guard let pace = paceMinPerKm else { return nil }
        let perUnit = system == .imperial ? pace * Self.kmPerMile : pace
        let total = Int(safely: (perUnit * 60).rounded())
        return "\(total / 60):\(String(format: "%02d", total % 60)) /\(Self.distanceUnit(system))"
    }

    /// "30 min · 5,0 km · 10,0 km/h · 2 % · niveau 6": only what is filled in.
    func summary(in system: UnitSystem) -> String {
        var parts: [String] = []
        if minutes > 0 { parts.append(tr("\(Self.num(minutes.rounded(), 0)) min")) }
        if km > 0 { parts.append(Self.distanceText(km: km, in: system)) }
        if let speed = speedKmh {
            let shown = (Self.distanceValue(km: speed, in: system) * 10).rounded() / 10
            parts.append("\(Self.num(shown)) \(Self.distanceUnit(system))/h")
        }
        if incline > 0 { parts.append("\(Self.num(incline)) %") }
        if floors > 0 { parts.append(tr("\(floors) étages")) }
        if level > 0 { parts.append(tr("niveau \(level)")) }
        if calories > 0 { parts.append(tr("\(calories) kcal")) }
        // An old routine whose exercise became cardio by its name has no figures yet: never an empty text.
        return parts.isEmpty ? tr("Cardio") : parts.joined(separator: " · ")
    }
}

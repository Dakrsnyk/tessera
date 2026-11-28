import Foundation

/// URLs opened when the user taps a widget. Scheme: tessera://
enum DeepLink: Equatable {
    case design(UUID)
    case premium
    case tasks
    case habits
    case hydration
    case money
    case calendarAccess
    case explore
    /// A mini-app space (Nutrition, Fitness, Budget…), by its raw value.
    case space(String)
    case store
    /// The barcode scanner of the Nutrition space, opened from a Nutrition widget.
    case scanFood
    /// The small « Nouvelle dépense » sheet (amount + label), opened from the « Dépense rapide » widget.
    case addExpense

    static let scheme = "tessera"

    var url: URL {
        var components = URLComponents()
        components.scheme = Self.scheme
        switch self {
        case let .design(id):
            components.host = "design"
            components.path = "/\(id.uuidString)"
        case .premium: components.host = "premium"
        case .tasks: components.host = "tasks"
        case .habits: components.host = "habits"
        case .hydration: components.host = "hydration"
        case .money: components.host = "money"
        case .calendarAccess: components.host = "calendar"
        case .explore: components.host = "explore"
        case let .space(id):
            components.host = "space"
            components.path = "/\(id)"
        case .store: components.host = "store"
        case .scanFood: components.host = "scan-food"
        case .addExpense: components.host = "add-expense"
        }
        return components.url ?? URL(string: "tessera://explore")!
    }

    init?(url: URL) {
        guard url.scheme == Self.scheme, let host = url.host else { return nil }
        switch host {
        case "design":
            guard let id = UUID(uuidString: url.lastPathComponent) else { return nil }
            self = .design(id)
        case "premium": self = .premium
        case "tasks": self = .tasks
        case "habits": self = .habits
        case "hydration": self = .hydration
        case "money": self = .money
        case "calendar": self = .calendarAccess
        case "explore": self = .explore
        case "space":
            let id = url.lastPathComponent
            guard !id.isEmpty, id != "/" else { return nil }
            self = .space(id)
        case "store": self = .store
        case "scan-food": self = .scanFood
        case "add-expense": self = .addExpense
        default: return nil
        }
    }
}

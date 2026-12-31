import Foundation

/// A button inside a widget. Each case maps to one App Intent (see `TileActionButton`).
enum TileAction: Hashable {
    // The set buttons carry the position they are drawn for: a double tap counts once (`WorkoutPosition`).
    case completeSet(WorkoutPosition?)
    /// « Passer »: the set is passed, not counted (see `FitnessState.skipSet`).
    case skipSet(WorkoutPosition?)
    /// Takes back the last « Série faite » or « Passer » (see `FitnessState.undoLastSet`).
    case undoSet(WorkoutPosition?)
    /// Drops a session started by mistake, before any set (see `FitnessState.cancelActive`).
    case cancelWorkout
    /// « Commencer » of « Séance du jour »: starts today's session, no set done (see `FitnessState.startPlannedSession`).
    case startWorkout
    case logFood(String)
    case quickExpense(String)
    case counter(String, Int)
    case toggleProjectTask(String, String)
    case revealCard
    case gradeCard(Bool)
    case toggleAssignment(String)
    case startFocus(Int)
    case toggleHabit(String)
    /// Opens the app on the barcode scanner. Widgets can't use the camera: this is a link, which works
    /// on medium and large widgets (see `RenderContext.allowsLinks`).
    case scanFood
    /// Opens the app on the « Nouvelle dépense » sheet (a link, like `scanFood`).
    case addExpense
}

struct TileButton: Hashable {
    var title: String
    var symbol: String
    var action: TileAction
    var isProminent = false
    /// A small icon-only button (the fitness back arrow), drawn before the others.
    var isIconOnly = false
}

struct TileRow: Hashable, Identifiable {
    var id: String
    var title: String
    var value: String? = nil
    var detail: String? = nil
    var symbol: String? = nil
    var colorHex: String? = nil
    var progress: Double? = nil
    /// Shows a checkbox; tapping it runs `action`.
    var isDone: Bool? = nil
    var action: TileAction? = nil
    var isHighlighted = false
    /// The value is an amount of money: iOS hides it while the iPhone is locked (see `Tile.isSensitive`).
    var isSensitive = false
}

struct TileSegment: Hashable {
    var label: String
    var value: Double
    var colorHex: String
}

/// The chart or graphic of a widget, drawn by `TileVisualView`.
enum TileVisual: Hashable {
    case none
    case ring(Double)
    case bar(Double)
    /// Vertical bars (oldest first), with optional labels and the index to highlight.
    case bars([Double], labels: [String], highlight: Int?)
    case line([Double])
    case segments([TileSegment])
    /// Monday-first week: true = done, false = missed, nil = future or not planned.
    case week([Bool?])
    /// A month as dots: the offset of the 1st (0 = Monday), marked days (1-based) and today.
    case month(days: Int, offset: Int, marked: Set<Int>, today: Int?)
    /// Rows of seven days (habits × week).
    case grid(names: [String], rows: [[Bool?]], colors: [String])
    case symbol(String)
    /// Sun course between sunrise and sunset, 0 to 1 (nil at night).
    case sun(progress: Double?, sunrise: String, sunset: String)
    /// A live countdown bar.
    case timer(Date, Date)
    /// The week's schedule: Monday-first columns, blocks between the first and last hour shown,
    /// and today's column (0 = Monday).
    /// A week (Monday first): its blocks, today's column, the day numbers, the hours shown (minutes).
    case schedule([ScheduleBlock], today: Int?, dates: [Int], firstMinute: Int, lastMinute: Int)

    /// The week's schedule is the one chart that takes all the height a large widget leaves.
    var isSchedule: Bool {
        if case .schedule = self { return true }
        return false
    }
}

/// One entry of the week's schedule, placed in its day's column (0 = Monday). `start` and `end` are
/// fractions of the hours shown (0 = the first, 1 = the last).
struct ScheduleBlock: Hashable {
    var day: Int
    var start: Double
    var end: Double
    var colorHex: String
    var title: String
    /// Its start time, written in the block when there is room.
    var time: String?
    /// Where it takes place (a classroom, an address), written under the title when there is room.
    var room: String? = nil
    /// An event of the whole day: in the band under the dates, not in the hours.
    var isWholeDay = false
    /// Events at the same time share the day's column: its place, and how many there are.
    var lane = 0
    var lanes = 1

    /// Gives each group of overlapping blocks its places side by side (three at most).
    static func placed(_ blocks: [ScheduleBlock]) -> [ScheduleBlock] {
        var result = blocks.filter(\.isWholeDay)
        for day in 0..<7 {
            let sorted = blocks.filter { !$0.isWholeDay && $0.day == day }.sorted { ($0.start, $1.end) < ($1.start, $0.end) }
            var group: [ScheduleBlock] = []
            var ends: [Double] = []
            func close() {
                result += group.map { block in
                    var block = block
                    block.lanes = max(1, ends.count)
                    return block
                }
                group = []
                ends = []
            }
            for block in sorted {
                if let last = ends.max(), block.start >= last { close() }
                var block = block
                if let free = ends.firstIndex(where: { $0 <= block.start }) {
                    block.lane = free
                    ends[free] = block.end
                } else if ends.count < 3 {
                    block.lane = ends.count
                    ends.append(block.end)
                } else {
                    block.lane = 2
                    ends[2] = max(ends[2], block.end)
                }
                group.append(block)
            }
            close()
        }
        return result
    }
}

struct TileEmpty: Hashable {
    var symbol: String
    var title: String
    var message: String
}

/// What a data widget shows, independent of its size. Builders fill it from the user's data;
/// `TileView` lays it out for small, medium, large and Lock Screen widgets.
struct Tile: Hashable {
    var title: String
    var symbol: String
    var value: String = "—"
    var unit: String? = nil
    var caption: String? = nil
    var detail: String? = nil
    /// Colors the main value: true = positive (green), false = negative (red).
    var trend: Bool? = nil
    var visual: TileVisual = .none
    var rows: [TileRow] = []
    var buttons: [TileButton] = []
    /// A small button at the top right of medium and large widgets (the Nutrition scanner).
    var headerButton: TileButton? = nil
    /// When set, the value is a live countdown to the end of this range.
    var timer: ClosedRange<Date>? = nil
    var empty: TileEmpty? = nil
    /// Lock Screen texts.
    var inline: String? = nil
    var gauge: Double? = nil
    var shortValue: String? = nil
    /// Small print (data source or disclaimer), shown on medium and large widgets.
    var footnote: String? = nil
    /// Small widgets show the rows (a checklist or a list) instead of the big value.
    var compactRows = false
    /// « Ma semaine »: the color of a day's first event (Monday first), a dot on the day.
    var weekMarks: [String?] = []
    /// Lock Screen rectangular widget: a few figures side by side under the title, each with its bar
    /// (title = a short label, value, progress).
    var lockColumns: [TileRow] = []
    /// The ring's own color when the person picked no chart color (the calorie ring is orange). Not used without colors.
    var ringHex: String? = nil
    /// The figures are amounts of money (Budget, Placements, Mon entreprise, Sociétés cotées): the values
    /// are marked `privacySensitive`, so iOS hides them on the Lock Screen and in StandBy while the iPhone
    /// is locked. Titles and icons stay. Set by `TileFactory.make`.
    var isSensitive = false

    static func empty(_ title: String, symbol: String, message: String, emptySymbol: String? = nil) -> Tile {
        var tile = Tile(title: title, symbol: symbol)
        tile.empty = TileEmpty(symbol: emptySymbol ?? symbol, title: title, message: message)
        tile.inline = title
        return tile
    }
}

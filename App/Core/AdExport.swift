#if DEBUG
import SwiftUI
import UIKit
import WidgetKit

/// Test builds: the pieces of the ad films exported by the app itself, as PNG files with true transparency,
/// at any scale, hundreds per launch (`-screenshotScreen export`, `[adkit]` in a commit message).
/// The CI copies scripts/ad_export.txt to Documents/ad_export.txt in the app's container, launches the app,
/// waits for Documents/export/done.txt (one line per job: type, name, files written, then « ok », the
/// renderer used or « error: <reason> ») and takes the whole Documents/export folder.
///
/// One job per line, `<type> <name> key=value…` (`%20` for a space in a value, `#` for a comment):
/// - `widget <name> kind= family=small|medium|large|rect|circular|inline [theme=] [preset=] [palette=]
///   [accent=HEX] [look=<style id>] [layout=<LayoutKind>] [recolor=HEX] [template=] [scheme=light|dark] [ink=HEX] [scale=] [render=image|snapshot]`:
///   the widget as `WidgetPreview` draws it in the app, transparent around its rounded shape.
/// - `styles <name> [page=1] [per=20] kind= [family=small|medium|large] [scale=]`: a page of the style library as
///   the Studio's Style tab shows it (one picture; a page past the end writes no file and says so).
///   `[ids=a,b] [cols=1] [nolock=1] [date= time= meal=photo]`: chosen styles; nolock=1 as a subscriber sees them (ads).
/// - `setupwidgets <name> setup= [wall=] [scale=]`: every widget of a Store setup as the setup draws it
///   (`<name>-<index>.png`, then the Lock Screen ones), and `<name>.json` (index, kind, family, place).
/// - `home <name> setup= [wall=]`, `lock <name> setup= [wall=]`, `wall <name> wall=`: the Store's screens
///   at 402 × 874 pt. `icons <name> setup=`: each app icon of the setup, one file each. `home` and
///   `setupwidgets` also take `rows= [theme=] [accent=]`: other widgets on the setup (see `storeSetup`).
/// - `live <name> [state=rest|paused|ready] [rest=|from= to=] [paused=] [routine= exercise= set= sets= load=
///   done= total= restTotal=] [bg=real|night|clear] [scheme=] [w=] [radius=] [scale=]`: the workout's Live
///   Activity (`WorkoutActivityView`, the view of the widget extension), one picture per second of rest
///   from `from` to `to`.
/// - `study <name> [course= color= elapsed= week= goal=] [bg=real|night|clear] [scheme=] [w=] [radius=] [scale=]`:
///   the study timer's Live Activity (`StudyActivityView`), still, in the style stored on the device.
/// - `demo <name> exercise= [view=<index or name>] [fps=] [w= h=] [scale=] [bg=clear|card|fill] [scheme=] [accent=]`:
///   the exercise demonstration drawn by `DemoRenderer` at exact times (frame / fps), and `<name>.json`.
/// Any job also takes `courses=forest|forestSage|ink|mono|peach|rose|indigo|steel|ocean|sand`: the demo courses in the tones of a
/// Home Screen or of a widget style (StudentState.adCourseColors).
@MainActor
enum AdExport {
    static var documents: URL { FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0] }
    static var folder: URL { documents.appendingPathComponent("export", isDirectory: true) }

    /// Every job of Documents/ad_export.txt, one after the other: a job that fails is written down and skipped.
    static func run() async {
        let files = FileManager.default
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        try? files.removeItem(at: folder.appendingPathComponent("done.txt"))
        let text = (try? String(contentsOf: documents.appendingPathComponent("ad_export.txt"), encoding: .utf8)) ?? ""
        let rows = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("#") }
        // `only a b c`: this run renders these pieces alone, so that a request for three new widgets does not render
        // the two hundred others again (an hour of CI). The last such line wins; `only all` renders everything.
        let only = rows.last { $0.hasPrefix("only ") }
            .map { Set($0.dropFirst(5).split(separator: " ").map(String.init)) }
            .flatMap { $0.contains("all") ? nil : $0 }
        let jobs = rows.filter { !$0.hasPrefix("only ") }
            .map(AdJob.init)
            .filter { only?.contains($0.name) ?? true }
        // The demo data, the app style and the first layout settle before the first picture.
        try? await Task.sleep(for: .seconds(3))
        var lines: [String] = []
        if jobs.isEmpty {
            lines.append("none\t-\t0\terror: Documents/ad_export.txt is missing or empty")
        }
        for job in jobs {
            // The job about to start, so that a job that never ends (a layout that loops) is named in the CI report.
            try? (lines + ["\(job.type)\t\(job.name)\t0\tstarted, not finished"]).joined(separator: "\n")
                .write(to: folder.appendingPathComponent("progress.txt"), atomically: true, encoding: .utf8)
            let line: String
            do {
                let outcome = try await perform(job)
                line = "\(job.type)\t\(job.name)\t\(outcome.files)\t\(outcome.note.isEmpty ? "ok" : outcome.note)"
            } catch let failure as AdFailure {
                line = "\(job.type)\t\(job.name)\t0\terror: \(failure.reason)"
            } catch {
                line = "\(job.type)\t\(job.name)\t0\terror: \(error.localizedDescription)"
            }
            lines.append(line)
            // What is done so far, should the CI stop waiting before the end.
            try? lines.joined(separator: "\n").write(to: folder.appendingPathComponent("progress.txt"), atomically: true, encoding: .utf8)
            try? await Task.sleep(for: .milliseconds(20))
        }
        try? (lines.joined(separator: "\n") + "\n").write(to: folder.appendingPathComponent("done.txt"), atomically: true, encoding: .utf8)
    }

    private static func perform(_ job: AdJob) async throws -> AdOutcome {
        // `courses=forest`: the demo courses drawn in other colors for this job only (StudentState.adCourseColors).
        if let name = job.string("courses") {
            // `courses=HEX|HEX|HEX|HEX` (launch film, 2026-12-29): the color of each demo course, in the order of the sample, as picked
            // for it in the app.
            let picked = name.split(separator: "|").map { String($0).uppercased() }
            let demo = ["3366FF", "D6409F", "F2A33A", "1E9E75"]
            let custom: [String: String]? = picked.count == demo.count && picked.allSatisfy { isHex($0) }
                ? Dictionary(uniqueKeysWithValues: zip(demo, picked)) : nil
            guard let colors = custom ?? StudentState.adCourseColors(named: name) else { throw AdFailure("unknown course colors « \(name) »") }
            StudentState.adCourseColors = colors
        }
        defer { StudentState.adCourseColors = nil }
        switch job.type {
        case "widget": return try await widget(job)
        case "styles": return try await styles(job)
        case "setupwidgets": return try await setupWidgets(job)
        case "home": return try await screen(SetupHomeScreen(setup: storeSetup(job)), job)
        case "lock": return try await screen(SetupLockScreen(setup: storeSetup(job)), job)
        case "wall":
            guard let raw = job.string("wall"), let wallpaper = SetupWallpaper(rawValue: raw) else {
                throw AdFailure("unknown wallpaper « \(job.string("wall") ?? "") »")
            }
            return try await screen(SetupWallpaperView(wallpaper: wallpaper), job)
        case "icons": return try icons(job)
        case "live": return try await live(job)
        case "study": return try await study(job)
        case "demo": return try await demo(job)
        default: throw AdFailure("unknown type « \(job.type) »")
        }
    }

    // MARK: - Widgets

    private static func family(_ name: String) -> WidgetFamily? {
        switch name {
        case "small": .systemSmall
        case "medium": .systemMedium
        case "large": .systemLarge
        case "rect": .accessoryRectangular
        case "circular": .accessoryCircular
        case "inline": .accessoryInline
        default: nil
        }
    }

    private static func familyName(_ family: WidgetFamily) -> String {
        switch family {
        case .systemSmall: "small"
        case .systemMedium: "medium"
        case .systemLarge: "large"
        case .accessoryRectangular: "rect"
        case .accessoryCircular: "circular"
        case .accessoryInline: "inline"
        default: "other"
        }
    }

    /// When a job gives no scale: about 680 px for a small widget, 1 092 px for a medium one, 288 px for a round one.
    private static func defaultScale(_ family: WidgetFamily) -> CGFloat {
        switch family {
        case .systemMedium, .systemLarge, .systemExtraLarge: 3
        default: 4
        }
    }

    private static func isHex(_ value: String) -> Bool {
        value.count == 6 && UInt32(value, radix: 16) != nil
    }

    /// A dark ink (for a light wallpaper) or a light one.
    private static func isDarkInk(_ hex: String) -> Bool {
        let value = UInt32(hex, radix: 16) ?? 0xFFFFFF
        let red = Double((value >> 16) & 0xFF), green = Double((value >> 8) & 0xFF), blue = Double(value & 0xFF)
        return (0.299 * red + 0.587 * green + 0.114 * blue) / 255 < 0.5
    }

    /// The design of a `widget` job, built the way the app builds one: a style (ThemeID), then a complete
    /// theme (StylePreset), a palette, a main color, as in the Studio.
    private static func design(_ job: AdJob) throws -> WidgetDesign {
        guard let raw = job.string("kind"), let kind = WidgetKind(rawValue: raw) else {
            throw AdFailure("unknown kind « \(job.string("kind") ?? "") »")
        }
        var design: WidgetDesign
        if let id = job.string("template") {
            guard let template = TemplateCatalog.template(id), template.kind == kind else {
                throw AdFailure("no template « \(id) » for \(kind.rawValue)")
            }
            design = template.makeDesign(now: MK.now)
        } else {
            design = WidgetDesign(kind: kind)
        }
        // A combined widget: `parts=nextSet+trainingStreak` (the kinds side by side, `kind` = the first one).
        if let spec = job.string("parts") {
            guard let parts = ComboPart.adParts(spec), parts[0].kind == kind else {
                throw AdFailure("parts « \(spec) » make no combined widget starting with \(kind.rawValue)")
            }
            design.options.parts = parts
        }
        if let raw = job.string("theme") {
            guard let theme = ThemeID(rawValue: raw) else { throw AdFailure("unknown theme « \(raw) »") }
            design.themeID = theme
        }
        if let hex = job.string("accent") {
            guard isHex(hex) else { throw AdFailure("accent « \(hex) » is not a 6-digit hex color") }
            design.accentHex = hex.uppercased()
        }
        if let id = job.string("preset") {
            guard let preset = StylePreset.preset(id) else { throw AdFailure("unknown preset « \(id) »") }
            design = preset.applied(to: design)
        }
        if let id = job.string("palette") {
            guard let palette = ColorPalette.palette(id) else { throw AdFailure("unknown palette « \(id) »") }
            design = palette.applied(to: design)
        }
        // `look=<id>`: one of the styles of the Style tab (StyleCatalog), applied as the Studio applies it.
        if let id = job.string("look") {
            guard let look = StyleCatalog.look(id) else { throw AdFailure("unknown look « \(id) »") }
            design = look.applied(to: design)
        }
        // `layout=<LayoutKind>`: the Studio's « Layout » option, after the style (a style with its layout changed).
        if let raw = job.string("layout") {
            guard let layout = LayoutKind(rawValue: raw) else { throw AdFailure("unknown layout « \(raw) »") }
            design.style.layout = layout
        }
        // density=dense|balanced|compact (2026-12-27): the Studio's space around the content, after the style (a title cut on a
        // small widget, a text too close to its border).
        if let raw = job.string("density") {
            guard let density = Density(rawValue: raw) else { throw AdFailure("unknown density « \(raw) »") }
            design.style.density = density
        }
        // chart=HEX (2026-12-25): the Studio's color of the charts and bars, after the style (a bar too pale to read).
        if let hex = job.string("chart") {
            guard isHex(hex) else { throw AdFailure("chart « \(hex) » is not a 6-digit hex color") }
            design.style.chartHex = hex.uppercased()
        }
        // border=<BorderKind>[:HEX[:width[:opacity]]] (2026-12-17): the Studio's « Bordure » option (kind, color, thickness,
        // opacity), after the style, e.g. border=glow:FF2D2D:1.5:0.9 for a thin red edge.
        if let spec = job.string("border") {
            let parts = spec.split(separator: ":").map(String.init)
            guard let kind = BorderKind(rawValue: parts[0]) else { throw AdFailure("unknown border « \(parts[0]) »") }
            design.style.border = kind
            if parts.count > 1 {
                guard isHex(parts[1]) else { throw AdFailure("border color « \(parts[1]) » is not a 6-digit hex color") }
                design.style.borderHex = parts[1].uppercased()
            }
            if parts.count > 2 {
                guard let width = Double(parts[2]), (0.5...8).contains(width) else { throw AdFailure("border width « \(parts[2]) »: 0.5 to 8") }
                design.style.borderWidth = width
            }
            if parts.count > 3 {
                guard let opacity = Double(parts[3]), (0...1).contains(opacity) else { throw AdFailure("border opacity « \(parts[3]) »: 0 to 1") }
                design.style.borderOpacity = opacity
            }
        }
        // hide=footnote|caption… (2026-12-07): the Studio's hidden parts (« footnote » takes away the note naming the price provider).
        if let parts = job.string("hide") {
            design.style.hidden.formUnion(parts.split(separator: "|").map(String.init))
        }
        // quote=N [notes=<palette>] (ads, 2026-12-04): a quote widget with note N of AdNotes.
        if kind == .quote, let number = job.args["quote"].flatMap(Int.init) {
            design.options.quote = AdNotes.quote(number, palette: job.string("notes"))
        }
        if let hex = job.string("recolor") {
            guard isHex(hex) else { throw AdFailure("recolor « \(hex) » is not a 6-digit hex color") }
            design = design.recolored(to: hex.uppercased())
        }
        return design
    }

    private static func widget(_ job: AdJob) async throws -> AdOutcome {
        try applyDate(job)
        defer { MK.nowOverride = nil }
        return try await widgetPicture(job)
    }

    /// date=YYYY-MM-DD [time=HH:MM]: the demo clock of a `widget` or `styles` job (MK.nowOverride; the caller clears it).
    private static func applyDate(_ job: AdJob) throws {
        // date=YYYY-MM-DD (ads, 2026-11-29): the widget as it is on that day at 9:41 (a schedule shows that week's dates).
        if let raw = job.string("date") {
            let parser = DateFormatter()
            parser.calendar = Calendar.current
            parser.locale = Locale(identifier: "en_US_POSIX")
            parser.dateFormat = "yyyy-MM-dd"
            guard let day = parser.date(from: raw) else { throw AdFailure("date « \(raw) » is not YYYY-MM-DD") }
            // time=HH:MM (2026-12-07): that hour instead of 9:41 (an ad posted at 13:00).
            var hour = 9, minute = 41
            if let time = job.string("time") {
                let parts = time.split(separator: ":").compactMap { Int($0) }
                guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else { throw AdFailure("time « \(time) » is not HH:MM") }
                hour = parts[0]
                minute = parts[1]
            }
            MK.nowOverride = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: day) ?? day
        }
        if job.string("time") != nil, job.string("date") == nil { throw AdFailure("time= needs date=") }
    }

    private static func widgetPicture(_ job: AdJob) async throws -> AdOutcome {
        let familyText = job.string("family") ?? "small"
        guard let widgetFamily = family(familyText) else { throw AdFailure("unknown family « \(familyText) »") }
        let widgetDesign = try design(job)
        guard widgetDesign.families.contains(widgetFamily) else {
            throw AdFailure("\(widgetDesign.kind.rawValue) has no \(familyText) size")
        }
        let size = WidgetMetrics.size(widgetFamily)
        let ink = job.string("ink").flatMap { isHex($0) ? $0 : nil }
        var payload = MK.payload(widgetDesign)
        // clock=12 (ads, 2026-12-08): the 12-hour clock of the app's settings (« at 2:00 » instead of « at 14:00 », the default),
        // for an ad in English (« Your day in two sentences. »); clock=24 the default.
        if let clock = job.string("clock") {
            guard clock == "12" || clock == "24" else { throw AdFailure("clock « \(clock) »: 12 or 24") }
            payload.settings.uses24HourClock = clock == "24"
        }
        // bedtime=N (ads, 2026-12-04): the evening list, the deadline and the project of « Empty your head before bed. ».
        if let step = job.args["bedtime"].flatMap(Int.init) {
            AdBedtime.apply(step, tasks: &payload.content.tasks, productivity: &payload.domains.productivity, now: MK.now)
        }
        // tasks=A|B|C (ads, 2026-12-04): these open tasks instead of the sample ones (tasks=none: an empty list).
        // A name starting with « * » (2026-12-25) is a task checked today, wherever it stands in the list.
        if let names = job.string("tasks") {
            payload.content.tasks = names == "none" ? [] : names.split(separator: "|").map { name in
                let isDone = name.hasPrefix("*")
                return TaskItem(title: String(isDone ? name.dropFirst() : name), isDone: isDone, completedAt: isDone ? MK.now : nil)
            }
        }
        // done=N (ads, 2026-11-20): the first N open tasks of the sample checked, the widget as it is just after a tap.
        if let done = job.args["done"].flatMap(Int.init), done > 0 {
            for index in payload.content.tasks.indices.filter({ !payload.content.tasks[$0].isDone }).prefix(done) {
                payload.content.tasks[index].isDone = true
                payload.content.tasks[index].completedAt = MK.now
            }
            // done=N also hands in the first N open assignments (Assignments widget): the widget just after a tap.
            for id in StudentMath.openAssignments(payload.domains.student).prefix(done).map(\.id) {
                payload.domains.student.toggleAssignment(id)
            }
        }
        // lights=full|empty (ads, 2026-12-04): the three habits of « One light for every day you tried. », half a year of days, or none yet.
        if let lights = job.string("lights") { payload.content.habits = AdLights.habits(now: MK.now, isEmpty: lights == "empty") }
        // habitcolors=HEX|HEX|… (ads, 2026-12-27): the color of each habit of the sample, as picked for it in the app (one palette per ad).
        if let list = job.string("habitcolors") {
            for (index, hex) in list.split(separator: "|").map(String.init).enumerated() where payload.content.habits.indices.contains(index) {
                guard isHex(hex) else { throw AdFailure("habitcolors « \(hex) » is not a 6-digit hex color") }
                payload.content.habits[index].colorHex = hex.uppercased()
            }
        }
        // habitnames=A|B|C (launch film, 2026-12-29): the name of each habit of the sample, as typed for it in the app.
        if let names = job.string("habitnames") {
            for (index, name) in names.split(separator: "|").map(String.init).enumerated() where payload.content.habits.indices.contains(index) {
                payload.content.habits[index].name = name
            }
        }
        // streak=NAME:K (ads, 2026-12-31): one habit alone, done on each of the last K days (« Gym », 1 day), for a streak widget.
        if let spec = job.string("streak") {
            let parts = spec.split(separator: ":").map(String.init)
            guard parts.count == 2, let count = Int(parts[1]), (0...60).contains(count) else { throw AdFailure("streak « \(spec) »: NAME:days") }
            let days = (0..<count).map { DateMath.dayKey(DateMath.calendar.date(byAdding: .day, value: -$0, to: MK.now) ?? MK.now) }
            payload.content.habits = [Habit(name: parts[0], symbol: "dumbbell.fill", colorHex: "A7ADC4", completedDays: days)]
        }
        // todo=N (ads, 2026-11-20): the last N habits done today unchecked, the Habits widget as it is just before a tap.
        if let todo = job.args["todo"].flatMap(Int.init), todo > 0 {
            for index in payload.content.habits.indices.filter({ payload.content.habits[$0].isDone(on: MK.now) }).suffix(todo) {
                payload.content.habits[index].toggle(on: MK.now)
            }
        }
        // spent=N (ads, 2026-11-20): the quick expense N of the sample (1 = the first) noted now, as QuickExpenseIntent does:
        // the Finances widgets just after a tap.
        if let spent = job.args["spent"].flatMap(Int.init), spent > 0, payload.domains.budget.quickExpenses.indices.contains(spent - 1) {
            let quick = payload.domains.budget.quickExpenses[spent - 1]
            payload.domains.budget.add(Expense(amount: quick.amount, categoryID: quick.categoryID, note: quick.name, date: MK.now))
        }
        // buy=A|B@N|… (ads, 2026-12-06): demo purchases noted now, amount A in the category N of the sample (6 « Other » by default),
        // so that « Remaining this month » goes down purchase after purchase (« Know your number before Saturday. »).
        if let list = job.string("buy") {
            for item in list.split(separator: "|") {
                let parts = item.split(separator: "@", omittingEmptySubsequences: false)
                guard parts.count <= 2, let amount = Double(parts[0]), amount > 0 else { throw AdFailure("buy « \(item) » is not an amount") }
                guard let category = parts.count > 1 ? Int(parts[1]) : 6, (1...6).contains(category) else { throw AdFailure("buy « \(item) »: category 1 to 6") }
                payload.domains.budget.add(Expense(amount: amount, categoryID: BudgetState.fixedID(category), note: "", date: MK.now))
            }
        }
        // sale=A|B|… (ads, 2026-12-07): demo sales noted now, amount A, one order each, as « Vente » of the Business mini-app
        // saves a sale typed by hand, so that Sales today, the month's goal and the indicators move after it (« Run a small shop? »).
        if let list = job.string("sale") {
            for item in list.split(separator: "|") {
                guard let amount = Double(item), amount > 0 else { throw AdFailure("sale « \(item) » is not an amount") }
                payload.domains.business.save(SalesEntry(date: MK.now, amount: amount))
            }
        }
        // invest=1|2 (ads, 2026-12-07): the made-up portfolio, watchlist and fixed prices of AdInvest (no network, no third-party
        // brand); 2: a minute later, the coins having moved a little (« live »).
        if let raw = job.string("invest") {
            guard let step = Int(raw), (1...2).contains(step) else { throw AdFailure("invest « \(raw) »: 1 or 2") }
            AdInvest.apply(step, to: &payload.domains, now: MK.now)
            payload.crypto = .ready(AdInvest.bitcoin(step, now: MK.now, currency: payload.settings.currencyCode))
            // The coins in the currency of the portfolio: one « $ » everywhere, never « $ » beside « US$ ».
            payload.settings.cryptoCurrency = payload.settings.currencyCode.lowercased()
        }
        // goals=app (2026-12-07): the nutrition goals the app holds (in the captures, those calculated for the sample person) instead
        // of the sample's defaults, so that the widgets leave the same « Calories left » as the Nutrition screen captured beside them.
        if let goals = job.string("goals") {
            guard goals == "app" else { throw AdFailure("unknown goals « \(goals) » (app)") }
            payload.domains.nutrition.goals = SharedStore.shared.state(NutritionState.self).goals
        }
        // favorites=banana|latte|almonds (launch film, 2026-12-29): the favorite foods of the person, first on the buttons of « Quick add ».
        if let list = job.string("favorites") {
            let ids = list.split(separator: "|").map(String.init)
            let foods = ids.compactMap { FoodDatabase.item($0) ?? FoodDatabase.item("builtin.\($0)") }
            guard !foods.isEmpty, foods.count == ids.count else { throw AdFailure("favorites « \(list) »: ids of FoodDatabase, separated by |") }
            payload.domains.nutrition.favorites = foods
        }
        // meals=none (ads, 2026-12-07): the day without any meal; food=id:g|id:g: then this lunch of the food table noted now
        // (AdMeals), so that two meals of the same calories leave the same « Calories left » (« Same calories. Not the same protein. »).
        if let meals = job.string("meals") {
            guard meals == "none" else { throw AdFailure("unknown meals « \(meals) » (none)") }
            AdMeals.clearDay(&payload.domains.nutrition, now: MK.now)
        }
        if let list = job.string("food") {
            guard let items = AdMeals.items(list) else { throw AdFailure("food « \(list) »: id:grams of FoodDatabase, separated by |") }
            // foodmeal=breakfast (launch film, 2026-12-29): in this meal of the day instead of the lunch; one meal for every food, or one
            // per food (foodmeal=breakfast|lunch|dinner), for a whole day of meals.
            let names = (job.string("foodmeal") ?? "lunch").split(separator: "|")
            let slots = names.compactMap { MealType(rawValue: String($0)) }
            guard slots.count == names.count, slots.count == 1 || slots.count == items.count else {
                throw AdFailure("foodmeal: breakfast, lunch, dinner or snack, one for all or one per food")
            }
            for (index, item) in items.enumerated() {
                AdMeals.log([item], into: &payload.domains.nutrition, now: MK.now, meal: slots.count == 1 ? slots[0] : slots[index])
            }
        }
        // units=imperial (ads, 2026-12-26): the loads in pounds, as the app shows them once set so (metric, the sample's default).
        if let raw = job.string("units") {
            guard let system = UnitSystem(rawValue: raw) else { throw AdFailure("units « \(raw) »: metric or imperial") }
            payload.settings.unitSystem = system
        }
        // workout=Squat:4:8:185|Lunges:3:12:0 (ads, 2026-12-26): the exercises (name:sets:reps:pounds) of the routine of `fitness=`
        // (upper by default) instead of the sample's, for an ad that names its own workout.
        if let list = job.string("workout") {
            let exercises = try list.split(separator: "|").map { item -> ExerciseTemplate in
                let parts = item.split(separator: ":").map(String.init)
                guard parts.count == 4, let sets = Int(parts[1]), let reps = Int(parts[2]), let load = Double(parts[3]) else {
                    throw AdFailure("workout « \(item) »: name:sets:reps:pounds")
                }
                return ExerciseTemplate(name: parts[0], sets: sets, reps: reps, weight: Units.kilograms(fromPounds: load), restSeconds: 120)
            }
            guard AdFitness.setExercises(exercises, of: job.string("fitness") ?? "upper", in: &payload.domains.fitness) else {
                throw AdFailure("workout: fitness=upper, lower or full")
            }
        }
        // fitness=full (or upper, lower; ads, 2026-12-08): the demo workout under way on that routine of the sample, whatever the
        // day (AdFitness), so that « Séance du jour » shows « Full body · In progress » like the Fitness screen captured beside it.
        if let id = job.string("fitness") {
            guard AdFitness.startDemoSession(id, in: &payload.domains.fitness, now: MK.now) else { throw AdFailure("fitness « \(id) »: upper, lower or full") }
        }
        // saved=N (ads, 2026-12-03): the first savings goal of the sample with N set aside, the ring at that level.
        if let saved = job.args["saved"].flatMap(Double.init), !payload.domains.budget.goals.isEmpty {
            payload.domains.budget.goals[0].saved = saved
        }
        // events=A|B|C (ads, 2026-11-29): the calendar events of the sample renamed (same hours and colours), so that a
        // widget of a themed ad shows events of its theme (« Buy gifts|Decorate the house »). Extra names are ignored.
        if let names = job.string("events")?.split(separator: "|").map(String.init), !names.isEmpty, case .ready(var events) = payload.events {
            for (index, name) in names.enumerated() where events.indices.contains(index) { events[index].title = name }
            payload.events = .ready(events)
        }
        // meal=photo (ads, 2026-11-22): the dish of the photo scan demo (`NutritionScreenshotStage.demoRecap`) logged now,
        // as « Add to log » of the recap does: the Nutrition widgets just after the scan.
        // meal=barcode (2026-12-03): the breakfast read from barcodes instead.
        if let meal = job.string("meal"), meal == "photo" || meal == "barcode" {
            _ = NutritionScreenshotStage.demoRecap(photo: meal == "photo").commit(into: &payload.domains.nutrition, meal: MealType.current(at: MK.now), at: MK.now)
        }
        // service=done (ads, 2026-11-22): the most advanced car service marked done now, as « Fait aujourd'hui » does in the Car mini-app.
        if job.string("service") == "done", let first = CarMath.serviceStatus(payload.domains.car, at: MK.now).first,
           let km = CarMath.odometer(payload.domains.car) {
            payload.domains.car.markServiceDone(first.item.id, km: km, at: MK.now)
        }
        // trip=ahead|ongoing (ads, 2026-11-20): the Travel sample before the departure or under way, whatever the kind.
        if let phase = job.string("trip") {
            payload.domains.travel = SampleData.travel(now: MK.now, ongoing: phase == "ongoing")
        }
        // focus=ready|done|running (ads, 2026-12-04): the Focus widget before a tap, at the end of a session, or the real countdown of a 25 min session
        // with left=N seconds to go (1500: just started), one picture a second (frames=N) : `<name>-000.png`, `<name>-001.png`…
        if let state = job.string("focus") {
            guard ["ready", "done", "running"].contains(state) else { throw AdFailure("unknown focus « \(state) » (ready, done, running)") }
            payload.content.focus = state == "done" ? FocusSession(startDate: MK.now.addingTimeInterval(-1505), endDate: MK.now.addingTimeInterval(-5)) : FocusSession()
            if state == "running" {
                return try await focusCountdown(job, design: widgetDesign, family: widgetFamily, payload: payload)
            }
        }
        // mode=clear|tinted [tint=HEX] [glass=HEX] (2026-12-17): the widget as iOS draws it on a Home Screen set to « Clair » or
        // « Teinté » (Customize › Clear / Tinted): content in one tint keeping its opacity, the widget's background replaced by
        // the system's glass (a translucent plate with a fine light edge; the wallpaper behind it is blurred at compositing).
        if let mode = job.string("mode") {
            guard mode == "clear" || mode == "tinted", !widgetFamily.isAccessory else { throw AdFailure("mode « \(mode) »: clear or tinted, Home Screen sizes only") }
            let tintHex = job.string("tint") ?? (mode == "tinted" ? "FF3B30" : "FFFFFF")
            let glassHex = job.string("glass") ?? (mode == "tinted" ? tintHex : "FFFFFF")
            guard isHex(tintHex), isHex(glassHex) else { throw AdFailure("tint / glass: 6-digit hex colors") }
            let view = MonochromeWidget(design: widgetDesign, family: widgetFamily, payload: payload, date: MK.now,
                                        tint: Color(hex: tintHex), glass: Color(hex: glassHex), isTinted: mode == "tinted")
                .environment(\.colorScheme, .dark)
            let (drawn, renderer) = await picture(view, width: size.width, height: size.height, scale: job.scale(defaultScale(widgetFamily)), snapshot: false)
            try save(drawn, "\(job.name).png")
            return AdOutcome(files: 1, note: renderer + " (\(mode))")
        }
        if job.string("setsdone") != nil {
            return try await restCountdown(job, design: widgetDesign, family: widgetFamily, payload: payload)
        }
        let view = WidgetPreview(
            design: widgetDesign, family: widgetFamily, payload: payload, width: size.width, date: MK.now,
            lockInk: ink.map { Color(hex: $0) } ?? .white, lockInkIsDark: ink.map { isDarkInk($0) } ?? false
        )
        .environment(\.colorScheme, widgetFamily.isAccessory ? .dark : job.scheme)
        // Lock Screen widgets have gauges and bars UIKit may draw: a real snapshot unless the job says otherwise.
        let usesSnapshot = job.string("render").map { $0 == "snapshot" } ?? widgetFamily.isAccessory
        let (drawn, renderer) = await picture(view, width: size.width, height: size.height, scale: job.scale(defaultScale(widgetFamily)), snapshot: usesSnapshot)
        try save(drawn, "\(job.name).png")
        return AdOutcome(files: 1, note: renderer)
    }

    /// `setsdone=N rest=SECONDS frames=F` with `fitness=` (ads, 2026-12-19, « Your gym phone vs mine »): the workout with N sets
    /// done, then one picture per second of rest (2:00, 1:59…), as after a tap on « Set done »; `rest=0`: before the tap, one picture.
    /// Drawn from the real clock like `focusCountdown`, early in a minute so that « Rest until » stays the same.
    private static func restCountdown(_ job: AdJob, design: WidgetDesign, family: WidgetFamily, payload: WidgetPayload) async throws -> AdOutcome {
        let size = WidgetMetrics.size(family)
        let rest = max(job.int("rest", 0), 0), done = min(max(job.int("setsdone", 2), 0), 20)
        let frames = rest == 0 ? 1 : min(max(job.int("frames", 8), 1), 30)
        let second = Calendar.current.component(.second, from: Date())
        if rest > 0, second > 25 { try await Task.sleep(nanoseconds: UInt64(62 - second) * 1_000_000_000) }
        var renderers: Set<String> = []
        for index in 0..<frames {
            let now = Date()
            var shown = payload
            guard AdFitness.startDemoSession(job.string("fitness") ?? "upper", in: &shown.domains.fitness, now: now, setsDone: done) else {
                throw AdFailure("fitness: upper, lower or full")
            }
            let end = now.addingTimeInterval(Double(max(rest - index, 0)) + 0.4)
            shown.domains.fitness.active?.restEndsAt = rest == 0 ? nil : end
            // The rest began with the last set: the bar starts full.
            if rest > 0, let last = shown.domains.fitness.active?.sets.indices.last {
                shown.domains.fitness.active?.sets[last].date = end.addingTimeInterval(-Double(rest))
            }
            let view = WidgetPreview(design: design, family: family, payload: shown, width: size.width, date: now)
                .environment(\.colorScheme, job.scheme)
            let (drawn, renderer) = await picture(view, width: size.width, height: size.height, scale: job.scale(defaultScale(family)), snapshot: true)
            try save(drawn, frames == 1 ? "\(job.name).png" : "\(job.name)-" + String(format: "%03d", index) + ".png")
            renderers.insert(renderer)
        }
        return AdOutcome(files: frames, note: renderers.sorted().joined(separator: "+"))
    }

    /// The system draws the countdown from the real clock, so each picture is built with the end it needs to show
    /// 25:00, 24:59, 24:58… The run starts early in a minute, so that « Ends at » stays the same on every picture.
    private static func focusCountdown(_ job: AdJob, design: WidgetDesign, family: WidgetFamily, payload: WidgetPayload) async throws -> AdOutcome {
        let size = WidgetMetrics.size(family)
        let second = Calendar.current.component(.second, from: Date())
        if second > 15 { try await Task.sleep(nanoseconds: UInt64(62 - second) * 1_000_000_000) }
        let frames = min(max(job.int("frames", 12), 1), 30)
        var renderers: Set<String> = []
        for index in 0..<frames {
            let now = Date()
            let end = now.addingTimeInterval(Double(max(job.int("left", 25 * 60) - index, 0)) + 0.4)
            var shown = payload
            shown.content.focus = FocusSession(startDate: end.addingTimeInterval(-25 * 60), endDate: end, lastDurationMinutes: 25)
            let view = WidgetPreview(design: design, family: family, payload: shown, width: size.width, date: now)
                .environment(\.colorScheme, job.scheme)
            let (drawn, renderer) = await picture(view, width: size.width, height: size.height, scale: job.scale(defaultScale(family)), snapshot: true)
            try save(drawn, "\(job.name)-" + String(format: "%03d", index) + ".png")
            renderers.insert(renderer)
        }
        return AdOutcome(files: frames, note: renderers.sorted().joined(separator: "+"))
    }

    // MARK: - Style board

    /// `styles <name> page=N per=20 kind= family=small|medium|large scale=`: page N of `StyleCatalog.all` as one picture,
    /// like the Studio's Style tab (2 columns, preview, name, summary, lock). A page past the end writes no file.
    private static func styles(_ job: AdJob) async throws -> AdOutcome {
        guard let raw = job.string("kind"), let kind = WidgetKind(rawValue: raw) else {
            throw AdFailure("unknown kind « \(job.string("kind") ?? "") »")
        }
        let familyText = job.string("family") ?? "small"
        guard let widgetFamily = family(familyText),
              let format = WidgetFormat.allCases.first(where: { $0.family == widgetFamily }) else {
            throw AdFailure("unknown family « \(familyText) »")
        }
        // A check board of every widget: a kind without this size, or no longer offered, is skipped quickly.
        guard kind.families.contains(widgetFamily), !kind.isRetired else {
            return AdOutcome(files: 0, note: "skipped: \(raw) has no \(familyText) size or is retired")
        }
        // `ids=a,b,c`: only these styles (a check board), in that order; else every style, by pages.
        let chosen = (job.string("ids") ?? "").split(separator: ",").compactMap { StyleCatalog.look(String($0)) }
        let source = chosen.isEmpty ? StyleCatalog.all : chosen
        let per = max(1, job.int("per", 20)), page = max(1, job.int("page", 1))
        let pages = (source.count + per - 1) / per
        guard page <= pages else { return AdOutcome(files: 0, note: "no page \(page): \(pages) pages of \(per) styles") }
        let looks = Array(source.dropFirst((page - 1) * per).prefix(per))
        // nolock=1 (ads, 2026-12-13): the board as a subscriber sees it, no lock, no technical title, each style's summary;
        // with date= time= meal=photo, the same demo data as the `widget` pieces of the same ad.
        let forAd = job.string("nolock") == "1"
        try applyDate(job)
        defer { MK.nowOverride = nil }
        func payload(_ design: WidgetDesign) -> WidgetPayload {
            var payload = MK.payload(design)
            if let meal = job.string("meal"), meal == "photo" || meal == "barcode" {
                _ = NutritionScreenshotStage.demoRecap(photo: meal == "photo").commit(into: &payload.domains.nutrition, meal: MealType.current(at: MK.now), at: MK.now)
            }
            return payload
        }
        // `cols=1` for medium widgets at their real width.
        let cols = max(1, job.int("cols", 2))
        let boardWidth: CGFloat = cols == 1 ? 370 : 402, margin: CGFloat = 16, gap: CGFloat = 10
        let columnWidth = (boardWidth - 2 * margin - gap * CGFloat(cols - 1)) / CGFloat(cols)
        let rows = stride(from: 0, to: looks.count, by: cols).map { Array(looks[$0..<min($0 + cols, looks.count)]) }
        let board = VStack(alignment: .leading, spacing: 14) {
            if !forAd {
                Text("\(raw) · \(familyText) · page \(page)/\(pages)")
                    .font(.headline)
            }
            ForEach(rows.indices, id: \.self) { row in
                HStack(alignment: .top, spacing: gap) {
                    ForEach(rows[row]) { look in
                        let design = look.applied(to: WidgetDesign(kind: kind, format: format))
                        StudioPreviewTile(
                            design: design, family: widgetFamily, payload: payload(design),
                            title: look.name, subtitle: chosen.isEmpty || forAd ? look.summary : look.id, isSelected: false,
                            showsLock: look.isPremium && !forAd, width: columnWidth - 6
                        )
                        .frame(width: columnWidth)
                    }
                    if rows[row].count < cols { Color.clear.frame(width: columnWidth, height: 1) }
                }
            }
        }
        .padding(margin)
        .frame(width: boardWidth, alignment: .topLeading)
        .background(Color(uiColor: .systemGroupedBackground))
        .environment(\.colorScheme, .light)
        let (drawn, renderer) = await picture(board, width: boardWidth, height: nil, scale: job.scale(2), snapshot: true)
        try save(drawn, "\(job.name).png")
        return AdOutcome(files: 1, note: renderer)
    }

    // MARK: - Store setups

    /// A Store setup, on another wallpaper when `wall=` says so, with other widget rows when `rows=` says so:
    /// `rows=macros.medium|nextSet.medium|budgetLeft.small+priorities.small` (rows split by `|`, widgets of a
    /// row by `+`, each `kind.family`), in `theme=` and `accent=`, else the style of the setup's first widget.
    /// The film's hero Home Screen: real widgets on a real setup, drawn by the Store's own Home Screen.
    private static func storeSetup(_ job: AdJob) throws -> HomeSetup {
        guard let id = job.string("setup"), let base = HomeSetupCatalog.classics.first(where: { $0.id == id })
            ?? HomeSetupCatalog.adOnly.first(where: { $0.id == id }) ?? HomeSetupCatalog.setup(id) else {
            throw AdFailure("unknown setup « \(job.string("setup") ?? "") »")
        }
        var wallpaper = base.wallpaper
        if let raw = job.string("wall") {
            guard let chosen = SetupWallpaper(rawValue: raw) else { throw AdFailure("unknown wallpaper « \(raw) »") }
            wallpaper = chosen
        }
        var rows = base.rows
        if let spec = job.string("rows") {
            let first = base.rows.flatMap(\.widgets).first
            var theme = first?.theme ?? .minimal
            if let raw = job.string("theme") {
                guard let chosen = ThemeID(rawValue: raw) else { throw AdFailure("unknown theme « \(raw) »") }
                theme = chosen
            }
            let accent = job.string("accent").flatMap { isHex($0) ? $0.uppercased() : nil } ?? first?.accent ?? "FF7A59"
            rows = try spec.split(separator: "|").map { row -> SetupRow in
                let widgets = try row.split(separator: "+").map { item -> SetupWidget in
                    let parts = item.split(separator: ".").map(String.init)
                    guard parts.count == 2, let kind = WidgetKind(rawValue: parts[0]), let size = family(parts[1]),
                          kind.families.contains(size) else {
                        throw AdFailure("bad widget « \(item) » in rows (kind.small|medium|large)")
                    }
                    return SetupWidget(kind: kind, family: size, theme: theme, accent: accent)
                }
                return .widgets(widgets)
            }
        }
        if job.string("wall") == nil && job.string("rows") == nil { return base }
        return HomeSetup(
            id: base.id, name: base.name, tagline: base.tagline, tags: base.tags, wallpaper: wallpaper,
            icons: base.icons, rows: rows, dock: base.dock, lock: base.lock,
            photo: job.string("wall") == nil ? base.photo : nil, photoInk: base.photoInk, pack: base.pack
        )
    }

    /// A whole screen of the Store (402 × 874 pt, 1 206 × 2 622 px at scale 3).
    /// With `render=snapshot`, a real snapshot first: the rest bar of « Prochaine série » is a ProgressView,
    /// which ImageRenderer leaves as a yellow box.
    private static func screen<V: View>(_ view: V, _ job: AdJob) async throws -> AdOutcome {
        if job.string("render") == "snapshot" {
            let (drawn, renderer) = await picture(view, width: SetupScreen.size.width, height: SetupScreen.size.height, scale: job.scale(3), snapshot: true)
            try save(drawn, "\(job.name).png")
            return AdOutcome(files: 1, note: renderer)
        }
        try autoreleasepool {
            let rendered = image(view, width: SetupScreen.size.width, height: SetupScreen.size.height, scale: job.scale(3), opaque: true)
            try save(rendered, "\(job.name).png")
        }
        return AdOutcome(files: 1)
    }

    /// Each widget of a setup, drawn as `SetupHomeScreen` and `SetupLockScreen` draw it (without the
    /// shadow the Home Screen adds under it: black 8 % on a light wallpaper, 20 % otherwise, radius 8, y 3).
    private static func setupWidgets(_ job: AdJob) async throws -> AdOutcome {
        let setup = try storeSetup(job)
        var placed: [(widget: SetupWidget, place: String)] = setup.rows.flatMap(\.widgets).map { (widget: $0, place: "home") }
        placed += setup.lock.widgets.map { (widget: $0, place: "lock") }
        if let inline = setup.lock.inline { placed.append((widget: inline, place: "lock-inline")) }
        let scheme: ColorScheme = setup.isLight ? .light : .dark
        var entries: [[String: Any]] = []
        var failures: [String] = []
        for (index, item) in placed.enumerated() {
            let widget = item.widget
            let widgetDesign = widget.makeDesign()
            let size = WidgetMetrics.size(widget.family)
            let isLock = item.place != "home"
            let scale = job.args["scale"] == nil ? defaultScale(widget.family) : job.scale(3)
            let view = WidgetPreview(
                design: widgetDesign, family: widget.family,
                payload: SamplePayload.make(for: widgetDesign, now: SetupScreen.now),
                width: size.width, date: SetupScreen.now,
                lockInk: isLock ? setup.ink : .white, lockInkIsDark: isLock && setup.isLight
            )
            .environment(\.colorScheme, scheme)
            let file = "\(job.name)-\(index).png"
            let usesSnapshot = widget.family.isAccessory || job.string("render") == "snapshot"
            let (drawn, renderer) = await picture(view, width: size.width, height: size.height, scale: scale, snapshot: usesSnapshot)
            do {
                try save(drawn, file)
            } catch {
                failures.append(file)
                continue
            }
            entries.append([
                "index": index, "file": file, "kind": widget.kind.rawValue, "family": familyName(widget.family),
                "place": item.place, "theme": widget.theme.rawValue, "accent": widget.accent,
                "template": widget.template ?? "", "scale": Double(scale), "renderer": renderer,
                "width": Double(size.width * scale), "height": Double(size.height * scale),
            ])
        }
        try writeJSON([
            "setup": setup.id, "wallpaper": setup.wallpaper.rawValue, "widgets": entries,
            "shadow": "Home Screen widgets: black \(setup.isLight ? 8 : 20) %, radius 8 pt, y 3 pt (not in the PNG)",
        ], "\(job.name).json")
        return AdOutcome(files: entries.count + 1, note: failures.isEmpty ? "ok" : "not drawn: \(failures.joined(separator: ", "))")
    }

    /// The app icons of a setup (rows and dock), one file each, drawn by `SetupAppIcon`: the Home Screen
    /// view itself can't leave its widgets out, so the icons come alone, with their places in the JSON.
    private static func icons(_ job: AdJob) throws -> AdOutcome {
        let setup = try storeSetup(job)
        var apps: [(app: SetupApp, place: String)] = []
        for (index, row) in setup.rows.enumerated() {
            switch row {
            case let .widgetAndApps(_, rowApps, _): apps += rowApps.map { (app: $0, place: "row-\(index)") }
            case let .apps(rowApps): apps += rowApps.map { (app: $0, place: "row-\(index)") }
            case .widgets: break
            }
        }
        apps += setup.dock.map { (app: $0, place: "dock") }
        let side: CGFloat = 62
        // Room around the icon for its own shadow.
        let margin: CGFloat = 6
        let scale = job.scale(4)
        var entries: [[String: Any]] = []
        for (index, item) in apps.enumerated() {
            let file = "\(job.name)-\(index).png"
            try autoreleasepool {
                let view = SetupAppIcon(app: item.app, style: setup.icons, size: side)
                    .padding(margin)
                    .environment(\.colorScheme, setup.isLight ? .light : .dark)
                try save(image(view, width: side + margin * 2, height: side + margin * 2, scale: scale), file)
            }
            entries.append(["index": index, "file": file, "name": item.app.name, "symbol": item.app.symbol, "place": item.place])
        }
        try writeJSON(["setup": setup.id, "iconSize": Double(side), "margin": Double(margin), "scale": Double(scale), "icons": entries], "\(job.name).json")
        return AdOutcome(files: apps.count + 1, note: "icons one by one (SetupHomeScreen can't hide its widgets)")
    }

    // MARK: - Live Activity

    private static func liveBackground(_ name: String) throws -> AnyShapeStyle {
        switch name {
        // The tint the Lock Screen gives the activity (WorkoutLiveActivityWidget: activityBackgroundTint).
        case "real":
            return AnyShapeStyle(WorkoutActivityView.background)
        // The night gradient of the preview in the app (LockScreenCreator, MarketingLiveActivity).
        case "night":
            return AnyShapeStyle(LinearGradient(colors: [Color(hex: "1C2566"), Color(hex: "4A1628")], startPoint: .topLeading, endPoint: .bottomTrailing))
        case "clear":
            return AnyShapeStyle(Color.clear)
        default:
            throw AdFailure("unknown background « \(name) » (real, night, clear)")
        }
    }

    private static func live(_ job: AdJob) async throws -> AdOutcome {
        let state = job.string("state") ?? (job.args["paused"] != nil ? "paused" : (job.args["rest"] != nil || job.args["from"] != nil ? "rest" : "ready"))
        // The seconds of rest left in each picture (nil: no rest running).
        var rests: [Double?]
        switch state {
        case "rest":
            if let from = job.args["from"].flatMap(Double.init) {
                let to = job.number("to", 0)
                guard from >= to, to >= 0, from - to <= 600 else { throw AdFailure("from= must be ≥ to= ≥ 0, 600 s apart at most") }
                rests = stride(from: from, through: to, by: -1).map { Optional($0) }
            } else {
                rests = [job.number("rest", 84)]
            }
        case "paused", "ready":
            rests = [nil]
        default:
            throw AdFailure("unknown state « \(state) » (rest, paused, ready)")
        }
        let background = try liveBackground(job.string("bg") ?? "real")
        let scheme: ColorScheme = job.args["scheme"] == "light" ? .light : .dark
        let attributes = WorkoutActivityAttributes(routineName: job.string("routine") ?? tr("Haut du corps"))
        let restTotal = max(1, job.number("restTotal", 120))
        let now = MK.now
        let width = CGFloat(job.number("w", 372))
        let radius = CGFloat(job.number("radius", 24))
        let scale = job.scale(3)
        var frames: [[String: Any]] = []
        var renderers: Set<String> = []
        for (index, rest) in rests.enumerated() {
            let content = WorkoutActivityAttributes.ContentState(
                exercise: job.string("exercise") ?? tr("Développé couché"),
                setNumber: job.int("set", 3),
                sets: job.int("sets", 4),
                load: job.string("load") ?? tr("\(8) × \(60) kg"),
                doneSets: job.int("done", 2),
                totalSets: job.int("total", 14),
                restStart: rest.map { now.addingTimeInterval($0 - restTotal) },
                restEnd: rest.map { now.addingTimeInterval($0) },
                restPaused: state == "paused" ? job.number("paused", 45) : nil
            )
            // style=ruby (any AppStyleID name): the activity in that app style, as a Premium user who chose it sees it.
            let styleOverride = try job.string("style").map { name -> AppStyle in
                guard let id = AppStyleID(named: name) else { throw AdFailure("unknown app style « \(name) »") }
                return AppStyle.style(id)
            }
            let view = WorkoutActivityView(attributes: attributes, state: content, isLive: false, now: now, styleOverride: styleOverride)
                .frame(width: width)
                .background(background, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
                .environment(\.colorScheme, scheme)
            let file = rests.count > 1 ? "\(job.name)-" + String(format: "%03d", index) + ".png" : "\(job.name).png"
            // The bar of sets done is a ProgressView, which ImageRenderer can't draw: a real snapshot first.
            let usesSnapshot = job.string("render").map { $0 == "snapshot" } ?? true
            let (drawn, renderer) = await picture(view, width: width, height: nil, scale: scale, snapshot: usesSnapshot)
            try save(drawn, file)
            renderers.insert(renderer)
            frames.append(["index": index, "file": file, "rest": rest ?? -1])
        }
        if rests.count > 1 {
            try writeJSON(["fps": 1, "state": state, "background": job.string("bg") ?? "real", "frames": frames], "\(job.name).json")
        }
        return AdOutcome(files: rests.count + (rests.count > 1 ? 1 : 0), note: renderers.sorted().joined(separator: "+"))
    }

    // MARK: - Study Live Activity

    /// study (ads, 2026-12-06): the study timer on the Lock Screen, still (StudyActivityView, the view the widget extension shows):
    /// course= color=HEX elapsed=seconds week=minutes already studied goal=minutes bg=real|night|clear scheme w radius scale.
    private static func study(_ job: AdJob) async throws -> AdOutcome {
        let now = MK.now
        let attributes = StudyActivityAttributes(
            courseName: job.string("course") ?? tr("Étude"),
            colorHex: job.string("color").flatMap { isHex($0) ? $0 : nil } ?? ScheduleKind.course.colorHex
        )
        let state = StudyActivityAttributes.ContentState(
            start: now.addingTimeInterval(-max(0, job.number("elapsed", 0))),
            weekMinutesBefore: max(0, job.int("week", 0)),
            weeklyGoalMinutes: max(1, job.int("goal", 600))
        )
        let background = try liveBackground(job.string("bg") ?? "real")
        let scheme: ColorScheme = job.args["scheme"] == "light" ? .light : .dark
        let width = CGFloat(job.number("w", 372))
        let radius = CGFloat(job.number("radius", 24))
        let view = StudyActivityView(attributes: attributes, state: state, isLive: false, now: now)
            .frame(width: width)
            .background(background, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .environment(\.colorScheme, scheme)
        // The week's bar is a ProgressView, which ImageRenderer can't draw: a real snapshot first, as for the workout.
        let usesSnapshot = job.string("render").map { $0 == "snapshot" } ?? true
        let (drawn, renderer) = await picture(view, width: width, height: nil, scale: job.scale(3), snapshot: usesSnapshot)
        try save(drawn, "\(job.name).png")
        return AdOutcome(files: 1, note: renderer)
    }

    // MARK: - Exercise demonstrations

    /// The angle: an index (0, 1…) or the name the app shows under the figure (« Profil », « 3/4 », « Face »…).
    private static func demoView(_ value: String?, _ animation: DemoModel) throws -> Int {
        guard let value else { return 0 }
        if let index = animation.views.firstIndex(where: { $0.name.lowercased() == value.lowercased() }) { return index }
        if let index = Int(value), animation.views.indices.contains(index) { return index }
        throw AdFailure("\(animation.id) has no view « \(value) » (\(animation.views.map(\.name).joined(separator: ", ")))")
    }

    @ViewBuilder
    private static func demoBackground(_ kind: String, _ palette: DemoPalette) -> some View {
        switch kind {
        // The rounded card of the exercise sheet (ExerciseDemoView).
        case "card": RoundedRectangle(cornerRadius: 20, style: .continuous).fill(palette.background)
        case "fill": Rectangle().fill(palette.background)
        default: Color.clear
        }
    }

    /// One picture of a demonstration: the figure at phase p, as the exercise sheet's Canvas draws it.
    private static func demoFrame(_ animation: DemoModel, p: Double, view viewIndex: Int, width: CGFloat, height: CGFloat,
                                  scale: CGFloat, background: String, palette: DemoPalette, file: String) throws {
        try autoreleasepool {
            let canvas = Canvas { context, size in
                DemoRenderer.draw(animation, p: p, view: viewIndex, in: &context, size: size, palette: palette)
            }
            .frame(width: width, height: height)
            .background { demoBackground(background, palette) }
            try save(image(canvas, width: width, height: height, scale: scale), file)
        }
    }

    private static func demo(_ job: AdJob) async throws -> AdOutcome {
        guard let id = job.string("exercise"), let animation = ExerciseDemos.demo(for: id) else {
            throw AdFailure("no demonstration for « \(job.string("exercise") ?? "") »")
        }
        let fps = min(120, max(1, job.number("fps", 60)))
        let viewIndex = try demoView(job.string("view"), animation)
        let width = CGFloat(job.number("w", 402))
        let height = CGFloat(job.number("h", 236))
        let scale = job.scale(3)
        let backgroundKind = job.string("bg") ?? "clear"
        let palette = DemoPalette(scheme: job.scheme, accentHex: job.string("accent") ?? MiniApp.fitness.colorHex)
        // One loop of the movement: frame i shows the figure at i / fps seconds (no clock involved).
        let count = max(1, Int((animation.duration * fps).rounded()))
        guard count <= 3000 else { throw AdFailure("\(count) frames: lower fps") }
        var frames: [[String: Any]] = []
        for frame in 0..<count {
            let seconds = Double(frame) / fps
            let phase = animation.phase(at: seconds)
            let file = "\(job.name)-" + String(format: "%04d", frame) + ".png"
            try demoFrame(animation, p: phase.p, view: viewIndex, width: width, height: height, scale: scale,
                          background: backgroundKind, palette: palette, file: file)
            frames.append([
                "index": frame, "file": file, "t": seconds, "p": phase.p,
                "label": phase.label ?? -1, "phase": phase.label.map { animation.labels[$0] } ?? "",
            ])
            if frame % 24 == 23 { try? await Task.sleep(for: .milliseconds(5)) }
        }
        try writeJSON([
            "exercise": id, "view": animation.views[viewIndex].name, "fps": fps, "duration": animation.duration,
            "frames": count, "loop": animation.loop, "labels": animation.labels, "scheme": job.scheme == .dark ? "dark" : "light",
            "background": backgroundKind, "width": Double(width * scale), "height": Double(height * scale), "frame": frames,
        ], "\(job.name).json")
        return AdOutcome(files: count + 1)
    }

    // MARK: - Drawing and writing

    /// A SwiftUI view drawn by ImageRenderer (as HomeSetupSheet saves its wallpaper), `scale` pixels per point,
    /// transparent where nothing is drawn. Without a height, the view takes its own.
    private static func image<V: View>(_ view: V, width: CGFloat, height: CGFloat?, scale: CGFloat, opaque: Bool = false) -> UIImage? {
        let renderer = ImageRenderer(content: view.environment(\.drawsPackIconsNow, true))
        renderer.proposedSize = ProposedViewSize(width: width, height: height)
        renderer.scale = scale
        renderer.isOpaque = opaque
        return renderer.uiImage
    }

    /// A real snapshot of the view, drawn by UIKit in a window behind the app (what the screen would show),
    /// for views with parts UIKit draws (a linear ProgressView), which ImageRenderer leaves as a placeholder.
    private static func snapshot<V: View>(_ view: V, width: CGFloat, height: CGFloat?, scale: CGFloat) async -> UIImage? {
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return nil }
        let host = UIHostingController(rootView: view.environment(\.drawsPackIconsNow, true))
        host.safeAreaRegions = []
        host.view.backgroundColor = .clear
        let fitted = host.sizeThatFits(in: CGSize(width: width, height: height ?? .greatestFiniteMagnitude))
        let size = CGSize(width: width, height: ceil(height ?? fitted.height))
        guard size.height > 0, size.height < 4000 else { return nil }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue - 1)
        window.frame = CGRect(origin: .zero, size: size)
        window.backgroundColor = .clear
        window.rootViewController = host
        window.isHidden = false
        host.view.frame = window.bounds
        defer {
            window.isHidden = true
            window.rootViewController = nil
        }
        try? await Task.sleep(for: .milliseconds(350))
        host.view.layoutIfNeeded()
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        var didDraw = false
        let shot = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            didDraw = host.view.drawHierarchy(in: CGRect(origin: .zero, size: size), afterScreenUpdates: true)
        }
        return didDraw && !isBlank(shot) ? shot : nil
    }

    /// The snapshot when asked and it worked, else ImageRenderer; and which one drew it.
    private static func picture<V: View>(_ view: V, width: CGFloat, height: CGFloat?, scale: CGFloat, snapshot: Bool) async -> (UIImage?, String) {
        if snapshot, let shot = await Self.snapshot(view, width: width, height: height, scale: scale) {
            return (shot, "snapshot")
        }
        return (image(view, width: width, height: height, scale: scale), snapshot ? "image (snapshot failed)" : "image")
    }

    /// True when nothing is drawn in a picture (a snapshot taken before the view reached the screen).
    private static func isBlank(_ rendered: UIImage) -> Bool {
        guard let cgImage = rendered.cgImage else { return true }
        let side = 24
        var pixels = [UInt8](repeating: 0, count: side * side * 4)
        let isDrawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(
                data: buffer.baseAddress, width: side, height: side, bitsPerComponent: 8, bytesPerRow: side * 4,
                space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return false }
            context.draw(cgImage, in: CGRect(x: 0, y: 0, width: side, height: side))
            return true
        }
        guard isDrawn else { return true }
        return stride(from: 3, to: pixels.count, by: 4).allSatisfy { pixels[$0] == 0 }
    }

    private static func save(_ rendered: UIImage?, _ file: String) throws {
        guard let data = rendered?.pngData() else { throw AdFailure("nothing drawn for \(file)") }
        try data.write(to: folder.appendingPathComponent(file))
    }

    private static func writeJSON(_ object: [String: Any], _ file: String) throws {
        let data = try JSONSerialization.data(withJSONObject: object, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: folder.appendingPathComponent(file))
    }
}

/// One line of Documents/ad_export.txt: `<type> <name> key=value…`.
struct AdJob {
    let type: String
    let name: String
    let args: [String: String]

    init(_ line: String) {
        let tokens = line.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
        type = tokens.first ?? ""
        // The name becomes a file name: no folder, no space.
        let raw = tokens.count > 1 ? tokens[1] : "unnamed"
        name = raw.replacingOccurrences(of: "/", with: "-")
        var args: [String: String] = [:]
        for token in tokens.dropFirst(2) {
            let pair = token.split(separator: "=", maxSplits: 1).map(String.init)
            if pair.count == 2 { args[pair[0]] = pair[1].removingPercentEncoding ?? pair[1] }
        }
        self.args = args
    }

    func string(_ key: String) -> String? {
        guard let value = args[key], !value.isEmpty else { return nil }
        return value
    }

    func number(_ key: String, _ fallback: Double) -> Double { args[key].flatMap(Double.init) ?? fallback }
    func int(_ key: String, _ fallback: Int) -> Int { args[key].flatMap(Int.init) ?? fallback }
    var scheme: ColorScheme { args["scheme"] == "dark" ? .dark : .light }

    /// Pixels per point, 1 to 8.
    func scale(_ fallback: CGFloat) -> CGFloat {
        CGFloat(min(8, max(1, number("scale", Double(fallback)))))
    }
}

/// What a job wrote: the files, and a word on how (the renderer used, what was left out).
struct AdOutcome {
    var files: Int
    var note: String = ""
}

extension ComboPart {
    /// Ads: the parts of a combined widget from its kinds (`nextSet+trainingStreak`), each one small, with the demo
    /// content the Store combos use (`tasks:medium+deadline+project`: the first one on a whole row). Nil when they don't
    /// fill a medium or a large widget.
    static func adParts(_ spec: String) -> [ComboPart]? {
        let pieces = spec.split(separator: "+").map { $0.split(separator: ":").map(String.init) }
        let parsed: [(WidgetKind, WidgetFormat)] = pieces.compactMap { piece in
            guard let kind = piece.first.flatMap({ WidgetKind(rawValue: $0) }) else { return nil }
            return (kind, piece.count > 1 ? WidgetFormat(rawValue: piece[1]) ?? .small : .small)
        }
        guard parsed.count >= 2 else { return nil }
        let parts = parsed.map { kind, size in
            let base = TemplateCatalog.template(for: kind)?.makeDesign() ?? WidgetDesign.starter(for: kind)
            return ComboPart(kind: kind, options: base.options, name: kind.title, size: size)
        }
        return ComboLayout.format(parts) == nil ? nil : parts
    }
}

/// Ads, « Empty your head before bed. »: the evening of the character, step by step. 0: nothing yet; 1…3: his tasks;
/// 4: the deadline; 5: the project made of these tasks; 6…8: one more task done, in both; 9: a last thought.
enum AdBedtime {
    static func apply(_ step: Int, tasks: inout [TaskItem], productivity: inout ProductivityState, now: Date) {
        let today = DateMath.startOfDay(now)
        let done = min(3, max(0, step - 5))
        let names = ["Send the invoice", "Call the mechanic", "Clean the kitchen"]
        tasks = names.prefix(max(0, step)).enumerated().map { pair in
            TaskItem(title: pair.element, isDone: pair.offset < done, completedAt: pair.offset < done ? now : nil, due: today)
        }
        if step >= 9 { tasks.append(TaskItem(title: "Buy flowers for my girlfriend", due: today)) }
        let due = Calendar.current.date(byAdding: .day, value: 2, to: today)?.addingTimeInterval(17 * 3_600) ?? now
        productivity.deadlines = step >= 4 ? [Deadline(title: "Pay rent", date: due)] : []
        productivity.projects = step >= 5 ? [Project(name: "My week", colorHex: "2F8F7A", tasks: names.enumerated().map { pair in
            ProjectTask(title: pair.element, isDone: pair.offset < done, completedAt: pair.offset < done ? now : nil)
        })] : []
    }
}

/// Ads, « Same calories. Not the same protein. »: the day without any meal, then a lunch of the food table noted now, as « Ajouter »
/// of the Nutrition mini-app logs it (`food=` of an export job, `-screenshotMealsNone 1 -screenshotFood …` of a screen).
enum AdMeals {
    /// `id:grams` pairs separated by `|` or `,` (`pasta:250|tomatosauce:125`), ids of FoodDatabase with or without « builtin. »;
    /// nil for an unknown food or a weight that is not a positive number.
    static func items(_ text: String) -> [(food: FoodItem, grams: Double)]? {
        var items: [(food: FoodItem, grams: Double)] = []
        for pair in text.split(whereSeparator: { $0 == "|" || $0 == "," }) {
            let parts = pair.split(separator: ":")
            guard parts.count == 2, let grams = Double(parts[1]), grams > 0 else { return nil }
            let id = String(parts[0])
            guard let food = FoodDatabase.item(id) ?? FoodDatabase.item("builtin.\(id)") else { return nil }
            items.append((food: food, grams: grams))
        }
        return items.isEmpty ? nil : items
    }

    static func clearDay(_ state: inout NutritionState, now: Date) {
        state.entries.removeAll { DateMath.isSameDay($0.date, now) }
    }

    static func log(_ items: [(food: FoodItem, grams: Double)], into state: inout NutritionState, now: Date, meal: MealType = .lunch) {
        for item in items { state.log(item.food, grams: item.grams, meal: meal, at: now) }
    }
}

/// Ads, « What's your deadlift PR? » (c1223-0900-2): the demo workout under way on a chosen routine of the sample, whatever the day
/// of the run (`fitness=full` of an export job, `-screenshotFitnessRoutine full` of a screen). As SampleData.fitness does with the
/// day's routine: started 25 minutes ago, three sets done, the rest running. The session the sample had started is dropped, never
/// archived, so that the history (records, week, streak) stays the sample's; the same however many times it runs.
enum AdFitness {
    /// The routines of SampleData.fitness by a short id.
    private static let names = ["upper": tr("Haut du corps"), "lower": tr("Bas du corps"), "full": tr("Full body")]

    /// The exercises of a routine of the sample replaced (`workout=` of an export job). False when the id or its routine is unknown.
    static func setExercises(_ exercises: [ExerciseTemplate], of id: String, in state: inout FitnessState) -> Bool {
        guard let name = names[id], let index = state.routines.firstIndex(where: { $0.name == name }) else { return false }
        state.routines[index].exercises = exercises
        return true
    }

    /// False, the state left as it is, when the id or its routine is unknown.
    @discardableResult
    static func startDemoSession(_ id: String, in state: inout FitnessState, now: Date, setsDone: Int = 3) -> Bool {
        guard let name = names[id], let routine = state.routines.first(where: { $0.name == name }) else { return false }
        state.cancelActive()
        state.startSession(routine, at: now.addingTimeInterval(-25 * 60))
        for _ in 0..<setsDone { state.completeNextSet(at: now.addingTimeInterval(-60)) }
        state.active?.restEndsAt = now.addingTimeInterval(75)
        return true
    }
}

/// Ads, « Every family dinner: "So… how are your investments?" » (c1219-1300): a made-up portfolio worth about $20,000, in gain (cash at
/// 1,250 so that the rounded shares add up to 100 %), with no
/// third-party brand (a generic « World ETF » in place of the sample's ETF), a watchlist of four coins and fixed prices, so that
/// every run shows the same figures (`invest=` of an export job, `-screenshotInvest` of a screen). Fixed ids: the colours of the
/// placements (`PlacementColors`, drawn from the id) are the same on the widgets and on the Placements page.
/// Step 1: the prices of the capture; step 2: a minute later, each coin moved by `moves` (« live »).
enum AdInvest {
    private static let coins: [(id: String, symbol: String, name: String, price: Double, change: Double)] = [
        ("bitcoin", "BTC", "Bitcoin", 64_210, 2.4), ("ethereum", "ETH", "Ethereum", 3_180, -1.2),
        ("solana", "SOL", "Solana", 148, 5.6), ("cardano", "ADA", "Cardano", 0.62, 1.9),
    ]
    private static let moves: [String: Double] = ["bitcoin": 0.003, "ethereum": -0.002, "solana": 0.003, "cardano": -0.002]
    private static let shareChanges: [String: Double] = ["WORLD": 0.6, "EXMP": 1.1]

    static func portfolio() -> PortfolioState {
        func id(_ last: String) -> UUID { UUID(uuidString: "AD000000-0000-4000-8000-0000000000\(last)") ?? UUID() }
        var state = PortfolioState()
        state.holdings = [
            Holding(id: id("01"), kind: .etf, name: "World ETF", symbol: "WORLD", quantity: 160, costBasis: 5_400, manualPrice: 41.25),
            Holding(id: id("02"), kind: .stock, name: "SagSécurité Inc.", symbol: "EXMP", quantity: 18, costBasis: 2_700, manualPrice: 186.4),
            Holding(id: id("03"), kind: .crypto, name: "Bitcoin", symbol: "bitcoin", quantity: 0.08, costBasis: 4_200),
            Holding(id: id("04"), kind: .crypto, name: "Ethereum", symbol: "ethereum", quantity: 1.2, costBasis: 3_000),
            Holding(id: id("05"), kind: .cash, name: tr("Liquidités"), symbol: "CAD", quantity: 1_250, costBasis: 1_250),
        ]
        state.watchlist = coins.map(\.id)
        return state
    }

    /// The price and the change of a coin at this step: the change of step 2 follows from the same previous close.
    private static func quote(_ coin: (id: String, symbol: String, name: String, price: Double, change: Double), step: Int) -> (price: Double, change: Double) {
        let move = step == 2 ? moves[coin.id] ?? 0 : 0
        return (coin.price * (1 + move), ((1 + coin.change / 100) * (1 + move) - 1) * 100)
    }

    static func apply(_ step: Int, to data: inout DomainData, now: Date) {
        data.portfolio = portfolio()
        var prices: [String: Double] = [:]
        var changes = shareChanges
        data.quotes = coins.map { coin in
            let live = quote(coin, step: step)
            prices[coin.id] = live.price
            changes[coin.id] = live.change
            return CoinQuote(id: coin.id, symbol: coin.symbol, name: coin.name, price: live.price, change24h: live.change, fetchedAt: now)
        }
        data.prices = PriceBook(prices: prices, changes: changes, fetchedAt: now)
    }

    /// Bitcoin for the Crypto widget: a fixed week (56 points, rising with a dip) ending at the price of the step.
    static func bitcoin(_ step: Int, now: Date, currency: String) -> CoinSnapshot {
        let coin = coins[0]
        let current = quote(coin, step: step)
        var line = (0..<56).map { index -> Double in
            let point = Double(index)
            return 1 + sin(point / 6) * 0.018 + point * 0.0006
        }
        let scale = coin.price / (line.last ?? 1)
        line = line.map { $0 * scale }
        line[line.count - 1] = current.price
        return CoinSnapshot(id: coin.id, symbol: coin.symbol, name: coin.name, currency: currency.uppercased(), price: current.price,
                            change24h: current.change, sparkline: line, fetchedAt: now)
    }
}

/// Ads, « One light for every day you tried. »: three habits kept for half a year, with missed days, more regular lately.
enum AdLights {
    static func habits(now: Date, isEmpty: Bool = false) -> [Habit] {
        let names = [("Go for a walk", "figure.walk", "FFC46B"), ("Read ten pages", "book.fill", "FFB066"), ("Call someone", "phone.fill", "FFD98A")]
        return names.enumerated().map { pair in
            let days = isEmpty ? [] : (0..<224).filter { offset in
                guard offset > 0 else { return true }
                let hash = (offset &* 73 &+ pair.offset &* 151 &+ (offset &* offset) % 97 &* 31) % 100
                return hash < 92 - offset * 58 / 224
            }.map { DateMath.dayKey(DateMath.calendar.date(byAdding: .day, value: -$0, to: now) ?? now) }
            return Habit(name: pair.element.0, symbol: pair.element.1, colorHex: pair.element.2, completedDays: days)
        }
    }
}

/// Ads, « A new quote every morning. »: a list of thirty quotes, one shown each day.
enum AdNotes {
    static let texts = [
        "Small steps still move.", "Rest is part of the work.", "Finish one thing today.",
        "Less noise. More morning.", "Slow is still forward.", "Today only asks for today.",
        "Be kind to tomorrow's you.", "Drink water. Then decide.", "Try again, but calmer.",
        "Good things need practice.", "Leave the phone. See the sky.", "Say it simply.",
        "Keep your word to yourself.", "Start messy. Clean up later.", "Ask the question.",
        "One page is a start.", "Call someone you love.", "Your pace is a pace.",
        "Open the window first.", "Nothing grows overnight.", "Be where your coffee is.",
        "Choose the longer walk.", "You've done harder things.", "Let it be easy today.",
        "Notice three good things.", "Make room for good news.", "Do the hard thing first.",
        "Take the scenic route.", "Begin before the mood does.", "Look how far you came.",
    ]

    /// Note `number` (1 is the first) alone, in a palette of the mini-app.
    static func quote(_ number: Int, palette: String?) -> QuoteContent {
        var quote = QuoteContent(text: texts[min(texts.count, max(1, number)) - 1])
        if let palette = QuotePalette.all.first(where: { $0.id == palette }) { quote.apply(palette) }
        return quote
    }

    /// The widget with the whole list, one a day from today.
    static func design(palette: String? = nil) -> WidgetDesign {
        var design = WidgetDesign(kind: .quote, format: .medium)
        design.name = "Daily quotes"
        var content = quote(1, palette: palette)
        content.texts = texts
        design.options.quote = content
        design.options.daily = DailyRotation(startDay: Date(), seed: 1)
        return design
    }
}

/// Why a job wrote nothing (written in done.txt).
struct AdFailure: Error {
    let reason: String

    init(_ reason: String) {
        self.reason = reason
    }
}
/// A widget as iOS draws it on a Home Screen set to « Clair » or « Teinté » (ads only): the content without colors
/// (`forcesMonochromeRendering`), multiplied by the tint, on a translucent glass plate with a fine light edge. The plate
/// keeps transparency, so the wallpaper (blurred) shows through it when the ad composes the Home Screen.
private struct MonochromeWidget: View {
    let design: WidgetDesign
    let family: WidgetFamily
    let payload: WidgetPayload
    let date: Date
    let tint: Color
    let glass: Color
    let isTinted: Bool

    var body: some View {
        let size = WidgetMetrics.size(family)
        let shape = RoundedRectangle(cornerRadius: WidgetMetrics.cornerRadius, style: .continuous)
        WidgetCanvas(design: design, family: family, date: date, payload: payload, isPremium: true, isInteractive: false)
            .environment(\.forcesMonochromeRendering, true)
            .frame(width: size.width, height: size.height)
            .containerShape(shape)
            .colorMultiply(tint)
            .fontDesign(nil)
            .background {
                ZStack {
                    shape.fill(Color.black.opacity(isTinted ? 0.42 : 0.18))
                    shape.fill(glass.opacity(isTinted ? 0.10 : 0.14))
                    // The light the glass catches on its upper edge.
                    shape.fill(LinearGradient(colors: [Color.white.opacity(0.10), .clear], startPoint: .top, endPoint: .center))
                }
            }
            .clipShape(shape)
            .overlay {
                shape.strokeBorder(
                    LinearGradient(colors: [glass.opacity(0.85), glass.opacity(0.25), glass.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 1
                )
            }
    }
}
#endif

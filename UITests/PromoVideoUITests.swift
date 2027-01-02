import XCTest

/// The scenes of the promo videos (TikTok, Instagram): each test plays one moment of the app slowly,
/// like a person would, while the CI records the simulator's screen (`[video]` in the commit message).
/// They check nothing: a missing element only makes the scene shorter, never stops the recording.
final class PromoVideoUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = true
    }

    override func tearDown() {
        app?.terminate()
    }

    // MARK: Helpers

    private func launch(_ screen: String, _ extra: [String] = [], language: String = "fr") {
        app = XCUIApplication()
        // « -studioPanelStill »: the Studio keeps its large widget while the video changes its settings.
        app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", "\(language)_CA", "-screenshotScreen", screen,
                               "-studioPanelStill", "YES"] + extra
        app.launch()
    }

    private func pause(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }

    /// A slow drag of the page, like a thumb reading it.
    private func scroll(down: Bool = true, distance: CGFloat = 0.28) {
        let from: CGFloat = down ? 0.7 : 0.35
        let to = down ? from - distance : from + distance
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: from))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: to))
        start.press(forDuration: 0.08, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.15)
    }

    /// One quick stride down the page (captures of the marketing HQ): a fast drag of 30 % of the screen, held at the end so the
    /// page does not keep gliding. Short enough for two still frames in a row to share most of the page (the stitching needs
    /// the overlap: a header that fades what passes under it, a floating button, hide a part of each frame), quick enough to
    /// keep the recording small (GitHub refuses a file over 100 MB).
    private func stride() {
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.42))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .fast, thenHoldForDuration: 0.3)
    }

    /// Waits until the app really shows its screen, then holds still. On a slow simulator `launch()` can return seconds before
    /// anything is drawn (2026-11-10: the first stride left before the top of the Finances page was ever filmed).
    private func settle(_ seconds: TimeInterval) {
        _ = app.wait(for: .runningForeground, timeout: 20)
        _ = app.staticTexts.firstMatch.waitForExistence(timeout: 20)
        pause(seconds)
    }

    /// A capture asked by the marketing HQ (ardane-hq, server/captures.js writes UITests/CapturePlan.swift), played BEFORE the
    /// scene, one capture per scene so each recording stays well under GitHub's 100 MB per file (four pages in one recording
    /// weighed 198 MB, then 105 MB, on 2026-11-10). The screen is opened, held still, then scrolled in quick strides with a
    /// still moment after each (the still frames are stitched into one tall image, renderer/stitch_scroll.py). The simulator's
    /// Home Screen shows before and after: that is how the capture is cut out of the recording.
    /// The demo data is written in the language of the launch that creates it, and the scenes run in French: a capture in
    /// another language first opens the app as a new person (`home-fresh` clears the demo data, the next launch writes it again
    /// in its own language), and clears it again afterwards so that the scene gets its French data back. These short launches
    /// follow each other without going back to the simulator's Home Screen (2.5 s each: never mistaken for the capture, held 6 s).
    private func playCapture(_ index: Int) {
        guard index < CapturePlan.items.count else { return }
        let item = CapturePlan.items[index]
        let foreign = item.language != "fr"
        pause(2)
        if foreign {
            launch("home-fresh", language: item.language)
            settle(2.5)
        }
        launch(item.screen, language: item.language)
        settle(6)
        for _ in 0..<item.steps {
            stride()
            pause(0.8)
        }
        pause(1.5)
        if foreign {
            launch("home-fresh")
            settle(2.5)
        }
        app.terminate()
        pause(4)
    }

    /// A real manipulation of the iPhone asked by the plan (« iphone-… », RealPhoneScenes): filmed alone, without the scene that
    /// usually follows a capture.
    private func playRealPhone(_ index: Int) -> Bool {
        guard index < CapturePlan.items.count, CapturePlan.items[index].screen.hasPrefix("iphone-") else { return false }
        RealPhoneScenes().play(CapturePlan.items[index].screen)
        return true
    }

    /// Taps an element once it is there and on screen (scrolling down a little if needed).
    @discardableResult
    private func tap(_ element: XCUIElement, timeout: TimeInterval = 6) -> Bool {
        guard element.waitForExistence(timeout: timeout) else { return false }
        var drags = 0
        while !element.isHittable && drags < 6 {
            scroll(distance: 0.2)
            drags += 1
        }
        guard element.isHittable else { return false }
        element.tap()
        return true
    }

    /// The buttons of a row at the top of an element (the rounds of a week, the days of a table), left to right.
    private func topButtons(of container: XCUIElement, within height: CGFloat) -> [XCUIElement] {
        container.buttons.allElementsBoundByIndex
            .filter { $0.frame.minY < container.frame.minY + height && $0.frame.width > 10 }
            .sorted { $0.frame.minX < $1.frame.minX }
    }

    /// A horizontal swipe across an element, slow enough to be seen.
    private func swipe(_ element: XCUIElement, left: Bool) {
        let start = element.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.85 : 0.15, dy: 0.5))
        let end = element.coordinate(withNormalizedOffset: CGVector(dx: left ? 0.15 : 0.85, dy: 0.5))
        start.press(forDuration: 0.05, thenDragTo: end, withVelocity: .default, thenHoldForDuration: 0.05)
    }

    // MARK: Scenes

    /// « Mon Quotidien »: the whole day on one screen, read from top to bottom.
    func testVideoMonQuotidien() {
        launch("home")
        pause(2.5)
        for _ in 0..<4 {
            scroll()
            pause(1.3)
        }
        pause(0.8)
        scroll(down: false, distance: 0.45)
        pause(0.6)
        scroll(down: false, distance: 0.45)
        pause(1.5)
    }

    /// Planning: the week as a table, a day picked, the next week and back.
    func testVideoPlanning() {
        if playRealPhone(3) { return }
        playCapture(3)
        launch("app-planning")
        let table = app.otherElements["week-timetable"]
        guard table.waitForExistence(timeout: 12) else { return }
        pause(2)
        let days = topButtons(of: table, within: 60)
        for index in [1, 3, 5] where days.indices.contains(index) {
            days[index].tap()
            pause(1.1)
        }
        swipe(table, left: true)
        pause(1.6)
        swipe(table, left: false)
        pause(1.2)
        let today = app.buttons["Aujourd'hui"].firstMatch
        if today.exists && today.isHittable { today.tap() }
        pause(1)
        scroll(distance: 0.35)
        pause(1.6)
    }

    /// Fitness: the week in rounds, a day looked at, then the workout under way, a set done.
    func testVideoFitness() {
        launch("app-fitness")
        let week = app.otherElements["week-card"]
        guard week.waitForExistence(timeout: 12) else { return }
        pause(2)
        scroll(distance: 0.18)
        pause(0.8)
        let rounds = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "week-day-")).allElementsBoundByIndex
        let todayIndex = rounds.firstIndex { $0.isSelected } ?? (rounds.count - 1)
        for index in [0, 1, 2] where rounds.indices.contains(index) && index != todayIndex {
            rounds[index].tap()
            pause(1.1)
        }
        if rounds.indices.contains(todayIndex) { rounds[todayIndex].tap() }
        pause(1)
        scroll(down: false, distance: 0.3)
        pause(0.6)
        if tap(app.buttons["fitness-resume-card"]) || tap(app.buttons["fitness-resume"]) {
            pause(1.6)
            let done = app.buttons["session-set-done"]
            if tap(done) { pause(2.2) }
            if done.exists, done.isHittable { done.tap(); pause(2.2) }
        }
        pause(1)
    }

    /// Nutrition: what is left today, a food added in two taps, the ring that follows.
    func testVideoNutrition() {
        launch("app-nutrition")
        guard app.otherElements["nutrition-hero"].waitForExistence(timeout: 12) else { return }
        pause(2.2)
        if tap(app.buttons["nutrition-search"]) {
            pause(1.4)
            let food = app.buttons.matching(identifier: "food-row").firstMatch
            if tap(food, timeout: 8) {
                pause(1.4)
                let save = app.navigationBars.buttons.matching(NSPredicate(format: "label == %@", "Enregistrer")).firstMatch
                if save.waitForExistence(timeout: 6) { save.tap() }
            }
        }
        pause(2)
        scroll(distance: 0.3)
        pause(1.3)
        scroll(distance: 0.3)
        pause(1.5)
    }

    /// The Studio: one widget, styles after styles, then palettes.
    func testVideoStudio() {
        if playRealPhone(2) { return }
        playCapture(2)
        launch("studio-content")
        // The Studio opens on « Contenu »: the tools are in the row, « Contenu » last.
        let styleChapter = app.buttons["studio-style"]
        guard styleChapter.waitForExistence(timeout: 15) else { return }
        pause(1.5)
        styleChapter.tap()
        guard app.buttons["studio-style"].waitForExistence(timeout: 8) else { return }
        app.buttons["studio-style"].tap()
        pause(1)
        // The Aura row, right under the originals: the rows further down are only created once scrolled to.
        for look in ["aura-halo", "aura-opale", "aura-aube", "aura-spirit", "aura-holo", "dark"] {
            let button = app.buttons["style-\(look)"].firstMatch
            if tap(button, timeout: 3) { pause(1.1) }
        }
        let colors = app.buttons["studio-colors"]
        if colors.exists {
            // The sections bar centers the one chosen: go through « Style » first.
            let style = app.buttons["studio-style"]
            if style.exists { style.tap(); pause(0.5) }
            colors.tap()
            pause(0.8)
            for palette in ["ocean", "coral", "sunset"] {
                if tap(app.buttons["palette-\(palette)"].firstMatch, timeout: 3) { pause(1.1) }
            }
        }
        pause(1.2)
    }

    /// Finances: the balance over the month, three months, the year.
    func testVideoFinances() {
        launch("app-finances")
        guard app.otherElements["finances-balance"].waitForExistence(timeout: 12) else { return }
        pause(2.2)
        for period in ["3 mois", "Année", "Mois"] {
            let button = app.segmentedControls.buttons[period].firstMatch
            if button.exists { button.tap(); pause(1.6) }
        }
        scroll(distance: 0.3)
        pause(1.3)
        scroll(distance: 0.3)
        pause(1.5)
    }

    /// The launch: the two halves of the A slide in, the name rises under them.
    func testVideoLaunch() {
        launch("launch")
        pause(4)
    }

    /// « Icône de l'app »: the icons to choose from, read slowly.
    func testVideoIcons() {
        if playRealPhone(1) { return }
        playCapture(1)
        launch("icons")
        pause(2.5)
        scroll(distance: 0.25)
        pause(1.5)
        scroll(down: false, distance: 0.25)
        pause(1.5)
    }

    /// The Store: ready-made Home Screens and packs (after the first capture asked by the marketing HQ, if any).
    func testVideoStore() {
        if playRealPhone(0) { return }
        playCapture(0)
        launch("store")
        pause(2.5)
        for _ in 0..<4 {
            scroll(distance: 0.3)
            pause(1.2)
        }
        pause(1)
    }
}

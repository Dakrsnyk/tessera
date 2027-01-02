import XCTest

/// Real manipulations filmed on the simulated iPhone for an ad that must show exactly what a person does (PDG, 2027-01-02):
/// Ardane opened from its icon, a wallpaper and icons saved to Photos, a widget added to the Home Screen, then Apple's own steps.
/// Played by PromoVideoUITests when UITests/CapturePlan.swift names one of them (« iphone-… »). They check nothing: a missing
/// element is written in the log with what is on screen, and the scene goes on.
final class RealPhoneScenes {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
    private let app = XCUIApplication()

    func play(_ name: String) {
        switch name {
        case "iphone-wallpaper": wallpaper()
        case "iphone-icons": icons()
        // « Ballet rose » (2027-01-02, the PDG's choice for the ad): its wallpaper and its icons, where the thumb of the new hand taps.
        case "iphone-wallpaper-lace": wallpaper(first: "wallpaper-soft-1", card: "wallpaper-soft-18", at: 0.575, place: 0.38)
        case "iphone-icons-rose": icons(category: "light", pack: "iconpack-satin-rose")
        // The ready Home Screens of the Store, « Pink ballet » chosen (2027-01-02, the PDG's new path for the ad).
        case "iphone-ready-home": readyHome("Pink ballet", filter: "#light")
        case "iphone-ready-home-save": readyHome("Pink ballet", filter: "#light", saves: true)
        case "iphone-widget": widget()
        case "iphone-apple": photosSteps()
        case "iphone-shortcuts": shortcutSteps()
        case "iphone-controls", "iphone-crash-reports": ControlGalleryScene().play(name)
        default: note("unknown scene \(name)")
        }
    }

    // MARK: Helpers

    /// Every app in English, whatever the language of the test run.
    private let english = ["-AppleLanguages", "(en)", "-AppleLocale", "en_US"]

    private func pause(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }

    /// A line of the log with the time, to find the moment in the recording.
    private func note(_ text: String) {
        print(String(format: "SCENE %.2f ", Date().timeIntervalSince1970) + text)
        fflush(stdout)
    }

    private func point(_ target: XCUIApplication, _ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        target.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }

    /// The first element with one of these labels or identifiers, exact first, then partial.
    private func find(
        _ labels: [String],
        in root: XCUIApplication,
        types: [XCUIElement.ElementType] = [.button, .menuItem, .icon, .cell, .staticText],
        timeout: TimeInterval = 5
    ) -> XCUIElement? {
        let deadline = Date().addingTimeInterval(timeout)
        repeat {
            for format in ["label ==[c] %@ OR identifier ==[c] %@", "label CONTAINS[c] %@ OR identifier CONTAINS[c] %@"] {
                for type in types {
                    for label in labels {
                        let match = root.descendants(matching: type).matching(NSPredicate(format: format, label, label)).firstMatch
                        if match.exists { return match }
                    }
                }
            }
            pause(0.3)
        } while Date() < deadline
        return nil
    }

    @discardableResult
    private func tap(
        _ labels: [String],
        in root: XCUIApplication,
        types: [XCUIElement.ElementType] = [.button, .menuItem, .icon, .cell, .staticText],
        timeout: TimeInterval = 5,
        optional: Bool = false
    ) -> Bool {
        guard let element = find(labels, in: root, types: types, timeout: timeout) else {
            if !optional { missing(labels.first ?? "", in: root) }
            return false
        }
        note("tap \(labels.first ?? "") at \(element.frame)")
        if element.isHittable {
            element.tap()
        } else if !element.frame.isEmpty, root.frame.contains(element.frame) {
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        } else {
            // Out of the screen: a tap would fail and stop the whole scene.
            if !optional { missing(labels.first ?? "", in: root) }
            return false
        }
        return true
    }

    private func missing(_ label: String, in root: XCUIApplication) {
        note("MISSING \(label)")
        print(String(root.debugDescription.prefix(60_000)))
        fflush(stdout)
    }

    /// The demo data in English and the dark appearance, kept by the app: it then opens from its icon like any person's.
    private func seed() {
        for screen in ["home-fresh", "home"] {
            if app.state != .notRunning {
                app.terminate()
                pause(3)
            }
            app.launchArguments = english + ["-screenshotScreen", screen, "-screenshotAppearance", "dark"]
            app.launch()
            pause(5)
        }
        app.terminate()
        XCUIDevice.shared.press(.home)
        pause(1.5)
        XCUIDevice.shared.press(.home)
        pause(2)
    }

    /// Ardane opened with a tap on its icon.
    private func openFromHome() {
        for _ in 0..<4 {
            let icon = springboard.icons["Ardane"].firstMatch
            if icon.exists && icon.isHittable {
                note("tap the Ardane icon at \(icon.frame)")
                icon.tap()
                _ = app.wait(for: .runningForeground, timeout: 15)
                pause(4)
                return
            }
            point(springboard, 0.9, 0.55).press(forDuration: 0.05, thenDragTo: point(springboard, 0.1, 0.55), withVelocity: .fast, thenHoldForDuration: 0)
            pause(1.2)
        }
        missing("Ardane icon", in: springboard)
        app.launchArguments = english
        app.activate()
        pause(4)
    }

    /// A button of a row that scrolls sideways, brought on screen first.
    @discardableResult
    private func tapInRow(_ identifier: String) -> Bool {
        let button = app.buttons[identifier].firstMatch
        guard button.waitForExistence(timeout: 8) else {
            missing(identifier, in: app)
            return false
        }
        let width = app.frame.width
        var drags = 0
        while drags < 6 && (button.frame.maxX > width - 8 || button.frame.minX < 8) {
            let y = button.frame.midY / max(app.frame.height, 1)
            let left = button.frame.maxX > width - 8
            point(app, left ? 0.8 : 0.3, y).press(forDuration: 0.05, thenDragTo: point(app, left ? 0.3 : 0.8, y), withVelocity: .default, thenHoldForDuration: 0.1)
            pause(0.5)
            drags += 1
        }
        note("tap \(identifier) at \(button.frame)")
        button.tap()
        pause(1.5)
        return true
    }

    /// Scrolls until the middle of an element is at this height of the screen (0 to 1), where the thumb of the ad taps.
    private func bring(_ identifier: String, to height: CGFloat) -> XCUIElement? {
        let button = app.buttons[identifier].firstMatch
        var last: CGFloat?
        for _ in 0..<14 {
            let full = max(app.frame.height, 1)
            var move: CGFloat = 0.4
            if button.exists {
                let middle = button.frame.midY
                // At the end of the page nothing moves any more.
                if let last, abs(middle - last) < 2 { break }
                last = middle
                move = middle / full - height
                if abs(move) < 0.012 { break }
                move = min(max(move, -0.4), 0.4)
                // A drag shorter than the system's threshold would not scroll at all.
                if abs(move) < 0.05 { move += move > 0 ? 0.012 : -0.012 }
            }
            let start: CGFloat = move > 0 ? 0.75 : 0.35
            point(app, 0.97, start).press(forDuration: 0.05, thenDragTo: point(app, 0.97, start - move), withVelocity: .slow, thenHoldForDuration: 0.3)
            pause(0.5)
        }
        guard button.exists else {
            missing(identifier, in: app)
            return nil
        }
        note("\(identifier) is at \(button.frame)")
        return button
    }

    /// The same in a row that scrolls sideways, at this height of the screen.
    private func bringSideways(_ identifier: String, to place: CGFloat, row: CGFloat) -> XCUIElement? {
        let button = app.buttons[identifier].firstMatch
        var last: CGFloat?
        for _ in 0..<20 {
            let full = max(app.frame.width, 1)
            var move: CGFloat = 0.6
            if button.exists {
                let middle = button.frame.midX
                if let last, abs(middle - last) < 2 { break }
                last = middle
                move = middle / full - place
                if abs(move) < 0.02 { break }
                move = min(max(move, -0.6), 0.6)
                if abs(move) < 0.08 { move += move > 0 ? 0.025 : -0.025 }
            }
            let start: CGFloat = move > 0 ? 0.85 : 0.2
            point(app, start, row).press(forDuration: 0.05, thenDragTo: point(app, start - move, row), withVelocity: .slow, thenHoldForDuration: 0.3)
            pause(0.4)
        }
        guard button.exists else {
            missing(identifier, in: app)
            return nil
        }
        note("\(identifier) is at \(button.frame)")
        return button
    }

    /// « Allow » when Ardane adds to Photos for the first time.
    private func allowPhotos() {
        let allow = springboard.alerts.buttons["Allow"].firstMatch
        if allow.waitForExistence(timeout: 4) {
            pause(1)
            note("tap Allow")
            allow.tap()
        }
    }

    private func openStorePage(_ aisle: String) {
        tap(["Store"], in: app, types: [.button])
        pause(2)
        tapInRow("store-go-\(aisle)")
        pause(1)
    }

    // MARK: Ardane

    private func wallpaper(
        first: String = "wallpaper-night-1",
        card name: String = "wallpaper-night-19",
        at height: CGFloat = 0.52,
        place: CGFloat = 0.42
    ) {
        seed()
        note("home screen")
        openFromHome()
        openStorePage("wallpapers")
        // The row of its mood, then sideways to the wallpaper (« Night and storm 19 » at first), under the thumb of the ad.
        guard bring(first, to: height) != nil, let card = bringSideways(name, to: place, row: height) else { return }
        pause(1.5)
        note("tap the wallpaper")
        card.tap()
        pause(2.5)
        tap(["wallpaper-save"], in: app, types: [.button])
        allowPhotos()
        pause(3)
        note("saved")
        XCUIDevice.shared.press(.home)
        pause(2)
    }

    private func icons(category: String = "dark", pack name: String = "iconpack-satin-noir") {
        seed()
        openFromHome()
        openStorePage("icons")
        tapInRow("iconpack-category-\(category)")
        guard let pack = bring(name, to: 0.47) else { return }
        pause(1)
        note("tap the pack")
        pack.tap()
        pause(2.5)
        // The second column, where the thumb of the ad is.
        _ = bring("iconpack-icon-play", to: 0.575)
        pause(1)
        for symbol in ["message", "phone", "people", "chat", "play", "music", "calendar"] {
            let icon = app.buttons["iconpack-icon-\(symbol)"].firstMatch
            guard icon.exists && icon.isHittable else { continue }
            note("tap icon \(symbol) at \(icon.frame)")
            icon.tap()
            pause(0.8)
        }
        pause(1)
        tap(["iconpack-save"], in: app, types: [.button])
        allowPhotos()
        pause(3)
        note("saved")
        XCUIDevice.shared.press(.home)
        pause(2)
    }

    /// Store › Home Screens: the page from its top, one filter, then the card of a ready Home Screen and its sheet.
    private func readyHome(_ name: String, filter: String, saves: Bool = false) {
        seed()
        note("home screen")
        openFromHome()
        openStorePage("screens")
        pause(2)
        note("the page of the ready Home Screens")
        pause(1.5)
        tapInRow(filter)
        pause(1)
        note("filtered")
        pause(1.5)
        // The card has no button: its name, just under the picture, tells where it is.
        let title = app.staticTexts[name].firstMatch
        var last: CGFloat?
        for _ in 0..<36 {
            let full = max(app.frame.height, 1)
            var move: CGFloat = 0.3
            if title.exists {
                let middle = title.frame.midY
                if let last, abs(middle - last) < 2 { break }
                last = middle
                move = middle / full - 0.79
                if abs(move) < 0.012 { break }
                move = min(max(move, -0.3), 0.3)
                if abs(move) < 0.05 { move += move > 0 ? 0.012 : -0.012 }
            }
            let start: CGFloat = move > 0 ? 0.75 : 0.35
            point(app, 0.985, start).press(forDuration: 0.05, thenDragTo: point(app, 0.985, start - move), withVelocity: .slow, thenHoldForDuration: 0.3)
            pause(0.5)
        }
        guard title.exists else {
            missing(name, in: app)
            return
        }
        pause(2)
        note("\(name) is at \(title.frame)")
        // On the picture, left column, where the thumb of the ad lands.
        note("tap the card")
        point(app, 0.3, 0.575).tap()
        pause(4)
        note("the sheet")
        pause(2)
        if saves, let save = bring("Save to Photos", to: 0.585) {
            pause(1.5)
            note("tap Save to Photos")
            save.tap()
            allowPhotos()
            pause(4)
            note("saved")
        }
        XCUIDevice.shared.press(.home)
        pause(2)
    }

    // MARK: The Home Screen

    private func widget() {
        // The demo data come from the scene before: launching Ardane again right after it could fail.
        XCUIDevice.shared.press(.home)
        pause(1.5)
        XCUIDevice.shared.press(.home)
        pause(2)
        note("press and hold the Home Screen")
        point(springboard, 0.5, 0.72).press(forDuration: 1.8)
        pause(2.5)
        for _ in 0..<2 where find(["Add Widget"], in: springboard, types: [.button, .menuItem], timeout: 1) == nil {
            // iOS 27 draws a brush instead of the word « Edit »: the same place, whatever its label.
            if !tap(["Edit"], in: springboard, types: [.button, .menuItem], timeout: 2) { point(springboard, 0.11, 0.055).tap() }
            pause(2.5)
        }
        print(String(springboard.debugDescription.prefix(60_000)))
        tap(["Add Widget"], in: springboard, types: [.button, .menuItem])
        pause(3)
        let field = springboard.searchFields.firstMatch
        if field.waitForExistence(timeout: 4) {
            field.tap()
            field.typeText("Ardane")
            pause(2)
        }
        tap(["Ardane"], in: springboard, types: [.cell, .button, .staticText, .other])
        pause(3)
        tap(["Add Widget"], in: springboard, types: [.button])
        pause(3)
        note("the widget is on the Home Screen, still in edit mode")
        print(String(springboard.debugDescription.prefix(60_000)))
        pause(6)
        // A new small widget lands at the top left: first to the left of the fifth and sixth rows, then to the right, as in the ad.
        note("drag down")
        point(springboard, 0.27, 0.19).press(forDuration: 0.9, thenDragTo: point(springboard, 0.27, 0.64), withVelocity: .slow, thenHoldForDuration: 1)
        pause(2.5)
        note("drag to the right")
        point(springboard, 0.27, 0.64).press(forDuration: 0.9, thenDragTo: point(springboard, 0.73, 0.64), withVelocity: .slow, thenHoldForDuration: 1)
        pause(2.5)
        note("drag back to the left")
        point(springboard, 0.73, 0.64).press(forDuration: 0.9, thenDragTo: point(springboard, 0.27, 0.64), withVelocity: .slow, thenHoldForDuration: 1)
        pause(2.5)
        note("done")
        if !tap(["Done"], in: springboard, types: [.button], timeout: 2) { point(springboard, 0.89, 0.055).tap() }
        pause(4)
        note("press and hold the widget")
        point(springboard, 0.27, 0.64).press(forDuration: 1.2)
        pause(2.5)
        if tap(["Edit Widget"], in: springboard, types: [.button, .menuItem]) { pause(4) }
        XCUIDevice.shared.press(.home)
        pause(2)
    }

    // MARK: Apple's own steps (Photos, Shortcuts)

    /// The last photo (the wallpaper saved by the first scene) set as the wallpaper.
    private func photosSteps() {
        let photos = XCUIApplication(bundleIdentifier: "com.apple.mobileslideshow")
        photos.launchArguments = english
        photos.launch()
        // « What's New in Photos » comes up several seconds after the library.
        pause(6)
        tap(["Continue"], in: photos, types: [.button], timeout: 12, optional: true)
        pause(2.5)
        tap(["Not Now"], in: photos, types: [.button], timeout: 2, optional: true)
        let pictures = photos.images.matching(NSPredicate(format: "identifier == 'PXGGridLayout-Info'"))
        let count = pictures.count
        guard count > 0 else {
            missing("a photo", in: photos)
            return
        }
        let last = pictures.element(boundBy: count - 1)
        note("open the last photo of \(count) at \(last.frame)")
        last.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        pause(3)
        tap(["Share"], in: photos, types: [.button])
        pause(3)
        note("share sheet")
        point(photos, 0.5, 0.85).press(forDuration: 0.05, thenDragTo: point(photos, 0.5, 0.35), withVelocity: .default, thenHoldForDuration: 0.1)
        pause(1.5)
        if tap(["Use as Wallpaper"], in: photos) {
            pause(5)
            note("wallpaper editor")
            // The editor of the wallpaper may belong to Photos, to SpringBoard or to PosterBoard.
            let poster = XCUIApplication(bundleIdentifier: "com.apple.PosterBoard")
            for labels in [["Add", "Done"], ["Set as Wallpaper Pair"]] {
                if !tap(labels, in: photos, types: [.button], timeout: 3, optional: true),
                   !tap(labels, in: springboard, types: [.button], timeout: 2, optional: true) {
                    tap(labels, in: poster, types: [.button], timeout: 2)
                }
                pause(3)
            }
        }
        XCUIDevice.shared.press(.home)
        pause(2)
        note("home screen after the wallpaper")
        pause(2)
    }

    /// A tap in the middle of an element that is really on the screen; nothing otherwise, so that the scene goes on.
    private func press(_ element: XCUIElement, _ name: String, in root: XCUIApplication) -> Bool {
        guard element.waitForExistence(timeout: 5), root.frame.contains(element.frame), !element.frame.isEmpty else {
            missing(name, in: root)
            return false
        }
        note("tap \(name) at \(element.frame)")
        element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        return true
    }

    /// A shortcut that opens an app, then « Add to Home Screen ».
    private func shortcutSteps() {
        let shortcuts = XCUIApplication(bundleIdentifier: "com.apple.shortcuts")
        shortcuts.launchArguments = english
        shortcuts.launch()
        pause(4)
        tap(["Continue"], in: shortcuts, types: [.button], timeout: 8, optional: true)
        pause(2)
        tap(["Create Shortcut", "New Shortcut", "Add"], in: shortcuts, types: [.button])
        pause(4)
        // iOS 27 opens on « describe a shortcut »: « Edit » shows the actions.
        tap(["Edit"], in: shortcuts, types: [.button], timeout: 4, optional: true)
        pause(3)
        note("the editor")
        print(String(shortcuts.debugDescription.prefix(60_000)))
        fflush(stdout)
        let fields = shortcuts.searchFields.allElementsBoundByIndex.filter { shortcuts.frame.contains($0.frame) }
        if let field = fields.last, press(field, "search actions", in: shortcuts),
           shortcuts.keyboards.firstMatch.waitForExistence(timeout: 4) {
            pause(1)
            shortcuts.typeText("Open App")
            pause(3)
        }
        tap(["Open App"], in: shortcuts, types: [.cell, .button, .staticText], optional: true)
        pause(3)
        note("the shortcut")
        print(String(shortcuts.debugDescription.prefix(60_000)))
        fflush(stdout)
        // The name at the top opens the menu with « Add to Home Screen ».
        tap(["Open App", "New Shortcut"], in: shortcuts, types: [.button], optional: true)
        pause(2)
        if tap(["Add to Home Screen"], in: shortcuts, types: [.button, .menuItem, .cell, .staticText]) {
            pause(4)
            note("add to Home Screen")
            print(String(shortcuts.debugDescription.prefix(60_000)))
            fflush(stdout)
            pause(3)
        }
        XCUIDevice.shared.press(.home)
        pause(2)
    }
}

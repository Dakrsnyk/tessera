import XCTest

/// Opens the galleries that draw Ardane's control (« Scanner »), then prints the crash reports of the widget extension.
/// Written on 2027-01-02 after « Critical process ArdaneWidgets crashed in closure #1 in ScanFoodControl.body.getter ».
/// Played by RealPhoneScenes when UITests/CapturePlan.swift names « iphone-controls » or « iphone-crash-reports ».
final class ControlGalleryScene {
    private let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

    func play(_ name: String) {
        if name == "iphone-crash-reports" { printReports() } else { controlCenter() }
    }

    private func note(_ text: String) {
        print(String(format: "SCENE %.2f ", Date().timeIntervalSince1970) + text)
        fflush(stdout)
    }

    private func pause(_ seconds: TimeInterval) {
        Thread.sleep(forTimeInterval: seconds)
    }

    private func point(_ x: CGFloat, _ y: CGFloat) -> XCUICoordinate {
        springboard.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y))
    }

    /// Control Center, its editing mode, then « Add a Control » and a search for Ardane.
    private func controlCenter() {
        let app = XCUIApplication()
        app.launch()
        pause(6)
        XCUIDevice.shared.press(.home)
        pause(2)
        point(0.9, 0.005).press(forDuration: 0.1, thenDragTo: point(0.9, 0.6))
        pause(2)
        note("control center")
        point(0.5, 0.9).press(forDuration: 2)
        pause(2)
        let add = springboard.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Add a Control' OR label CONTAINS[c] 'Ajouter une commande' OR label CONTAINS[c] 'Ajouter un contrôle'")).firstMatch
        if add.waitForExistence(timeout: 5) {
            add.tap()
            pause(4)
            note("control gallery")
            let search = springboard.searchFields.firstMatch
            if search.waitForExistence(timeout: 4) {
                search.tap()
                pause(1)
                search.typeText("Ardane")
                pause(8)
            }
            let found = springboard.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] 'Scanner' OR label CONTAINS[c] 'Scan'")).firstMatch.exists
            note("Ardane's control shown: \(found)")
        } else {
            note("MISSING Add a Control")
        }
        print(String(springboard.debugDescription.prefix(40_000)))
        fflush(stdout)
        XCUIDevice.shared.press(.home)
        pause(2)
        XCUIDevice.shared.press(.home)
        pause(2)
    }

    /// The Mac writes the crash reports of simulated processes in its own library, readable from the simulator.
    private func printReports() {
        pause(15)
        let home = ProcessInfo.processInfo.environment["SIMULATOR_HOST_HOME"] ?? "/Users/runner"
        let folder = URL(fileURLWithPath: home).appendingPathComponent("Library/Logs/DiagnosticReports")
        do {
            let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent.contains("Ardane") }
                .sorted { $0.lastPathComponent < $1.lastPathComponent }
            note("crash reports: \(files.count)")
            for file in files.prefix(4) {
                note("REPORT \(file.lastPathComponent)")
                print(try String(contentsOf: file, encoding: .utf8))
                note("END REPORT")
            }
        } catch {
            note("crash reports unreadable: \(error)")
        }
    }
}

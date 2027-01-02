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

    /// Control Center, « Add a Control » and a search for Ardane, again and again for four minutes, each time with a new
    /// process of the widget extension.
    private func controlCenter() {
        let app = XCUIApplication()
        app.launch()
        pause(5)
        let end = Date().addingTimeInterval(240)
        var shown = 0
        var rounds = 0
        while Date() < end {
            rounds += 1
            XCUIDevice.shared.press(.home)
            pause(1)
            XCUIDevice.shared.press(.home)
            pause(1)
            let stopped = stopExtension()
            point(0.9, 0.005).press(forDuration: 0.1, thenDragTo: point(0.9, 0.6))
            pause(1)
            point(0.5, 0.9).press(forDuration: 1.6)
            let add = springboard.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Add a Control'")).firstMatch
            guard add.waitForExistence(timeout: 4) else {
                note("round \(rounds): MISSING Add a Control")
                continue
            }
            add.tap()
            let search = springboard.searchFields.firstMatch
            guard search.waitForExistence(timeout: 4) else {
                note("round \(rounds): MISSING search")
                continue
            }
            search.tap()
            search.typeText("Ardane")
            let found = springboard.buttons["tessera.control.scan-food"].waitForExistence(timeout: 5)
            if found { shown += 1 }
            pause(1)
            note("round \(rounds): stopped \(stopped), shown \(found)")
        }
        note("rounds \(rounds), control shown \(shown)")
        XCUIDevice.shared.press(.home)
        pause(1)
        XCUIDevice.shared.press(.home)
        pause(1)
    }

    /// Ends the widget extension (a process of the Mac, like every simulated process), so iOS starts it again.
    private func stopExtension() -> Int {
        typealias List = @convention(c) (UnsafeMutableRawPointer?, Int32) -> Int32
        typealias Name = @convention(c) (Int32, UnsafeMutableRawPointer, UInt32) -> Int32
        let all = UnsafeMutableRawPointer(bitPattern: -2)
        guard let list = dlsym(all, "proc_listallpids"), let name = dlsym(all, "proc_name") else { return -1 }
        var pids = [Int32](repeating: 0, count: 8192)
        let count = unsafeBitCast(list, to: List.self)(&pids, Int32(pids.count * MemoryLayout<Int32>.size))
        var stopped = 0
        for pid in pids.prefix(Int(max(0, count))) where pid > 1 {
            var buffer = [CChar](repeating: 0, count: 256)
            guard unsafeBitCast(name, to: Name.self)(pid, &buffer, 256) > 0, String(cString: buffer) == "ArdaneWidgets" else { continue }
            if kill(pid, SIGKILL) == 0 { stopped += 1 }
        }
        return stopped
    }

    /// The Mac writes the crash reports of simulated processes in its own library, readable from the simulator.
    private func printReports() {
        pause(15)
        note("control built:\n" + ((try? String(contentsOfFile: "/tmp/ardane-control.txt", encoding: .utf8)) ?? "no trace"))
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

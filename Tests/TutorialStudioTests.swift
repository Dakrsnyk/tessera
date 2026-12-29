import XCTest
@testable import Ardane

/// The Studio in miniature of the tour comes before the person knows Premium: every look it can give must be free.
@MainActor
final class TutorialStudioTests: XCTestCase {
    func testEverythingTheTourTriesIsFree() throws {
        let start = TutorialStudioDemo.start
        XCTAssertEqual(TutorialStudioDemo.looks.count, 3)
        for hex in TutorialStudioDemo.colors {
            XCTAssertTrue(Palette.freeAccents.contains { $0.hex == hex }, "\(hex) is not a free color")
            XCTAssertTrue(TutorialStudioDemo.colored(start, hex).premiumFeatures.isEmpty)
        }
        for look in TutorialStudioDemo.looks {
            let styled = look.applied(to: start)
            XCTAssertEqual(styled.freeLook?.id, look.id)
            for hex in TutorialStudioDemo.colors {
                let colored = TutorialStudioDemo.colored(styled, hex)
                XCTAssertTrue(colored.premiumFeatures.isEmpty, "\(look.id) in \(hex) is Premium")
                XCTAssertEqual(colored.freeTint, hex)
            }
        }
    }
}

import XCTest
@testable import Ardane

/// Cardio exercises (tapis, vélo, Stairmaster…): duration and distance instead of sets × reps × load.
final class CardioTests: XCTestCase {
    func testDetectsCardioByName() {
        XCTAssertEqual(CardioKind.detect(name: "Tapis de course"), .run)
        XCTAssertEqual(CardioKind.detect(name: "Treadmill"), .run)
        XCTAssertEqual(CardioKind.detect(name: "Vélo"), .cycle)
        XCTAssertEqual(CardioKind.detect(name: "Stairmaster"), .stairs)
        XCTAssertEqual(CardioKind.detect(name: "Rameur"), .rowing)
        XCTAssertEqual(CardioKind.detect(name: "Vélo elliptique"), .elliptical)
        XCTAssertNil(CardioKind.detect(name: "Développé couché"), "« velo » inside « développé » is not a bike")
        XCTAssertNil(CardioKind.detect(name: "Rowing barre"))
        XCTAssertEqual(CardioKind.detect(name: "x", exerciseID: "treadmill"), .run)
    }

    func testOldTemplateAndSetStillDecode() throws {
        let old = #"{"name":"Squat","sets":3,"reps":8,"weight":80}"#.data(using: .utf8)!
        let template = try JSONDecoder().decode(ExerciseTemplate.self, from: old)
        XCTAssertFalse(template.isCardio)
        XCTAssertEqual(template.reps, 8)
        let oldSet = try JSONDecoder().decode(SetLog.self, from: #"{"id":"11111111-1111-1111-1111-111111111111","exercise":"Squat","reps":8,"weight":80,"date":0}"#.data(using: .utf8)!)
        XCTAssertNil(oldSet.cardio)
    }

    func testCardioSetHasNoVolumeAndKeepsItsFigures() {
        let plan = CardioEntry(minutes: 30, km: 5)
        let template = ExerciseTemplate(name: "Tapis de course", sets: 1, reps: 0, weight: 0, cardioPlan: plan)
        XCTAssertTrue(template.isCardio)
        var session = WorkoutSession(routineName: "Cardio", exercises: [template], start: Date())
        _ = session.completeSet(at: Date())
        XCTAssertEqual(session.sets.first?.cardio?.km, 5)
        XCTAssertEqual(session.volume, 0)
        let back = try? JSONDecoder().decode(WorkoutSession.self, from: JSONEncoder().encode(session))
        XCTAssertEqual(back?.sets.first?.cardio?.minutes, 30)
    }

    func testPaceAndSpeed() {
        let entry = CardioEntry(minutes: 30, km: 5)
        XCTAssertEqual(entry.speedKmh ?? 0, 10, accuracy: 0.001)
        XCTAssertEqual(entry.paceMinPerKm ?? 0, 6, accuracy: 0.001)
        XCTAssertNil(CardioEntry(minutes: 30).speedKmh)
        XCTAssertNil(CardioEntry(km: 5).paceMinPerKm)
    }
}

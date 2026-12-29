import JustLiftKit
import Testing
@testable import JustLiftUI

@Suite("AC-5 AC-9 User-facing messages")
struct WorkoutErrorMessageTests {
    @Test("AC-5 validation messages match the UX copy")
    func validationCopy() {
        #expect(WorkoutError.invalidWeight.message == "Enter a weight from 0 to 999.9 kg.")
        #expect(WorkoutError.invalidReps.message == "Enter reps from 1 to 99.")
    }

    @Test("AC-9 finish hint matches the UX copy")
    func finishHint() {
        #expect(WorkoutError.noCompletedSets.message == "Log at least one set to finish.")
    }

    @Test("Equipment titles are non-empty")
    func equipmentTitles() {
        #expect(Equipment.allCases.allSatisfy { !$0.title.isEmpty })
    }
}

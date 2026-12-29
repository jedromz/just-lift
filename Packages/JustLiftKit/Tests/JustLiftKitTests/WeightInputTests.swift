import Foundation
import Testing
@testable import JustLiftKit

@Suite("AC-5 AC-16 Weight and reps input")
struct WeightInputTests {
    private let english = Locale(identifier: "en_US_POSIX")
    private let german = Locale(identifier: "de_DE")

    @Test("AC-5 parses both decimal separators")
    func decimalSeparators() {
        #expect(WeightInput.parse("82.5", locale: english) == 82.5)
        #expect(WeightInput.parse("82,5", locale: english) == 82.5)
        #expect(WeightInput.parse("82,5", locale: german) == 82.5)
        #expect(WeightInput.parse("82.5", locale: german) == 82.5)
    }

    @Test("AC-5 parses integers, partial decimals and whitespace")
    func lenientForms() {
        #expect(WeightInput.parse("100", locale: english) == 100)
        #expect(WeightInput.parse(" 60 ", locale: english) == 60)
        #expect(WeightInput.parse("60.", locale: english) == 60)
        #expect(WeightInput.parse(".5", locale: english) == 0.5)
        #expect(WeightInput.parse("0", locale: english) == 0)
        #expect(WeightInput.parse("-2.5", locale: english) == -2.5)
    }

    @Test("AC-5 rejects empty and malformed weight text", arguments: ["", " ", ".", "abc", "1.2.3", "1,2.3", "12a", "--1", "1e3", "+5"])
    func malformedWeight(text: String) {
        #expect(WeightInput.parse(text, locale: english) == nil)
    }

    @Test("AC-5 parses reps")
    func reps() {
        #expect(WeightInput.parseReps("5") == 5)
        #expect(WeightInput.parseReps(" 12 ") == 12)
        #expect(WeightInput.parseReps("0") == 0)
    }

    @Test("AC-5 rejects malformed reps", arguments: ["", "5.5", "-3", "ten", "99999999999999999999"])
    func malformedReps(text: String) {
        #expect(WeightInput.parseReps(text) == nil)
    }

    @Test("AC-5 validate returns parsed values")
    func validateValid() throws {
        let result = try WeightInput.validate(weightText: "82,5", repsText: "8", locale: english)
        #expect(result.weightKg == 82.5)
        #expect(result.reps == 8)
    }

    @Test("AC-6 validate accepts a bodyweight set")
    func validateBodyweight() throws {
        let result = try WeightInput.validate(weightText: "0", repsText: "10", locale: english)
        #expect(result.weightKg == 0)
    }

    @Test("AC-5 validate reports the offending field")
    func validateInvalid() {
        #expect(throws: WorkoutError.invalidWeight) { try WeightInput.validate(weightText: "", repsText: "5", locale: english) }
        #expect(throws: WorkoutError.invalidWeight) { try WeightInput.validate(weightText: "1000", repsText: "5", locale: english) }
        #expect(throws: WorkoutError.invalidWeight) { try WeightInput.validate(weightText: "-1", repsText: "", locale: english) }
        #expect(throws: WorkoutError.invalidReps) { try WeightInput.validate(weightText: "60", repsText: "", locale: english) }
        #expect(throws: WorkoutError.invalidReps) { try WeightInput.validate(weightText: "60", repsText: "100", locale: english) }
        #expect(throws: WorkoutError.invalidReps) { try WeightInput.validate(weightText: "60", repsText: "0", locale: english) }
    }

    @Test("AC-5 weight text round-trips with at most one decimal")
    func weightText() {
        #expect(WeightInput.text(forWeight: 100, locale: english) == "100")
        #expect(WeightInput.text(forWeight: 82.5, locale: english) == "82.5")
        #expect(WeightInput.text(forWeight: 82.5, locale: german) == "82,5")
        #expect(WeightInput.text(forWeight: 999.9, locale: english) == "999.9")
        #expect(WeightInput.parse(WeightInput.text(forWeight: 82.5, locale: german), locale: german) == 82.5)
    }
}

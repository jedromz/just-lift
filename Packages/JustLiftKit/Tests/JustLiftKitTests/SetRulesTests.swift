import Foundation
import Testing
@testable import JustLiftKit

@Suite("AC-5 AC-6 AC-8 AC-14 Set rules")
struct SetRulesTests {
    @Test("AC-5 accepted weights", arguments: [0.0, 0.5, 2.5, 82.25, 100, 999.9])
    func acceptedWeight(weight: Double) throws {
        try SetRules.validate(weightKg: weight, reps: 5)
    }

    @Test("AC-5 rejected weights", arguments: [-0.1, -100, 1000, 999.95, .nan, .infinity, -.infinity])
    func rejectedWeight(weight: Double) {
        #expect(throws: WorkoutError.invalidWeight) { try SetRules.validate(weightKg: weight, reps: 5) }
    }

    @Test("AC-5 accepted reps", arguments: [1, 2, 50, 99])
    func acceptedReps(reps: Int) throws {
        try SetRules.validate(weightKg: 60, reps: reps)
    }

    @Test("AC-5 rejected reps", arguments: [0, -1, 100, 1000])
    func rejectedReps(reps: Int) {
        #expect(throws: WorkoutError.invalidReps) { try SetRules.validate(weightKg: 60, reps: reps) }
    }

    @Test("AC-5 weight is reported before reps")
    func weightFirst() {
        #expect(throws: WorkoutError.invalidWeight) { try SetRules.validate(weightKg: -1, reps: 0) }
        #expect(!SetRules.isValid(weightKg: -1, reps: 0))
        #expect(SetRules.isValid(weightKg: 0, reps: 1))
    }

    @Test("AC-8 volume is weight x reps")
    func volumeIsProduct() {
        #expect(volume(weightKg: 100, reps: 5) == 500)
        #expect(volume(weightKg: 82.5, reps: 3) == 247.5)
    }

    @Test("AC-6 bodyweight set has zero volume")
    func bodyweightVolume() {
        #expect(volume(weightKg: 0, reps: 10) == 0)
    }

    @Test("AC-14 Epley estimated 1RM rounded to 0.1 kg")
    func epley() {
        #expect(estimatedOneRepMax(weightKg: 100, reps: 5) == 116.7)
        #expect(estimatedOneRepMax(weightKg: 100, reps: 10) == 133.3)
        #expect(estimatedOneRepMax(weightKg: 60, reps: 3) == 66)
        #expect(estimatedOneRepMax(weightKg: 82.5, reps: 8) == 104.5)
    }

    @Test("AC-14 one rep equals the weight", arguments: [0.0, 82.5, 140, 999.9])
    func singleRep(weight: Double) {
        #expect(estimatedOneRepMax(weightKg: weight, reps: 1) == weight)
    }

    @Test("AC-14 bodyweight set has zero estimated 1RM")
    func bodyweightOneRepMax() {
        #expect(estimatedOneRepMax(weightKg: 0, reps: 12) == 0)
    }
}

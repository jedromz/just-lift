import Foundation
import Testing
@testable import JustLiftKit

@Suite("AC-4 to AC-9 Active workout")
struct ActiveWorkoutTests {
    private func workout(with exercises: Exercise...) -> ActiveWorkout {
        var workout = ActiveWorkout(startedAt: Fixtures.start)
        exercises.forEach { workout.addExercise($0) }
        return workout
    }

    // MARK: AC-4

    @Test("AC-4 adding an exercise appends it")
    func addExercise() {
        var workout = ActiveWorkout(startedAt: Fixtures.start)
        let addedSquat = workout.addExercise(Fixtures.squat)
        let addedBench = workout.addExercise(Fixtures.bench)
        #expect(addedSquat)
        #expect(addedBench)
        #expect(workout.exercises.map(\.id) == ["squat", "bench-press"])
        #expect(workout.exercises.allSatisfy { $0.sets.isEmpty })
    }

    @Test("AC-4 adding an exercise already present does not duplicate it")
    func addDuplicate() throws {
        var workout = workout(with: Fixtures.squat, Fixtures.bench)
        try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        let before = workout
        let added = workout.addExercise(Fixtures.squat)
        #expect(!added)
        #expect(workout == before)
        #expect(workout.exercises.map(\.id) == ["squat", "bench-press"])
    }

    @Test("Removing an exercise drops it and its sets")
    func removeExercise() throws {
        var workout = workout(with: Fixtures.squat, Fixtures.bench)
        try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        workout.removeExercise(id: "squat")
        #expect(workout.exercises.map(\.id) == ["bench-press"])
        #expect(workout.completedSetCount == 0)
    }

    // MARK: AC-5

    @Test("AC-5 logged sets are appended in order with 1-based numbers")
    func logSetNumbers() throws {
        var workout = workout(with: Fixtures.squat)
        let first = try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        try workout.logSet(exerciseID: "squat", weightKg: 102.5, reps: 4)
        try workout.logSet(exerciseID: "squat", weightKg: 105, reps: 3)
        let sets = try #require(workout.exercise(id: "squat")).sets
        #expect(first.number == 1)
        #expect(sets.map(\.number) == [1, 2, 3])
        #expect(sets.map(\.weightKg) == [100, 102.5, 105])
        #expect(sets.map(\.reps) == [5, 4, 3])
    }

    @Test("AC-5 set numbering is per exercise")
    func numberingPerExercise() throws {
        var workout = workout(with: Fixtures.squat, Fixtures.bench)
        try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        let benchSet = try workout.logSet(exerciseID: "bench-press", weightKg: 80, reps: 5)
        #expect(benchSet.number == 1)
    }

    @Test(
        "AC-5 invalid sets are rejected with no change to the workout",
        arguments: [(-0.1, 5), (1000, 5), (Double.nan, 5), (Double.infinity, 5), (60, 0), (60, 100)]
    )
    func rejectedSetLeavesWorkoutUnchanged(weight: Double, reps: Int) throws {
        var workout = workout(with: Fixtures.squat)
        try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        let before = workout
        #expect(throws: WorkoutError.self) { try workout.logSet(exerciseID: "squat", weightKg: weight, reps: reps) }
        #expect(workout == before)
    }

    @Test("AC-5 boundary sets are accepted", arguments: [(0.0, 1), (0.5, 99), (999.9, 1)])
    func boundarySets(weight: Double, reps: Int) throws {
        var workout = workout(with: Fixtures.squat)
        try workout.logSet(exerciseID: "squat", weightKg: weight, reps: reps)
        #expect(workout.completedSetCount == 1)
    }

    @Test("AC-5 logging for an exercise not in the workout is rejected")
    func unknownExercise() {
        var workout = workout(with: Fixtures.squat)
        let before = workout
        #expect(throws: WorkoutError.unknownExercise) { try workout.logSet(exerciseID: "bench-press", weightKg: 60, reps: 5) }
        #expect(workout == before)
    }

    // MARK: AC-6

    @Test("AC-6 a weight of 0 is accepted as a completed bodyweight set with zero volume")
    func bodyweightSet() throws {
        var workout = workout(with: Fixtures.pullUp)
        let set = try workout.logSet(exerciseID: "pull-up", weightKg: 0, reps: 10)
        #expect(set.volume == 0)
        #expect(workout.completedSetCount == 1)
        #expect(workout.totalVolume == 0)
        #expect(workout.canComplete)
    }

    // MARK: AC-7

    @Test("AC-7 a valid edit updates the set and keeps its number")
    func validEdit() throws {
        var workout = workout(with: Fixtures.squat)
        try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        let second = try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        try workout.editSet(exerciseID: "squat", setID: second.id, weightKg: 102.5, reps: 3)
        let edited = try #require(workout.exercise(id: "squat")?.sets.last)
        #expect(edited.id == second.id)
        #expect(edited.number == 2)
        #expect(edited.weightKg == 102.5)
        #expect(edited.reps == 3)
    }

    @Test("AC-7 an invalid edit throws and leaves the set unchanged", arguments: [(-1.0, 5), (1000, 5), (100, 0), (100, 100)])
    func invalidEdit(weight: Double, reps: Int) throws {
        var workout = workout(with: Fixtures.squat)
        let set = try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        let before = workout
        #expect(throws: WorkoutError.self) {
            try workout.editSet(exerciseID: "squat", setID: set.id, weightKg: weight, reps: reps)
        }
        #expect(workout == before)
    }

    @Test("AC-7 editing an unknown set is rejected")
    func editUnknownSet() {
        var workout = workout(with: Fixtures.squat)
        #expect(throws: WorkoutError.unknownSet) {
            try workout.editSet(exerciseID: "squat", setID: UUID(), weightKg: 100, reps: 5)
        }
    }

    @Test("AC-7 deleting a middle set renumbers the remaining sets consecutively")
    func deleteRenumbers() throws {
        var workout = workout(with: Fixtures.squat)
        let first = try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        let second = try workout.logSet(exerciseID: "squat", weightKg: 105, reps: 4)
        let third = try workout.logSet(exerciseID: "squat", weightKg: 110, reps: 3)
        try workout.deleteSet(exerciseID: "squat", setID: second.id)
        let sets = try #require(workout.exercise(id: "squat")).sets
        #expect(sets.map(\.id) == [first.id, third.id])
        #expect(sets.map(\.number) == [1, 2])
        #expect(sets.map(\.weightKg) == [100, 110])
    }

    @Test("AC-7 after a deletion the next logged set continues the numbering")
    func logAfterDelete() throws {
        var workout = workout(with: Fixtures.squat)
        let first = try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        try workout.deleteSet(exerciseID: "squat", setID: first.id)
        let next = try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        #expect(next.number == 2)
    }

    @Test("AC-7 deleting an unknown set is rejected without change")
    func deleteUnknownSet() throws {
        var workout = workout(with: Fixtures.squat)
        try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        let before = workout
        #expect(throws: WorkoutError.unknownSet) { try workout.deleteSet(exerciseID: "squat", setID: UUID()) }
        #expect(workout == before)
    }

    // MARK: AC-8

    @Test("AC-8 every logged set counts as completed and totals sum the set volumes")
    func totals() throws {
        var workout = workout(with: Fixtures.squat, Fixtures.bench)
        let set = try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 3)
        try workout.logSet(exerciseID: "bench-press", weightKg: 82.5, reps: 2)
        #expect(set.volume == 500)
        #expect(workout.completedSetCount == 3)
        #expect(workout.totalVolume == 965)  // 500 + 300 + 165
        #expect(workout.exercise(id: "squat")?.volume == 800)
    }

    // MARK: AC-9

    @Test("AC-9 a workout without sets cannot be completed")
    func cannotCompleteEmpty() {
        #expect(!ActiveWorkout(startedAt: Fixtures.start).canComplete)
        #expect(!workout(with: Fixtures.squat, Fixtures.bench).canComplete)
    }

    @Test("AC-9 deleting the only set makes the workout incomplete again")
    func deleteOnlySet() throws {
        var workout = workout(with: Fixtures.squat)
        let set = try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        #expect(workout.canComplete)
        try workout.deleteSet(exerciseID: "squat", setID: set.id)
        #expect(!workout.canComplete)
    }
}

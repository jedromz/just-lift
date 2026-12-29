import Foundation
import Testing
@testable import JustLiftKit

@Suite("AC-9 AC-11 Workout completion")
struct WorkoutCompletionTests {
    @Test("AC-9 completing without sets throws noCompletedSets")
    func refusesWithoutSets() {
        var workout = ActiveWorkout(startedAt: Fixtures.start)
        workout.addExercise(Fixtures.squat)
        #expect(throws: WorkoutError.noCompletedSets) { try workout.completed(at: Fixtures.date(minutes: 30)) }
    }

    @Test("AC-11 completion records end time, duration and total volume")
    func completion() throws {
        var workout = ActiveWorkout(startedAt: Fixtures.start)
        workout.addExercise(Fixtures.squat)
        workout.addExercise(Fixtures.bench)
        try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        try workout.logSet(exerciseID: "squat", weightKg: 110, reps: 3)
        try workout.logSet(exerciseID: "bench-press", weightKg: 80, reps: 8)
        let end = Fixtures.date(minutes: 52)
        let id = UUID()

        let snapshot = try workout.completed(at: end, id: id)

        #expect(snapshot.id == id)
        #expect(snapshot.startedAt == Fixtures.start)
        #expect(snapshot.endedAt == end)
        #expect(snapshot.duration == 52 * 60)
        #expect(snapshot.totalVolume == 1470)  // 500 + 330 + 640
        #expect(snapshot.totalVolume == workout.totalVolume)
        #expect(snapshot.exerciseCount == 2)
        #expect(snapshot.setCount == 3)
        #expect(snapshot.exercises[0].exerciseName == "Squat")
        #expect(snapshot.exercises[0].sets == [
            SetSnapshot(number: 1, weightKg: 100, reps: 5),
            SetSnapshot(number: 2, weightKg: 110, reps: 3),
        ])
    }

    @Test("AC-11 exercises with zero sets are dropped, order is preserved")
    func dropsEmptyExercises() throws {
        var workout = ActiveWorkout(startedAt: Fixtures.start)
        workout.addExercise(Fixtures.squat)
        workout.addExercise(Fixtures.bench)
        workout.addExercise(Fixtures.pullUp)
        try workout.logSet(exerciseID: "pull-up", weightKg: 0, reps: 8)
        try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)

        let snapshot = try workout.completed(at: Fixtures.date(minutes: 10))

        #expect(snapshot.exercises.map(\.exerciseID) == ["squat", "pull-up"])
    }

    @Test("AC-11 end time never precedes start time")
    func clockSkew() throws {
        var workout = ActiveWorkout(startedAt: Fixtures.start)
        workout.addExercise(Fixtures.squat)
        try workout.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        let snapshot = try workout.completed(at: Fixtures.date(minutes: -5))
        #expect(snapshot.endedAt == Fixtures.start)
        #expect(snapshot.duration == 0)
    }
}

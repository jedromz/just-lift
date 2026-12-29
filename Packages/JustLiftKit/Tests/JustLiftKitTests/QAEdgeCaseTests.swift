import Foundation
import Testing
@testable import JustLiftKit

@MainActor
@Suite("QA edge cases AC-5 AC-11 AC-13 AC-14 AC-15")
struct QAEdgeCaseTests {
    @Test("AC-14 Epley at the upper bounds and at rounding boundaries")
    func epleyBounds() {
        #expect(estimatedOneRepMax(weightKg: 999.9, reps: 99) == 4299.6)  // 999.9 * 4.3
        #expect(estimatedOneRepMax(weightKg: 999.9, reps: 2) == 1066.6)  // 999.9 * 1.0666..
        #expect(estimatedOneRepMax(weightKg: 0.5, reps: 99) == 2.2)  // 2.15 -> 2.2 (nearest 0.1)
        #expect(estimatedOneRepMax(weightKg: 20, reps: 2) == 21.3)  // 21.333
    }

    @Test("AC-14 progress is independent of input order and best weight/1RM may come from different sets")
    func progressUnsortedInput() throws {
        let later = Fixtures.snapshot(startedAt: Fixtures.date(minutes: 1000), exercises: [
            Fixtures.exercise(Fixtures.squat, [(120, 1)]),
        ])
        let earlier = Fixtures.snapshot(startedAt: Fixtures.date(minutes: 0), exercises: [
            Fixtures.exercise(Fixtures.squat, [(100, 10), (110, 3)]),
        ])
        let summary = try #require(ProgressCalculator.summary([later, earlier]))
        let squat = try #require(summary.exercises.first)
        #expect(squat.trend.map(\.date) == [earlier.endedAt, later.endedAt])
        #expect(squat.trend.map(\.estimatedOneRepMaxKg) == [133.3, 120])
        #expect(squat.bestWeightKg == 120)
        #expect(squat.bestEstimatedOneRepMaxKg == 133.3)
        #expect(summary.workoutCount == 2)
    }

    @Test("AC-11 AC-13 AC-14 edit, delete, complete, persist, then history and progress agree")
    func endToEnd() throws {
        let container = try WorkoutStore.makeContainer(inMemory: true)
        let store = WorkoutStore(context: container.mainContext)
        let clock = TestClock()
        let session = WorkoutSession(store: store, now: { clock.now })

        try session.start()
        try session.addExercise(Fixtures.squat)
        try session.addExercise(Fixtures.bench)  // stays empty, must be dropped
        let first = try session.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        try session.logSet(exerciseID: "squat", weightKg: 90, reps: 5)
        let third = try session.logSet(exerciseID: "squat", weightKg: 80, reps: 5)
        try session.editSet(exerciseID: "squat", setID: third.id, weightKg: 85, reps: 6)
        try session.deleteSet(exerciseID: "squat", setID: first.id)
        clock.advance(minutes: 45)
        let snapshot = try session.complete()

        #expect(session.active == nil)
        #expect(snapshot.duration == 45 * 60)
        #expect(snapshot.exercises.map(\.exerciseID) == ["squat"])
        #expect(snapshot.exercises[0].sets.map(\.number) == [1, 2])
        #expect(snapshot.totalVolume == 960.0)

        let history = try store.completedWorkouts()
        #expect(history == [snapshot])
        let summary = try #require(ProgressCalculator.summary(history))
        #expect(summary.lifetimeVolumeKg == snapshot.totalVolume)
        #expect(summary.exercises.map(\.id) == ["squat"])
        #expect(summary.exercises[0].bestWeightKg == 90)
    }

    @Test("AC-10 AC-9 refused completion and discard persist nothing")
    func nothingPersisted() throws {
        let container = try WorkoutStore.makeContainer(inMemory: true)
        let store = WorkoutStore(context: container.mainContext)
        let session = WorkoutSession(store: store)
        try session.start()
        try session.addExercise(Fixtures.squat)
        #expect(throws: WorkoutError.noCompletedSets) { try session.complete() }
        try session.logSet(exerciseID: "squat", weightKg: 50, reps: 5)
        session.discard()
        #expect(try store.completedWorkouts().isEmpty)
        #expect(ProgressCalculator.summary(try store.completedWorkouts()) == nil)
    }

    @Test("AC-11 zero-duration workout and bodyweight-only workout complete")
    func zeroDurationBodyweight() throws {
        var workout = ActiveWorkout(startedAt: Fixtures.start)
        workout.addExercise(Fixtures.pullUp)
        try workout.logSet(exerciseID: "pull-up", weightKg: 0, reps: 8)
        let snapshot = try workout.completed(at: Fixtures.start)
        #expect(snapshot.duration == 0)
        #expect(snapshot.totalVolume == 0)
        #expect(snapshot.setCount == 1)
    }

    @Test("AC-13 equal end times keep both workouts in history")
    func equalEndTimes() throws {
        let container = try WorkoutStore.makeContainer(inMemory: true)
        let store = WorkoutStore(context: container.mainContext)
        let a = Fixtures.snapshot(exercises: [Fixtures.exercise(Fixtures.squat, [(100, 5)])])
        let b = Fixtures.snapshot(exercises: [Fixtures.exercise(Fixtures.bench, [(60, 5)])])
        try store.save(a)
        try store.save(b)
        #expect(Set(try store.completedWorkouts().map(\.id)) == [a.id, b.id])
    }
}

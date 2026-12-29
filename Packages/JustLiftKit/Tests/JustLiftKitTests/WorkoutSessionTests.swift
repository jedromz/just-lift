import Foundation
import SwiftData
import Testing
@testable import JustLiftKit

@MainActor
@Suite("AC-3 AC-9 AC-10 AC-11 Workout session")
struct WorkoutSessionTests {
    let container: ModelContainer
    let store: WorkoutStore
    let clock = TestClock()
    let session: WorkoutSession

    init() throws {
        container = try WorkoutStore.makeContainer(inMemory: true)
        store = WorkoutStore(context: container.mainContext)
        let clock = self.clock
        session = WorkoutSession(store: store, now: { clock.now })
    }

    @Test("AC-3 no workout is active initially")
    func initialState() {
        #expect(session.active == nil)
    }

    @Test("AC-3 starting creates an active workout with a start time and zero exercises")
    func start() throws {
        try session.start()
        let active = try #require(session.active)
        #expect(active.startedAt == Fixtures.start)
        #expect(active.exercises.isEmpty)
    }

    @Test("AC-3 only one active workout can exist at a time")
    func singleActiveWorkout() throws {
        try session.start()
        try session.addExercise(Fixtures.squat)
        let first = session.active
        clock.advance(minutes: 5)
        #expect(throws: WorkoutError.workoutAlreadyActive) { try session.start() }
        #expect(session.active == first)
    }

    @Test("AC-4 AC-5 session forwards exercise and set operations")
    func forwarding() throws {
        try session.start()
        #expect(try session.addExercise(Fixtures.squat))
        #expect(try !session.addExercise(Fixtures.squat))
        let set = try session.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        try session.editSet(exerciseID: "squat", setID: set.id, weightKg: 105, reps: 5)
        #expect(session.active?.exercise(id: "squat")?.sets.first?.weightKg == 105)
        #expect(throws: WorkoutError.invalidReps) { try session.logSet(exerciseID: "squat", weightKg: 100, reps: 0) }
        try session.deleteSet(exerciseID: "squat", setID: set.id)
        #expect(session.active?.completedSetCount == 0)
        try session.removeExercise(id: "squat")
        #expect(session.active?.exercises.isEmpty == true)
    }

    @Test("Operations without an active workout are rejected")
    func noActiveWorkout() {
        #expect(throws: WorkoutError.noActiveWorkout) { try session.addExercise(Fixtures.squat) }
        #expect(throws: WorkoutError.noActiveWorkout) { try session.logSet(exerciseID: "squat", weightKg: 1, reps: 1) }
        #expect(throws: WorkoutError.noActiveWorkout) { try session.complete() }
    }

    @Test("AC-9 completing with zero sets is refused, nothing is saved and the workout stays active")
    func completeWithoutSets() throws {
        try session.start()
        try session.addExercise(Fixtures.squat)
        let before = session.active
        #expect(throws: WorkoutError.noCompletedSets) { try session.complete() }
        #expect(session.active == before)
        #expect(try store.completedWorkouts().isEmpty)
    }

    @Test("AC-10 discarding removes the workout, persists nothing and allows a new start")
    func discard() throws {
        try session.start()
        try session.addExercise(Fixtures.squat)
        try session.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        session.discard()
        #expect(session.active == nil)
        #expect(try store.completedWorkouts().isEmpty)
        try session.start()
        #expect(session.active?.exercises.isEmpty == true)
    }

    @Test("AC-11 completing persists the workout and clears the active state")
    func complete() throws {
        try session.start()
        try session.addExercise(Fixtures.squat)
        try session.addExercise(Fixtures.bench)
        try session.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        try session.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        clock.advance(minutes: 45)

        let snapshot = try session.complete()

        #expect(session.active == nil)
        #expect(snapshot.endedAt == Fixtures.date(minutes: 45))
        #expect(snapshot.duration == 45 * 60)
        #expect(snapshot.totalVolume == 1000)
        #expect(snapshot.exercises.map(\.exerciseID) == ["squat"])
        #expect(try store.completedWorkouts() == [snapshot])
    }
}

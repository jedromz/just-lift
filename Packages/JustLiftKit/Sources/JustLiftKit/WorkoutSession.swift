import Foundation
import Observation

/// The single owner of the in-progress workout, which lives in memory only (ADR-0003).
/// Completed workouts are handed to the `WorkoutStore`.
@MainActor
@Observable
public final class WorkoutSession {
    public private(set) var active: ActiveWorkout?

    @ObservationIgnored private let store: WorkoutStore
    @ObservationIgnored private let now: @Sendable () -> Date

    public init(store: WorkoutStore, now: @escaping @Sendable () -> Date = { Date() }) {
        self.store = store
        self.now = now
    }

    /// Starts a workout with no exercises; only one can be active at a time (AC-3).
    public func start() throws(WorkoutError) {
        guard active == nil else { throw .workoutAlreadyActive }
        active = ActiveWorkout(startedAt: now())
    }

    /// Adds an exercise; already present exercises are not duplicated (AC-4).
    @discardableResult
    public func addExercise(_ exercise: Exercise) throws(WorkoutError) -> Bool {
        guard var workout = active else { throw .noActiveWorkout }
        let added = workout.addExercise(exercise)
        active = workout
        return added
    }

    public func removeExercise(id: String) throws(WorkoutError) {
        guard var workout = active else { throw .noActiveWorkout }
        workout.removeExercise(id: id)
        active = workout
    }

    @discardableResult
    public func logSet(exerciseID: String, weightKg: Double, reps: Int) throws(WorkoutError) -> LoggedSet {
        guard var workout = active else { throw .noActiveWorkout }
        let set = try workout.logSet(exerciseID: exerciseID, weightKg: weightKg, reps: reps)
        active = workout
        return set
    }

    public func editSet(exerciseID: String, setID: UUID, weightKg: Double, reps: Int) throws(WorkoutError) {
        guard var workout = active else { throw .noActiveWorkout }
        try workout.editSet(exerciseID: exerciseID, setID: setID, weightKg: weightKg, reps: reps)
        active = workout
    }

    public func deleteSet(exerciseID: String, setID: UUID) throws(WorkoutError) {
        guard var workout = active else { throw .noActiveWorkout }
        try workout.deleteSet(exerciseID: exerciseID, setID: setID)
        active = workout
    }

    /// Drops the active workout without persisting anything (AC-10). Confirmation is the UI's job.
    public func discard() {
        active = nil
    }

    /// Completes and persists the active workout (AC-9, AC-11). If validation or saving fails the
    /// workout stays active, so nothing is lost.
    @discardableResult
    public func complete() throws -> WorkoutSnapshot {
        guard let workout = active else { throw WorkoutError.noActiveWorkout }
        let snapshot = try workout.completed(at: now())
        try store.save(snapshot)
        active = nil
        return snapshot
    }
}

import Foundation

extension ActiveWorkout {
    /// Completes the workout (AC-9, AC-11): refuses with `noCompletedSets` when no set was logged,
    /// drops exercises without sets and records the end time (never before the start time).
    public func completed(at end: Date, id: UUID = UUID()) throws(WorkoutError) -> WorkoutSnapshot {
        guard canComplete else { throw .noCompletedSets }
        let exercises = self.exercises
            .filter { !$0.sets.isEmpty }
            .map { exercise in
                ExerciseSnapshot(
                    exerciseID: exercise.exercise.id,
                    exerciseName: exercise.exercise.name,
                    sets: exercise.sets.map { SetSnapshot(number: $0.number, weightKg: $0.weightKg, reps: $0.reps) }
                )
            }
        return WorkoutSnapshot(id: id, startedAt: startedAt, endedAt: max(end, startedAt), exercises: exercises)
    }
}

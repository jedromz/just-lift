import Foundation

/// One point of an exercise trend: the best estimated 1RM within one workout.
public struct TrendPoint: Hashable, Sendable {
    public let date: Date
    public let estimatedOneRepMaxKg: Double

    public init(date: Date, estimatedOneRepMaxKg: Double) {
        self.date = date
        self.estimatedOneRepMaxKg = estimatedOneRepMaxKg
    }
}

/// Progress of one exercise across all completed workouts (AC-14).
public struct ExerciseProgress: Identifiable, Hashable, Sendable {
    /// The exercise id.
    public let id: String
    public let name: String
    public let bestWeightKg: Double
    public let bestEstimatedOneRepMaxKg: Double
    /// One point per workout, chronological.
    public let trend: [TrendPoint]
}

/// Overall progress (AC-14).
public struct ProgressSummary: Hashable, Sendable {
    public let workoutCount: Int
    public let lifetimeVolumeKg: Double
    /// Exercises with at least one logged set, alphabetical.
    public let exercises: [ExerciseProgress]
}

public enum ProgressCalculator {
    /// Aggregates completed workouts; `nil` when there are none so the UI shows an empty state
    /// without zero-value statistics (AC-15).
    public static func summary(_ workouts: [WorkoutSnapshot]) -> ProgressSummary? {
        guard !workouts.isEmpty else { return nil }
        let chronological = workouts.sorted { $0.endedAt < $1.endedAt }

        struct Accumulator {
            var name: String
            var bestWeight: Double
            var trend: [TrendPoint]
        }
        var byExercise: [String: Accumulator] = [:]

        for workout in chronological {
            for exercise in workout.exercises where !exercise.sets.isEmpty {
                let bestWeight = exercise.sets.map(\.weightKg).max() ?? 0
                let bestE1RM = exercise.sets.map(\.estimatedOneRepMax).max() ?? 0
                let point = TrendPoint(date: workout.endedAt, estimatedOneRepMaxKg: bestE1RM)
                if var accumulator = byExercise[exercise.exerciseID] {
                    accumulator.name = exercise.exerciseName  // most recent name wins
                    accumulator.bestWeight = max(accumulator.bestWeight, bestWeight)
                    accumulator.trend.append(point)
                    byExercise[exercise.exerciseID] = accumulator
                } else {
                    byExercise[exercise.exerciseID] = Accumulator(
                        name: exercise.exerciseName, bestWeight: bestWeight, trend: [point]
                    )
                }
            }
        }

        let exercises = byExercise
            .map { id, value in
                ExerciseProgress(
                    id: id,
                    name: value.name,
                    bestWeightKg: value.bestWeight,
                    bestEstimatedOneRepMaxKg: value.trend.map(\.estimatedOneRepMaxKg).max() ?? 0,
                    trend: value.trend
                )
            }
            .sorted {
                let order = $0.name.localizedStandardCompare($1.name)
                return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
            }

        return ProgressSummary(
            workoutCount: workouts.count,
            lifetimeVolumeKg: workouts.reduce(0) { $0 + $1.totalVolume },
            exercises: exercises
        )
    }
}

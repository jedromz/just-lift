import Foundation
import SwiftData

/// First persisted schema: completed workouts only (ADR-0003). The in-progress workout is never stored.
public enum SchemaV1: VersionedSchema {
    public static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

    public static var models: [any PersistentModel.Type] {
        [CompletedWorkout.self, CompletedExercise.self, CompletedSet.self]
    }

    @Model
    public final class CompletedWorkout {
        @Attribute(.unique) public var id: UUID
        public var startedAt: Date
        public var endedAt: Date
        /// Computed once at completion; completed workouts are immutable in this slice.
        public var totalVolumeKg: Double
        @Relationship(deleteRule: .cascade, inverse: \CompletedExercise.workout)
        public var exercises: [CompletedExercise] = []

        public init(id: UUID, startedAt: Date, endedAt: Date, totalVolumeKg: Double) {
            self.id = id
            self.startedAt = startedAt
            self.endedAt = endedAt
            self.totalVolumeKg = totalVolumeKg
        }
    }

    @Model
    public final class CompletedExercise {
        /// Position in the workout; SwiftData to-many relationships are unordered.
        public var order: Int
        public var exerciseID: String
        /// Name snapshot so history survives library renames.
        public var exerciseName: String
        public var workout: CompletedWorkout?
        @Relationship(deleteRule: .cascade, inverse: \CompletedSet.exercise)
        public var sets: [CompletedSet] = []

        public init(order: Int, exerciseID: String, exerciseName: String) {
            self.order = order
            self.exerciseID = exerciseID
            self.exerciseName = exerciseName
        }
    }

    @Model
    public final class CompletedSet {
        public var number: Int
        public var weightKg: Double
        public var reps: Int
        public var exercise: CompletedExercise?

        public init(number: Int, weightKg: Double, reps: Int) {
            self.number = number
            self.weightKg = weightKg
            self.reps = reps
        }
    }
}

public typealias CompletedWorkout = SchemaV1.CompletedWorkout
public typealias CompletedExercise = SchemaV1.CompletedExercise
public typealias CompletedSet = SchemaV1.CompletedSet

extension SchemaV1.CompletedWorkout {
    public var orderedExercises: [CompletedExercise] { exercises.sorted { $0.order < $1.order } }
    public var duration: TimeInterval { endedAt.timeIntervalSince(startedAt) }

    /// SwiftData-free value used by History and Progress.
    public var snapshot: WorkoutSnapshot {
        WorkoutSnapshot(
            id: id,
            startedAt: startedAt,
            endedAt: endedAt,
            exercises: orderedExercises.map { exercise in
                ExerciseSnapshot(
                    exerciseID: exercise.exerciseID,
                    exerciseName: exercise.exerciseName,
                    sets: exercise.orderedSets.map { SetSnapshot(number: $0.number, weightKg: $0.weightKg, reps: $0.reps) }
                )
            }
        )
    }

    /// History ordering: newest first by end time (AC-13). Shared by the History `@Query` and the store.
    public static var historyDescriptor: FetchDescriptor<CompletedWorkout> {
        FetchDescriptor<CompletedWorkout>(sortBy: [SortDescriptor(\.endedAt, order: .reverse)])
    }
}

extension SchemaV1.CompletedExercise {
    public var orderedSets: [CompletedSet] { sets.sorted { $0.number < $1.number } }
}

import Foundation

/// A logged set of a completed workout.
public struct SetSnapshot: Hashable, Sendable {
    public let number: Int
    public let weightKg: Double
    public let reps: Int

    public init(number: Int, weightKg: Double, reps: Int) {
        self.number = number
        self.weightKg = weightKg
        self.reps = reps
    }

    public var volume: Double { JustLiftKit.volume(weightKg: weightKg, reps: reps) }
    public var estimatedOneRepMax: Double { JustLiftKit.estimatedOneRepMax(weightKg: weightKg, reps: reps) }
}

/// An exercise of a completed workout. `exerciseName` is a snapshot so history survives library renames.
public struct ExerciseSnapshot: Hashable, Sendable, Identifiable {
    public let exerciseID: String
    public let exerciseName: String
    public let sets: [SetSnapshot]

    public init(exerciseID: String, exerciseName: String, sets: [SetSnapshot]) {
        self.exerciseID = exerciseID
        self.exerciseName = exerciseName
        self.sets = sets
    }

    public var id: String { exerciseID }
    public var volume: Double { sets.reduce(0) { $0 + $1.volume } }
}

/// Plain value representation of a completed workout: output of completion and input of the
/// history and progress calculations, independent of SwiftData.
public struct WorkoutSnapshot: Hashable, Sendable, Identifiable {
    public let id: UUID
    public let startedAt: Date
    public let endedAt: Date
    public let exercises: [ExerciseSnapshot]

    public init(id: UUID, startedAt: Date, endedAt: Date, exercises: [ExerciseSnapshot]) {
        self.id = id
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.exercises = exercises
    }

    /// end - start (AC-11).
    public var duration: TimeInterval { endedAt.timeIntervalSince(startedAt) }
    /// Sum of set volumes (AC-11).
    public var totalVolume: Double { exercises.reduce(0) { $0 + $1.volume } }
    public var exerciseCount: Int { exercises.count }
    public var setCount: Int { exercises.reduce(0) { $0 + $1.sets.count } }
}

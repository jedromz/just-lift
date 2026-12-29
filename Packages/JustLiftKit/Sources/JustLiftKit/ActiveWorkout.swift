import Foundation

/// A set logged in the active workout. It is completed the moment it is logged (AC-8).
public struct LoggedSet: Identifiable, Hashable, Sendable {
    public let id: UUID
    /// 1-based position within its exercise; kept consecutive after deletions (AC-7).
    public internal(set) var number: Int
    public internal(set) var weightKg: Double
    public internal(set) var reps: Int

    public init(id: UUID = UUID(), number: Int, weightKg: Double, reps: Int) {
        self.id = id
        self.number = number
        self.weightKg = weightKg
        self.reps = reps
    }

    /// weight x reps (AC-8); zero for bodyweight sets (AC-6).
    public var volume: Double { JustLiftKit.volume(weightKg: weightKg, reps: reps) }
}

/// An exercise of the active workout with its logged sets in order.
public struct ActiveExercise: Identifiable, Hashable, Sendable {
    public let exercise: Exercise
    public internal(set) var sets: [LoggedSet]

    public init(exercise: Exercise, sets: [LoggedSet] = []) {
        self.exercise = exercise
        self.sets = sets
    }

    public var id: String { exercise.id }
    public var lastSet: LoggedSet? { sets.last }
    public var volume: Double { sets.reduce(0) { $0 + $1.volume } }
}

/// Pure value model of the in-progress workout. Every mutating method validates before it
/// mutates, so a rejected operation leaves the value unchanged.
public struct ActiveWorkout: Hashable, Sendable {
    public let startedAt: Date
    public private(set) var exercises: [ActiveExercise]

    public init(startedAt: Date, exercises: [ActiveExercise] = []) {
        self.startedAt = startedAt
        self.exercises = exercises
    }

    // MARK: Queries

    public func exercise(id: String) -> ActiveExercise? {
        exercises.first { $0.id == id }
    }

    public func contains(exerciseID: String) -> Bool {
        exercise(id: exerciseID) != nil
    }

    /// Number of logged sets; every logged set is completed (AC-8).
    public var completedSetCount: Int { exercises.reduce(0) { $0 + $1.sets.count } }

    /// Sum of all set volumes (AC-8).
    public var totalVolume: Double { exercises.reduce(0) { $0 + $1.volume } }

    /// A workout can be completed only with at least one completed set (AC-9).
    public var canComplete: Bool { completedSetCount > 0 }

    // MARK: Mutations

    /// Adds the exercise at the end; adding one that is already present is a no-op (AC-4).
    /// - Returns: `true` if the exercise was added.
    @discardableResult
    public mutating func addExercise(_ exercise: Exercise) -> Bool {
        guard !contains(exerciseID: exercise.id) else { return false }
        exercises.append(ActiveExercise(exercise: exercise))
        return true
    }

    /// Removes the exercise and its sets; unknown ids are ignored.
    public mutating func removeExercise(id: String) {
        exercises.removeAll { $0.id == id }
    }

    /// Appends a validated set with the next 1-based number (AC-5, AC-6).
    @discardableResult
    public mutating func logSet(exerciseID: String, weightKg: Double, reps: Int) throws(WorkoutError) -> LoggedSet {
        let index = try exerciseIndex(exerciseID)
        try SetRules.validate(weightKg: weightKg, reps: reps)
        let set = LoggedSet(number: exercises[index].sets.count + 1, weightKg: weightKg, reps: reps)
        exercises[index].sets.append(set)
        return set
    }

    /// Edits a set with the same validation as logging (AC-7).
    public mutating func editSet(exerciseID: String, setID: UUID, weightKg: Double, reps: Int) throws(WorkoutError) {
        let index = try exerciseIndex(exerciseID)
        guard let setIndex = exercises[index].sets.firstIndex(where: { $0.id == setID }) else { throw .unknownSet }
        try SetRules.validate(weightKg: weightKg, reps: reps)
        exercises[index].sets[setIndex].weightKg = weightKg
        exercises[index].sets[setIndex].reps = reps
    }

    /// Deletes a set and renumbers the remaining sets of that exercise 1...n (AC-7).
    public mutating func deleteSet(exerciseID: String, setID: UUID) throws(WorkoutError) {
        let index = try exerciseIndex(exerciseID)
        guard let setIndex = exercises[index].sets.firstIndex(where: { $0.id == setID }) else { throw .unknownSet }
        exercises[index].sets.remove(at: setIndex)
        for position in exercises[index].sets.indices {
            exercises[index].sets[position].number = position + 1
        }
    }

    private func exerciseIndex(_ id: String) throws(WorkoutError) -> Int {
        guard let index = exercises.firstIndex(where: { $0.id == id }) else { throw .unknownExercise }
        return index
    }
}

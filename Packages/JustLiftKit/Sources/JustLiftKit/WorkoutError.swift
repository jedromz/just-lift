import Foundation

/// Typed errors of the workout domain, used by tests and mapped to UI messages.
public enum WorkoutError: Error, Equatable, Sendable {
    case invalidWeight
    case invalidReps
    case workoutAlreadyActive
    case noActiveWorkout
    case unknownExercise
    case unknownSet
    case noCompletedSets
}

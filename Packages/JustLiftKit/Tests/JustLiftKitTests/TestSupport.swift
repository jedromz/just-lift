import Foundation
@testable import JustLiftKit

enum Fixtures {
    static let squat = ExerciseLibrary.exercise(id: "squat")!
    static let bench = ExerciseLibrary.exercise(id: "bench-press")!
    static let pullUp = ExerciseLibrary.exercise(id: "pull-up")!

    static let start = Date(timeIntervalSinceReferenceDate: 800_000_000)

    static func date(minutes: Double, from base: Date = start) -> Date {
        base.addingTimeInterval(minutes * 60)
    }

    /// A completed workout with the given exercises; ended `minutes` after `start`.
    static func snapshot(
        id: UUID = UUID(),
        startedAt: Date = start,
        minutes: Double = 60,
        exercises: [ExerciseSnapshot]
    ) -> WorkoutSnapshot {
        WorkoutSnapshot(id: id, startedAt: startedAt, endedAt: date(minutes: minutes, from: startedAt), exercises: exercises)
    }

    static func exercise(_ exercise: Exercise, _ sets: [(Double, Int)]) -> ExerciseSnapshot {
        ExerciseSnapshot(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            sets: sets.enumerated().map { SetSnapshot(number: $0.offset + 1, weightKg: $0.element.0, reps: $0.element.1) }
        )
    }
}

/// Mutable clock for injecting `now` into `WorkoutSession`.
final class TestClock: @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date

    init(_ date: Date = Fixtures.start) { current = date }

    var now: Date {
        get { lock.withLock { current } }
        set { lock.withLock { current = newValue } }
    }

    func advance(minutes: Double) { now = now.addingTimeInterval(minutes * 60) }
}

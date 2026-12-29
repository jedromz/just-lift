import Foundation
import Testing
@testable import JustLiftKit

@Suite("AC-14 AC-15 Progress")
struct ProgressCalculatorTests {
    private let day: Double = 24 * 60

    @Test("AC-15 no completed workouts yields no summary")
    func empty() {
        #expect(ProgressCalculator.summary([]) == nil)
    }

    @Test("AC-14 overall workout count and lifetime volume")
    func overall() throws {
        let workouts = [
            Fixtures.snapshot(exercises: [Fixtures.exercise(Fixtures.squat, [(100, 5)])]),
            Fixtures.snapshot(startedAt: Fixtures.date(minutes: day), exercises: [
                Fixtures.exercise(Fixtures.squat, [(100, 5), (110, 3)]),
                Fixtures.exercise(Fixtures.pullUp, [(0, 10)]),
            ]),
        ]
        let summary = try #require(ProgressCalculator.summary(workouts))
        #expect(summary.workoutCount == 2)
        #expect(summary.lifetimeVolumeKg == 1330)  // 500 + 500 + 330
    }

    @Test("AC-14 best weight and best estimated 1RM per exercise")
    func bests() throws {
        let workouts = [
            Fixtures.snapshot(exercises: [Fixtures.exercise(Fixtures.squat, [(100, 5), (120, 1)])]),
            Fixtures.snapshot(startedAt: Fixtures.date(minutes: day), exercises: [
                Fixtures.exercise(Fixtures.squat, [(110, 3), (105, 5)]),
            ]),
        ]
        let squat = try #require(ProgressCalculator.summary(workouts)?.exercises.first)
        #expect(squat.id == "squat")
        #expect(squat.name == "Squat")
        #expect(squat.bestWeightKg == 120)
        // 100x5 = 116.7, 120x1 = 120, 110x3 = 121, 105x5 = 122.5
        #expect(squat.bestEstimatedOneRepMaxKg == 122.5)
    }

    @Test("AC-14 trend has one point per workout, chronological, best in workout")
    func trend() throws {
        let first = Fixtures.snapshot(exercises: [Fixtures.exercise(Fixtures.squat, [(100, 5), (90, 10)])])
        let second = Fixtures.snapshot(startedAt: Fixtures.date(minutes: day), exercises: [Fixtures.exercise(Fixtures.bench, [(80, 5)])])
        let third = Fixtures.snapshot(startedAt: Fixtures.date(minutes: 2 * day), exercises: [Fixtures.exercise(Fixtures.squat, [(120, 1)])])

        let squat = try #require(ProgressCalculator.summary([third, second, first])?.exercises.first { $0.id == "squat" })

        #expect(squat.trend == [
            TrendPoint(date: first.endedAt, estimatedOneRepMaxKg: 120),  // 90x10 = 120 beats 100x5 = 116.7
            TrendPoint(date: third.endedAt, estimatedOneRepMaxKg: 120),
        ])
    }

    @Test("AC-14 only exercises with logged sets appear, alphabetically")
    func exerciseSelection() throws {
        let workouts = [
            Fixtures.snapshot(exercises: [
                Fixtures.exercise(Fixtures.squat, [(100, 5)]),
                Fixtures.exercise(Fixtures.bench, []),
                Fixtures.exercise(Fixtures.pullUp, [(0, 8)]),
            ]),
            Fixtures.snapshot(startedAt: Fixtures.date(minutes: day), exercises: [
                Fixtures.exercise(ExerciseLibrary.exercise(id: "deadlift")!, [(140, 5)]),
            ]),
        ]
        let names = try #require(ProgressCalculator.summary(workouts)).exercises.map(\.name)
        #expect(names == ["Deadlift", "Pull-up", "Squat"])
    }

    @Test("AC-14 the most recent exercise name is shown")
    func latestName() throws {
        let old = Fixtures.snapshot(exercises: [ExerciseSnapshot(exerciseID: "squat", exerciseName: "Back Squat", sets: [SetSnapshot(number: 1, weightKg: 100, reps: 5)])])
        let new = Fixtures.snapshot(startedAt: Fixtures.date(minutes: day), exercises: [Fixtures.exercise(Fixtures.squat, [(100, 5)])])
        let exercises = try #require(ProgressCalculator.summary([new, old])).exercises
        #expect(exercises.map(\.name) == ["Squat"])
        #expect(exercises.first?.trend.count == 2)
    }

    @Test("AC-14 bodyweight-only exercise has zero best weight and zero estimated 1RM")
    func bodyweightOnly() throws {
        let workouts = [Fixtures.snapshot(exercises: [Fixtures.exercise(Fixtures.pullUp, [(0, 10)])])]
        let pullUp = try #require(ProgressCalculator.summary(workouts)?.exercises.first)
        #expect(pullUp.bestWeightKg == 0)
        #expect(pullUp.bestEstimatedOneRepMaxKg == 0)
        #expect(pullUp.trend.count == 1)
    }
}

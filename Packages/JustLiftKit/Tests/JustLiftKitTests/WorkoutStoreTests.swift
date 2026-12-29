import Foundation
import SwiftData
import Testing
@testable import JustLiftKit

@MainActor
@Suite("AC-11 AC-12 AC-13 Workout store")
struct WorkoutStoreTests {
    private func sample(minutesAfterStart offset: Double = 0, id: UUID = UUID()) -> WorkoutSnapshot {
        Fixtures.snapshot(
            id: id,
            startedAt: Fixtures.date(minutes: offset),
            minutes: 52,
            exercises: [
                Fixtures.exercise(Fixtures.squat, [(100, 5), (102.5, 5), (105, 3)]),
                Fixtures.exercise(Fixtures.bench, [(80, 8)]),
                Fixtures.exercise(Fixtures.pullUp, [(0, 10), (0, 8)]),
            ]
        )
    }

    @Test("AC-11 a saved workout is fetched back unchanged, with stored total volume")
    func roundTrip() throws {
        let container = try WorkoutStore.makeContainer(inMemory: true)
        let store = WorkoutStore(context: container.mainContext)
        let snapshot = sample()

        try store.save(snapshot)

        #expect(try store.completedWorkouts() == [snapshot])
        let record = try #require(try container.mainContext.fetch(FetchDescriptor<CompletedWorkout>()).first)
        #expect(record.totalVolumeKg == snapshot.totalVolume)
        #expect(record.totalVolumeKg == 1967.5)  // 500 + 512.5 + 315 + 640
        #expect(record.duration == 52 * 60)
        #expect(record.orderedExercises.map(\.exerciseName) == ["Squat", "Bench Press", "Pull-up"])
    }

    @Test("AC-12 completed workouts survive reopening the on-disk store")
    func persistsAcrossRelaunch() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("JustLiftKitTests-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("JustLift.store")
        let first = sample(minutesAfterStart: 0)
        let second = sample(minutesAfterStart: 24 * 60)

        do {
            let container = try WorkoutStore.makeContainer(url: url)
            let store = WorkoutStore(context: container.mainContext)
            try store.save(first)
            try store.save(second)
        }

        let reopened = try WorkoutStore.makeContainer(url: url)
        let fetched = try WorkoutStore(context: reopened.mainContext).completedWorkouts()
        #expect(fetched == [second, first])
    }

    @Test("AC-13 history is ordered newest first by end time")
    func historyOrdering() throws {
        let container = try WorkoutStore.makeContainer(inMemory: true)
        let store = WorkoutStore(context: container.mainContext)
        let oldest = sample(minutesAfterStart: 0)
        let newest = sample(minutesAfterStart: 3 * 24 * 60)
        let middle = sample(minutesAfterStart: 24 * 60)

        try store.save(middle)
        try store.save(oldest)
        try store.save(newest)

        let history = try store.completedWorkouts()
        #expect(history.map(\.id) == [newest.id, middle.id, oldest.id])
        let viaQueryDescriptor = try container.mainContext.fetch(CompletedWorkout.historyDescriptor)
        #expect(viaQueryDescriptor.map(\.id) == [newest.id, middle.id, oldest.id])
    }

    @Test("AC-13 detail lists exercises in workout order and sets in number order")
    func detailOrdering() throws {
        let container = try WorkoutStore.makeContainer(inMemory: true)
        let store = WorkoutStore(context: container.mainContext)
        try store.save(sample())

        let detail = try #require(try store.completedWorkouts().first)
        #expect(detail.exercises.map(\.exerciseID) == ["squat", "bench-press", "pull-up"])
        #expect(detail.exercises[0].sets.map(\.number) == [1, 2, 3])
        #expect(detail.exercises[0].sets.map(\.weightKg) == [100, 102.5, 105])
        #expect(detail.exerciseCount == 3)
    }

    @Test("AC-13 no completed workouts yields an empty history")
    func emptyHistory() throws {
        let container = try WorkoutStore.makeContainer(inMemory: true)
        #expect(try WorkoutStore(context: container.mainContext).completedWorkouts().isEmpty)
    }
}

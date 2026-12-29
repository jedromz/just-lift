import Foundation
import SwiftData

/// The only code that writes SwiftData. Uses the main context only.
@MainActor
public final class WorkoutStore {
    private let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
    }

    /// Persists a completed workout and saves explicitly (no reliance on autosave, AC-11/AC-12).
    /// On failure the pending insert is rolled back and the error is rethrown.
    public func save(_ snapshot: WorkoutSnapshot) throws {
        let workout = CompletedWorkout(
            id: snapshot.id,
            startedAt: snapshot.startedAt,
            endedAt: snapshot.endedAt,
            totalVolumeKg: snapshot.totalVolume
        )
        context.insert(workout)
        for (order, exercise) in snapshot.exercises.enumerated() {
            let completedExercise = CompletedExercise(
                order: order, exerciseID: exercise.exerciseID, exerciseName: exercise.exerciseName
            )
            workout.exercises.append(completedExercise)
            for set in exercise.sets {
                completedExercise.sets.append(CompletedSet(number: set.number, weightKg: set.weightKg, reps: set.reps))
            }
        }
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Completed workouts, newest first (AC-13).
    public func completedWorkouts() throws -> [WorkoutSnapshot] {
        try context.fetch(CompletedWorkout.historyDescriptor).map(\.snapshot)
    }

    /// Creates the app's container: versioned schema, migration plan, no CloudKit (offline-first).
    /// - Parameters:
    ///   - inMemory: an isolated in-memory store (tests, previews).
    ///   - url: an explicit on-disk store location (tests); default location otherwise.
    public static func makeContainer(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer {
        let schema = Schema(versionedSchema: SchemaV1.self)
        let configuration: ModelConfiguration
        if inMemory {
            configuration = ModelConfiguration(
                UUID().uuidString, schema: schema, isStoredInMemoryOnly: true, cloudKitDatabase: .none
            )
        } else if let url {
            configuration = ModelConfiguration(schema: schema, url: url, cloudKitDatabase: .none)
        } else {
            configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        }
        return try ModelContainer(for: schema, migrationPlan: JustLiftMigrationPlan.self, configurations: configuration)
    }
}

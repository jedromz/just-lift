#if DEBUG
import JustLiftKit
import SwiftData
import SwiftUI

/// Hosts a preview with an in-memory store, a session and optional sample history.
struct PreviewHost<Content: View>: View {
    @State private var container: ModelContainer
    @State private var session: WorkoutSession
    private let content: () -> Content

    init(sampleHistory: Bool, activeWorkout: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        let container: ModelContainer
        do {
            container = try WorkoutStore.makeContainer(inMemory: true)
        } catch {
            fatalError("Preview container: \(error)")
        }
        let store = WorkoutStore(context: container.mainContext)
        if sampleHistory { PreviewData.sampleWorkouts().forEach { try? store.save($0) } }
        let session = WorkoutSession(store: store)
        if activeWorkout { PreviewData.fillActiveWorkout(session) }
        _container = State(initialValue: container)
        _session = State(initialValue: session)
        self.content = content
    }

    var body: some View {
        content()
            .environment(session)
            .modelContainer(container)
            .tint(Theme.Colors.accent)
            .resolvesLayoutWidth()
    }
}

enum PreviewData {
    static func sampleWorkouts(now: Date = Date()) -> [WorkoutSnapshot] {
        let squat = ExerciseLibrary.exercise(id: "squat")!
        let bench = ExerciseLibrary.exercise(id: "bench-press")!
        let pullUp = ExerciseLibrary.exercise(id: "pull-up")!
        return (0..<6).map { index in
            let end = now.addingTimeInterval(Double(index - 6) * 3 * 86_400)
            let progression = Double(index) * 2.5
            return WorkoutSnapshot(
                id: UUID(),
                startedAt: end.addingTimeInterval(-52 * 60),
                endedAt: end,
                exercises: [
                    exercise(squat, [(100 + progression, 5), (100 + progression, 5), (105 + progression, 3)]),
                    exercise(bench, [(80 + progression, 5), (80 + progression, 5)]),
                    exercise(pullUp, [(0, 10), (0, 8)]),
                ]
            )
        }
    }

    @MainActor
    static func fillActiveWorkout(_ session: WorkoutSession) {
        try? session.start()
        _ = try? session.addExercise(ExerciseLibrary.exercise(id: "squat")!)
        _ = try? session.addExercise(ExerciseLibrary.exercise(id: "bench-press")!)
        _ = try? session.logSet(exerciseID: "squat", weightKg: 100, reps: 5)
        _ = try? session.logSet(exerciseID: "squat", weightKg: 102.5, reps: 5)
    }

    private static func exercise(_ exercise: Exercise, _ sets: [(Double, Int)]) -> ExerciseSnapshot {
        ExerciseSnapshot(
            exerciseID: exercise.id,
            exerciseName: exercise.name,
            sets: sets.enumerated().map { SetSnapshot(number: $0.offset + 1, weightKg: $0.element.0, reps: $0.element.1) }
        )
    }
}
#endif

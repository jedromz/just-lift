import Foundation

/// The predefined, read-only exercise library (AC-2). Users cannot add or edit exercises.
public enum ExerciseLibrary {
    public static let all: [Exercise] = [
        Exercise(id: "squat", name: "Squat", equipment: .barbell),
        Exercise(id: "bench-press", name: "Bench Press", equipment: .barbell),
        Exercise(id: "deadlift", name: "Deadlift", equipment: .barbell),
        Exercise(id: "overhead-press", name: "Overhead Press", equipment: .barbell),
        Exercise(id: "barbell-row", name: "Barbell Row", equipment: .barbell),
        Exercise(id: "romanian-deadlift", name: "Romanian Deadlift", equipment: .barbell),
        Exercise(id: "dumbbell-bench-press", name: "Dumbbell Bench Press", equipment: .dumbbell),
        Exercise(id: "dumbbell-curl", name: "Dumbbell Curl", equipment: .dumbbell),
        Exercise(id: "pull-up", name: "Pull-up", equipment: .bodyweight),
        Exercise(id: "push-up", name: "Push-up", equipment: .bodyweight),
    ]

    /// The library sorted alphabetically by name, as shown in the picker.
    public static var alphabetical: [Exercise] {
        all.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    public static func exercise(id: String) -> Exercise? {
        all.first { $0.id == id }
    }
}

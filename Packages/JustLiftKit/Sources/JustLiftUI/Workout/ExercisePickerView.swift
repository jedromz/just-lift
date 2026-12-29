import JustLiftKit
import SwiftUI

/// The fixed exercise library, alphabetical (AC-2). Exercises already in the workout show a
/// checkmark; choosing one selects it instead of adding a duplicate (AC-4).
struct ExercisePickerView: View {
    let workout: ActiveWorkout
    let layoutWidth: LayoutWidth
    let onSelect: (Exercise) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(ExerciseLibrary.alphabetical) { exercise in
                let isAdded = workout.contains(exerciseID: exercise.id)
                Button {
                    onSelect(exercise)
                } label: {
                    ExerciseRow(
                        name: exercise.name,
                        detail: isAdded ? "Already added" : exercise.equipment.title,
                        isChecked: isAdded
                    )
                }
                .buttonStyle(.plain)
            }
            .insetGroupedListStyle()
            .navigationTitle("Add Exercise")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
        .presentationDetents(layoutWidth == .compact ? [.medium, .large] : [.large])
        .presentationSizing(.form)
    }
}

extension Equipment {
    var title: String {
        switch self {
        case .barbell: "Barbell"
        case .dumbbell: "Dumbbell"
        case .bodyweight: "Bodyweight"
        }
    }
}

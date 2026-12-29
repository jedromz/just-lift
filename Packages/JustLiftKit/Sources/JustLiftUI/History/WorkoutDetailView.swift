import JustLiftKit
import SwiftUI

/// A completed workout: summary tiles, then every exercise with its sets in order (AC-13).
struct WorkoutDetailView: View {
    let workout: WorkoutSnapshot

    var body: some View {
        List {
            Section {
                StatTileRow {
                    StatTile(label: "Duration", value: DisplayFormat.duration(workout.duration))
                    StatTile(label: "Exercises", value: "\(workout.exerciseCount)")
                    StatTile(
                        label: "Volume",
                        value: DisplayFormat.volume(workout.totalVolume),
                        spokenValue: "\(DisplayFormat.number(workout.totalVolume)) kilograms"
                    )
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            ForEach(workout.exercises) { exercise in
                Section {
                    ForEach(exercise.sets, id: \.number) { set in
                        SetRow(number: set.number, weightKg: set.weightKg, reps: set.reps)
                    }
                } header: {
                    Text(exercise.exerciseName)
                        .font(Theme.Typography.title)
                        .foregroundStyle(.primary)
                        .textCase(nil)
                }
            }
        }
        .insetGroupedListStyle()
        .navigationTitle(workout.endedAt.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
        .inlineNavigationTitle()
    }
}

#if DEBUG
#Preview("Detail") {
    NavigationStack { WorkoutDetailView(workout: PreviewData.sampleWorkouts()[0]) }
}
#endif

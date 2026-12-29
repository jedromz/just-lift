import JustLiftKit
import SwiftData
import SwiftUI

/// Completed workouts, newest first by end time (AC-13). Split view when regular, stack when compact.
struct HistoryView: View {
    @Binding var selection: UUID?
    @Query(CompletedWorkout.historyDescriptor) private var workouts: [CompletedWorkout]
    @Environment(\.layoutWidth) private var layoutWidth

    var body: some View {
        NavigationSplitView {
            Group {
                if workouts.isEmpty {
                    EmptyStateView(symbol: "clock", title: "No workouts yet", message: "Completed workouts will show up here.")
                } else {
                    List(selection: $selection) {
                        ForEach(workouts) { workout in
                            NavigationLink(value: workout.id) {
                                HistoryRow(workout: workout)
                            }
                        }
                    }
                    .insetGroupedListStyle()
                }
            }
            .background(Theme.Colors.groupedBackground)
            .navigationTitle("History")
            .largeNavigationTitle()
            .navigationSplitViewColumnWidth(min: 320, ideal: 360, max: 380)
        } detail: {
            if let workout = detailWorkout {
                WorkoutDetailView(workout: workout.snapshot)
                    .id(workout.id)
            } else {
                EmptyStateView(symbol: "list.bullet.rectangle", title: "Select a workout", message: "Choose a workout to see its sets.")
            }
        }
        .navigationSplitViewStyle(.balanced)
    }

    /// The selected workout; in the regular layout the newest one is shown when nothing is selected.
    private var detailWorkout: CompletedWorkout? {
        if let selection, let workout = workouts.first(where: { $0.id == selection }) {
            return workout
        }
        return layoutWidth == .regular ? workouts.first : nil
    }
}

/// "Mon, 29 Dec" / "52 min · 4 exercises · 6,250 kg".
private struct HistoryRow: View {
    let workout: CompletedWorkout

    var body: some View {
        let exerciseCount = workout.exercises.count
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(workout.endedAt.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))
                .font(Theme.Typography.headline)
            Text(
                [
                    DisplayFormat.duration(workout.duration),
                    DisplayFormat.exerciseCount(exerciseCount),
                    DisplayFormat.volume(workout.totalVolumeKg),
                ].joined(separator: " · ")
            )
            .font(Theme.Typography.caption.monospacedDigit())
            .foregroundStyle(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, Theme.Spacing.xs)
        .frame(minHeight: Theme.Size.minTapTarget)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(workout.endedAt.formatted(date: .complete, time: .omitted)), \(DisplayFormat.duration(workout.duration)), "
                + "\(DisplayFormat.exerciseCount(exerciseCount)), \(DisplayFormat.number(workout.totalVolumeKg)) kilograms total"
        )
    }
}

#if DEBUG
#Preview("History") {
    PreviewHost(sampleHistory: true) { HistoryView(selection: .constant(nil)) }
}
#endif

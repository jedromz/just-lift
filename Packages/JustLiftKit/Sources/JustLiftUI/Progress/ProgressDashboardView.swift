import JustLiftKit
import SwiftData
import SwiftUI

/// Overall stats and per-exercise bests and trends (AC-14); empty state with no zero stats (AC-15).
struct ProgressDashboardView: View {
    @Query(CompletedWorkout.historyDescriptor) private var workouts: [CompletedWorkout]
    @Environment(\.layoutWidth) private var layoutWidth

    var body: some View {
        NavigationStack {
            Group {
                if let summary = ProgressCalculator.summary(workouts.map(\.snapshot)) {
                    dashboard(summary)
                } else {
                    EmptyStateView(
                        symbol: "chart.xyaxis.line",
                        title: "No progress yet",
                        message: "Finish a workout to see your strength trends."
                    )
                }
            }
            .background(Theme.Colors.groupedBackground)
            .navigationTitle("Progress")
            .largeNavigationTitle()
        }
    }

    private func dashboard(_ summary: ProgressSummary) -> some View {
        let margin = layoutWidth == .regular ? Theme.Spacing.xl : Theme.Spacing.l
        return ScrollView {
            VStack(alignment: .leading, spacing: Theme.Spacing.xl) {
                StatTileRow {
                    StatTile(label: "Workouts", value: summary.workoutCount.formatted())
                    StatTile(
                        label: "Total volume",
                        value: DisplayFormat.volume(summary.lifetimeVolumeKg),
                        spokenValue: "\(DisplayFormat.number(summary.lifetimeVolumeKg)) kilograms"
                    )
                }

                VStack(alignment: .leading, spacing: Theme.Spacing.m) {
                    Text("Exercises")
                        .font(Theme.Typography.title)
                        .accessibilityAddTraits(.isHeader)
                    LazyVGrid(
                        columns: [GridItem(.adaptive(minimum: 320), spacing: Theme.Spacing.l, alignment: .top)],
                        spacing: Theme.Spacing.l
                    ) {
                        ForEach(summary.exercises) { exercise in
                            ExerciseProgressCard(progress: exercise, chartHeight: layoutWidth == .regular ? 180 : 140)
                        }
                    }
                }
            }
            .padding(.horizontal, margin)
            .padding(.vertical, Theme.Spacing.l)
        }
    }
}

/// Name, best weight, best estimated 1RM and the trend chart of one exercise.
private struct ExerciseProgressCard: View {
    let progress: ExerciseProgress
    let chartHeight: CGFloat

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.m) {
            Text(progress.name)
                .font(Theme.Typography.headline)
                .accessibilityAddTraits(.isHeader)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Spacing.xl) { stats }
                VStack(alignment: .leading, spacing: Theme.Spacing.s) { stats }
            }
            ExerciseTrendChart(name: progress.name, trend: progress.trend, height: chartHeight)
            if progress.trend.count == 1 {
                Text("Log another workout to see a trend.")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(Theme.Spacing.l)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
    }

    @ViewBuilder
    private var stats: some View {
        stat(label: "Best weight", kg: progress.bestWeightKg)
        stat(label: "Est. 1RM", kg: progress.bestEstimatedOneRepMaxKg)
    }

    private func stat(label: String, kg: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(label)
                .font(Theme.Typography.caption)
                .foregroundStyle(.secondary)
            Text(DisplayFormat.weight(kg))
                .font(Theme.Typography.numeric.weight(.semibold))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label == "Est. 1RM" ? "Estimated one rep max" : label)
        .accessibilityValue("\(DisplayFormat.number(kg)) kilograms")
    }
}

#if DEBUG
#Preview("Progress") {
    PreviewHost(sampleHistory: true) { ProgressDashboardView() }
}

#Preview("Progress, empty, dark") {
    PreviewHost(sampleHistory: false) { ProgressDashboardView() }
        .preferredColorScheme(.dark)
}
#endif

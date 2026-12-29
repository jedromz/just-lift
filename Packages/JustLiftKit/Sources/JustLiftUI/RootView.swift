import JustLiftKit
import SwiftData
import SwiftUI

/// App shell: Workout, History and Progress tabs (AC-1). Expects a `WorkoutSession` in the
/// environment and a model container holding `SchemaV1`.
public struct RootView: View {
    @SceneStorage("selectedTab") private var selection: AppTab = .initial
    @State private var selectedWorkoutID: UUID?

    public init() {}

    public var body: some View {
        TabView(selection: $selection) {
            Tab(AppTab.workout.title, systemImage: AppTab.workout.systemImage, value: AppTab.workout) {
                WorkoutTabView { workoutID in
                    selectedWorkoutID = workoutID
                    selection = .history
                }
            }
            Tab(AppTab.history.title, systemImage: AppTab.history.systemImage, value: AppTab.history) {
                HistoryView(selection: $selectedWorkoutID)
            }
            Tab(AppTab.progress.title, systemImage: AppTab.progress.systemImage, value: AppTab.progress) {
                ProgressDashboardView()
            }
        }
        .tint(Theme.Colors.accent)
        .resolvesLayoutWidth()
    }
}

#if DEBUG
#Preview("Light") {
    PreviewHost(sampleHistory: true) { RootView() }
}

#Preview("Dark, empty") {
    PreviewHost(sampleHistory: false) { RootView() }
        .preferredColorScheme(.dark)
}
#endif

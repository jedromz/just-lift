import JustLiftKit
import SwiftUI

/// Workout tab: start state when idle, the active workout otherwise (AC-3).
struct WorkoutTabView: View {
    @Environment(WorkoutSession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled
    @State private var model = WorkoutScreenModel()

    /// Opens a saved workout in History.
    var onShowInHistory: (UUID) -> Void

    var body: some View {
        NavigationStack {
            Group {
                if let workout = session.active {
                    ActiveWorkoutView(workout: workout, model: model)
                } else {
                    startView
                }
            }
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: session.active == nil)
        }
        .sensoryFeedback(.success, trigger: model.lastSaved?.id) { _, new in new != nil }
    }

    private var startView: some View {
        EmptyStateView(
            symbol: "dumbbell",
            title: "Ready to lift?",
            message: "Start a workout and log your sets."
        ) {
            Button("Start Workout") {
                model.resetWorkoutState()
                model.lastSaved = nil
                try? session.start()
            }
            .buttonStyle(.primary)
            .padding(.horizontal, Theme.Spacing.xl)
        }
        .background(Theme.Colors.groupedBackground)
        .navigationTitle("Workout")
        .largeNavigationTitle()
        .safeAreaInset(edge: .top) {
            if let saved = model.lastSaved {
                SavedBanner(workout: saved) {
                    model.lastSaved = nil
                    onShowInHistory(saved.id)
                }
                .padding(.horizontal, Theme.Spacing.l)
                .transition(reduceMotion ? .opacity : .move(edge: .top).combined(with: .opacity))
                .task(id: saved.id) {
                    guard !voiceOverEnabled else { return }
                    try? await Task.sleep(for: .seconds(4))
                    if model.lastSaved?.id == saved.id { model.lastSaved = nil }
                }
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.25), value: model.lastSaved?.id)
    }
}

/// "Workout saved - 4 exercises, 6,250 kg"; tap to open it in History.
private struct SavedBanner: View {
    let workout: WorkoutSnapshot
    let action: () -> Void

    private var text: String {
        "Workout saved – \(DisplayFormat.exerciseCount(workout.exerciseCount)), \(DisplayFormat.volume(workout.totalVolume))"
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Theme.Spacing.m) {
                Image(systemName: "checkmark.circle.fill")
                    .foregroundStyle(Theme.Colors.success)
                    .accessibilityHidden(true)
                Text(text)
                    .font(Theme.Typography.headline)
                    .foregroundStyle(.primary)
                    .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }
            .padding(Theme.Spacing.l)
            .frame(minHeight: Theme.Size.minTapTarget)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(text)
        .accessibilityHint("Shows the workout in History.")
        .onAppear {
            AccessibilityNotification.Announcement(text).post()
        }
    }
}

#if DEBUG
#Preview("Idle") {
    PreviewHost(sampleHistory: false) { WorkoutTabView { _ in } }
}

#Preview("Active, dark") {
    PreviewHost(sampleHistory: false, activeWorkout: true) { WorkoutTabView { _ in } }
        .preferredColorScheme(.dark)
}
#endif

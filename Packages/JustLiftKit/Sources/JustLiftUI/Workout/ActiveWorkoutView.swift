import JustLiftKit
import SwiftUI

/// The in-progress workout (AC-4 to AC-11). Compact: one list of collapsible exercise sections
/// with an inline logger. Regular (unfolded Duo): exercise list and logger side by side.
/// All state lives in `WorkoutSession` / `WorkoutScreenModel`, so folding never resets it.
struct ActiveWorkoutView: View {
    let workout: ActiveWorkout
    @Bindable var model: WorkoutScreenModel

    @Environment(WorkoutSession.self) private var session
    @Environment(\.layoutWidth) private var layoutWidth
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { proxy in
            Group {
                if workout.exercises.isEmpty {
                    EmptyStateView(symbol: "plus.circle", title: "Add your first exercise", message: "Pick an exercise to start logging sets.") {
                        Button("Add Exercise") { model.isPickerPresented = true }
                            .buttonStyle(.primary)
                            .padding(.horizontal, Theme.Spacing.xl)
                    }
                } else if usesRegularLayout(width: proxy.size.width) {
                    regularLayout(width: proxy.size.width)
                } else {
                    compactLayout
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
        }
        .background(Theme.Colors.groupedBackground)
        .navigationTitle("Workout")
        .inlineNavigationTitle()
        .toolbar {
            ToolbarItem(placement: .principal) {
                VStack(spacing: 0) {
                    Text("Workout").font(.headline)
                    Text("Started \(workout.startedAt.formatted(date: .omitted, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
            ToolbarItem(placement: .leadingBar) {
                Button("Discard", role: .destructive) { model.isDiscardConfirmationPresented = true }
                    .tint(Theme.Colors.destructive)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            FinishDock(workout: workout, action: finish)
        }
        .confirmationDialog(
            "Discard this workout?",
            isPresented: $model.isDiscardConfirmationPresented,
            titleVisibility: .visible
        ) {
            Button("Discard Workout", role: .destructive) {
                session.discard()
                model.resetWorkoutState()
            }
            Button("Keep Workout", role: .cancel) {}
        } message: {
            Text("Your logged sets will be deleted.")
        }
        .sheet(isPresented: $model.isPickerPresented) {
            ExercisePickerView(workout: workout, layoutWidth: layoutWidth) { exercise in
                _ = try? session.addExercise(exercise)
                model.select(session.active?.exercise(id: exercise.id))
                model.isPickerPresented = false
            }
        }
        .sheet(item: $model.editingSet) { editing in
            EditSetView(editing: editing) { model.editingSet = nil }
        }
        .alert("Couldn't save workout", isPresented: saveErrorPresented) {
            Button("Try Again", action: finish)
            Button("Keep Editing", role: .cancel) {}
        } message: {
            Text("Your workout is still open. Try again.")
        }
        .sensoryFeedback(.impact(weight: .light), trigger: model.loggedSetCount)
    }

    // MARK: Layout selection

    /// Two columns only when regular; at accessibility text sizes also require 700 pt of width.
    private func usesRegularLayout(width: CGFloat) -> Bool {
        layoutWidth == .regular && (!dynamicTypeSize.isAccessibilitySize || width >= 700)
    }

    // MARK: Compact

    private var compactLayout: some View {
        ScrollViewReader { proxy in
            List {
                ForEach(workout.exercises) { exercise in
                    let isExpanded = model.selectedExerciseID == exercise.id
                    Section {
                        Button {
                            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.2)) {
                                model.select(isExpanded ? nil : exercise)
                            }
                        } label: {
                            HStack {
                                ExerciseRow(name: exercise.exercise.name, detail: DisplayFormat.setCount(exercise.sets.count))
                                Image(systemName: "chevron.down")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                                    .accessibilityHidden(true)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("\(exercise.exercise.name), \(DisplayFormat.setCount(exercise.sets.count))")
                        .accessibilityHint(isExpanded ? "Collapses the set logger." : "Shows the sets and the set logger.")

                        if isExpanded {
                            setRows(for: exercise)
                            SetEntryView(exercise: exercise, model: model, isProminent: false) {
                                withAnimation(reduceMotion ? nil : .default) {
                                    proxy.scrollTo(loggerID(exercise), anchor: .bottom)
                                }
                            }
                            .id(loggerID(exercise))
                        }
                    }
                }
                Section {
                    Button("Add Exercise") { model.isPickerPresented = true }
                        .buttonStyle(.secondary)
                }
            }
            .insetGroupedListStyle()
            .scrollDismissesKeyboard(.interactively)
            .frame(maxWidth: Theme.Size.readableWidth)
        }
    }

    // MARK: Regular

    private func regularLayout(width: CGFloat) -> some View {
        HStack(spacing: 0) {
            List(selection: selectedExerciseBinding) {
                Section("Exercises") {
                    ForEach(workout.exercises) { exercise in
                        ExerciseRow(name: exercise.exercise.name, detail: DisplayFormat.setCount(exercise.sets.count))
                            .tag(exercise.id)
                    }
                }
                Section {
                    Button("Add Exercise") { model.isPickerPresented = true }
                        .buttonStyle(.secondary)
                }
            }
            .insetGroupedListStyle()
            .frame(width: max(280, width / 3))

            Divider()

            Group {
                if let id = model.selectedExerciseID, let exercise = workout.exercise(id: id) {
                    List {
                        Section {
                            setRows(for: exercise)
                        } header: {
                            Text(exercise.exercise.name)
                                .font(Theme.Typography.title)
                                .foregroundStyle(.primary)
                                .textCase(nil)
                        }
                        Section {
                            SetEntryView(exercise: exercise, model: model, isProminent: true)
                        }
                    }
                    .insetGroupedListStyle()
                    .scrollDismissesKeyboard(.interactively)
                } else {
                    EmptyStateView(symbol: "hand.tap", title: "Select an exercise", message: "Choose an exercise on the left to log sets.")
                }
            }
            .frame(maxWidth: .infinity)
        }
    }

    private var selectedExerciseBinding: Binding<String?> {
        Binding(
            get: { model.selectedExerciseID },
            set: { id in model.select(id.flatMap { workout.exercise(id: $0) }) }
        )
    }

    // MARK: Shared

    @ViewBuilder
    private func setRows(for exercise: ActiveExercise) -> some View {
        ForEach(exercise.sets) { set in
            Button {
                model.editingSet = EditingSet(exerciseID: exercise.id, loggedSet: set)
            } label: {
                SetRow(number: set.number, weightKg: set.weightKg, reps: set.reps)
            }
            .buttonStyle(.plain)
            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                Button(role: .destructive) {
                    delete(set, from: exercise)
                } label: {
                    Label("Delete", systemImage: "trash")
                }
            }
            .accessibilityAction(named: "Edit") {
                model.editingSet = EditingSet(exerciseID: exercise.id, loggedSet: set)
            }
            .accessibilityAction(named: "Delete") { delete(set, from: exercise) }
        }
    }

    private func delete(_ set: LoggedSet, from exercise: ActiveExercise) {
        withAnimation(reduceMotion ? nil : .default) {
            try? session.deleteSet(exerciseID: exercise.id, setID: set.id)
        }
    }

    private func loggerID(_ exercise: ActiveExercise) -> String { "logger-\(exercise.id)" }

    private var saveErrorPresented: Binding<Bool> {
        Binding(get: { model.saveError != nil }, set: { if !$0 { model.saveError = nil } })
    }

    /// Completes and saves (AC-11); a save failure keeps the workout open (error alert).
    private func finish() {
        guard workout.canComplete else { return }
        do {
            let snapshot = try session.complete()
            model.resetWorkoutState()
            model.lastSaved = snapshot
        } catch {
            model.saveError = error.localizedDescription
        }
    }
}

/// Bottom dock: live totals and the Finish Workout button (AC-9).
private struct FinishDock: View {
    let workout: ActiveWorkout
    let action: () -> Void

    var body: some View {
        VStack(spacing: Theme.Spacing.s) {
            Group {
                if workout.canComplete {
                    Text("\(DisplayFormat.setCount(workout.completedSetCount)), \(DisplayFormat.volume(workout.totalVolume))")
                        .monospacedDigit()
                } else {
                    Text(WorkoutError.noCompletedSets.message)
                }
            }
            .font(Theme.Typography.caption)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)

            Button("Finish Workout", action: action)
                .buttonStyle(.primary)
                .disabled(!workout.canComplete)
                .accessibilityHint(workout.canComplete ? "Saves the workout." : WorkoutError.noCompletedSets.message)
        }
        .padding(.horizontal, Theme.Spacing.l)
        .padding(.vertical, Theme.Spacing.m)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }
}

extension ToolbarItemPlacement {
    /// Leading edge of the navigation bar (far from the thumb, for destructive actions).
    static var leadingBar: ToolbarItemPlacement {
        #if os(iOS)
        .topBarLeading
        #else
        .navigation
        #endif
    }
}

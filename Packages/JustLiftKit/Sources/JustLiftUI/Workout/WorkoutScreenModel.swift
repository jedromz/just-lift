import Foundation
import JustLiftKit
import Observation

/// Text typed into a set logger. Lives in the screen model (not in size-specific views) so it
/// survives the fold / unfold transition.
struct SetDraft: Equatable {
    var weightText = ""
    var repsText = ""
}

struct EditingSet: Identifiable, Equatable {
    let exerciseID: String
    let loggedSet: LoggedSet
    var id: UUID { loggedSet.id }
}

/// Presentation state of the Workout tab, independent of the compact / regular layout.
@MainActor
@Observable
final class WorkoutScreenModel {
    var selectedExerciseID: String?
    var drafts: [String: SetDraft] = [:]
    var errors: [String: WorkoutError] = [:]
    var isPickerPresented = false
    var editingSet: EditingSet?
    var isDiscardConfirmationPresented = false
    var saveError: String?
    /// The workout just saved, shown in a transient banner.
    var lastSaved: WorkoutSnapshot?
    /// Incremented on each successfully logged set (haptics).
    var loggedSetCount = 0

    func draft(for exerciseID: String) -> SetDraft {
        drafts[exerciseID] ?? SetDraft()
    }

    func setDraft(_ draft: SetDraft, for exerciseID: String) {
        drafts[exerciseID] = draft
        errors[exerciseID] = nil
    }

    /// Selects (expands) an exercise and pre-fills an untouched logger with its last set.
    func select(_ exercise: ActiveExercise?) {
        selectedExerciseID = exercise?.id
        guard let exercise, drafts[exercise.id] == nil, let last = exercise.lastSet else { return }
        drafts[exercise.id] = SetDraft(weightText: WeightInput.text(forWeight: last.weightKg), repsText: "\(last.reps)")
    }

    /// Clears per-workout state after completing or discarding.
    func resetWorkoutState() {
        selectedExerciseID = nil
        drafts = [:]
        errors = [:]
        editingSet = nil
        isPickerPresented = false
    }
}

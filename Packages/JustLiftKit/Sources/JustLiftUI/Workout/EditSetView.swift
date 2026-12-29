import JustLiftKit
import SwiftUI

/// "Edit Set" sheet: same validation as logging, plus delete (AC-7).
struct EditSetView: View {
    let editing: EditingSet
    let onDismiss: () -> Void

    @Environment(WorkoutSession.self) private var session
    @State private var weightText: String
    @State private var repsText: String
    @State private var error: WorkoutError?
    @FocusState private var focus: SetField?

    init(editing: EditingSet, onDismiss: @escaping () -> Void) {
        self.editing = editing
        self.onDismiss = onDismiss
        _weightText = State(initialValue: WeightInput.text(forWeight: editing.loggedSet.weightKg))
        _repsText = State(initialValue: "\(editing.loggedSet.reps)")
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: Theme.Spacing.l) {
                    Text("Set \(editing.loggedSet.number)")
                        .font(Theme.Typography.title)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    SetFields(weightText: $weightText, repsText: $repsText, focus: $focus)
                    if let error {
                        InlineError(message: error.message)
                    }
                    Button("Save", action: save)
                        .buttonStyle(.primary)
                    Button("Delete Set", role: .destructive, action: delete)
                        .buttonStyle(.secondary)
                        .tint(Theme.Colors.destructive)
                        .foregroundStyle(Theme.Colors.destructive)
                }
                .padding(Theme.Spacing.l)
            }
            .background(Theme.Colors.groupedBackground)
            .navigationTitle("Edit Set")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onDismiss)
                }
            }
            .keyboardDoneButton { focus = nil }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        do throws(WorkoutError) {
            let input = try WeightInput.validate(weightText: weightText, repsText: repsText)
            try session.editSet(exerciseID: editing.exerciseID, setID: editing.loggedSet.id, weightKg: input.weightKg, reps: input.reps)
            onDismiss()
        } catch {
            self.error = error
            focus = error == .invalidReps ? .reps : .weight
            AccessibilityNotification.Announcement(error.message).post()
        }
    }

    private func delete() {
        try? session.deleteSet(exerciseID: editing.exerciseID, setID: editing.loggedSet.id)
        onDismiss()
    }
}

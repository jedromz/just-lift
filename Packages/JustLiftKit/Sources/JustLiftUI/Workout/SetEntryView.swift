import JustLiftKit
import SwiftUI

enum SetField: Hashable {
    case weight
    case reps
}

/// Inline set logger: weight and reps fields with steppers, "Log Set" and "Repeat Last Set"
/// (AC-5, AC-6, AC-16). Field text lives in `WorkoutScreenModel`.
struct SetEntryView: View {
    let exercise: ActiveExercise
    @Bindable var model: WorkoutScreenModel
    /// Larger presentation for the regular-width logger pane.
    var isProminent: Bool
    var onLogged: () -> Void = {}

    @Environment(WorkoutSession.self) private var session
    @FocusState private var focus: SetField?

    private var draft: Binding<SetDraft> {
        Binding(
            get: { model.draft(for: exercise.id) },
            set: { model.setDraft($0, for: exercise.id) }
        )
    }

    var body: some View {
        VStack(spacing: isProminent ? Theme.Spacing.l : Theme.Spacing.m) {
            SetFields(weightText: draft.weightText, repsText: draft.repsText, focus: $focus)

            if let error = model.errors[exercise.id] {
                InlineError(message: error.message)
            }

            Button("Log Set", action: log)
                .buttonStyle(.primary)

            if let last = exercise.lastSet {
                Button("Repeat Last Set") { log(weightKg: last.weightKg, reps: last.reps) }
                    .buttonStyle(.secondary)
                    .accessibilityHint("Logs \(DisplayFormat.number(last.weightKg)) kilograms for \(last.reps) reps.")
            }
        }
        .padding(.vertical, isProminent ? Theme.Spacing.m : Theme.Spacing.s)
        .keyboardDoneButton { focus = nil }
    }

    private func log() {
        do throws(WorkoutError) {
            let input = try WeightInput.validate(weightText: draft.wrappedValue.weightText, repsText: draft.wrappedValue.repsText)
            try commit(weightKg: input.weightKg, reps: input.reps)
        } catch {
            reject(error)
        }
    }

    private func log(weightKg: Double, reps: Int) {
        do throws(WorkoutError) {
            try commit(weightKg: weightKg, reps: reps)
        } catch {
            reject(error)
        }
    }

    private func commit(weightKg: Double, reps: Int) throws(WorkoutError) {
        let set = try session.logSet(exerciseID: exercise.id, weightKg: weightKg, reps: reps)
        model.errors[exercise.id] = nil
        model.loggedSetCount += 1
        AccessibilityNotification.Announcement(
            "Set \(set.number) logged, \(DisplayFormat.number(set.weightKg)) kilograms, \(set.reps) reps"
        ).post()
        onLogged()
    }

    private func reject(_ error: WorkoutError) {
        model.errors[exercise.id] = error
        focus = error == .invalidReps ? .reps : .weight
        AccessibilityNotification.Announcement(error.message).post()
    }
}

/// Weight and reps fields side by side (stacked at accessibility sizes), with the bodyweight hint.
struct SetFields: View {
    @Binding var weightText: String
    @Binding var repsText: String
    var focus: FocusState<SetField?>.Binding
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.s) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(spacing: Theme.Spacing.m))
                : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Spacing.m))
            layout {
                NumberField(
                    label: "Weight (kg)", spokenName: "Weight", spokenUnit: "kilograms",
                    text: $weightText, field: .weight, focus: focus,
                    keyboard: .decimal, step: 2.5, range: SetRules.weightRange
                )
                NumberField(
                    label: "Reps", spokenName: "Reps", spokenUnit: "reps",
                    text: $repsText, field: .reps, focus: focus,
                    keyboard: .number, step: 1,
                    range: Double(SetRules.repsRange.lowerBound)...Double(SetRules.repsRange.upperBound)
                )
            }
            if WeightInput.parse(weightText) == 0 {
                Text("Bodyweight set")
                    .font(Theme.Typography.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Labelled numeric entry with minus / plus steppers that clamp to the valid range.
struct NumberField: View {
    let label: String
    let spokenName: String
    let spokenUnit: String
    @Binding var text: String
    let field: SetField
    var focus: FocusState<SetField?>.Binding
    let keyboard: NumericKeyboard
    let step: Double
    let range: ClosedRange<Double>

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(label)
                .font(Theme.Typography.caption)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            HStack(spacing: Theme.Spacing.s) {
                stepButton(delta: -step, symbol: "minus", verb: "Decrease")
                TextField("0", text: $text)
                    .font(Theme.Typography.numericLarge)
                    .multilineTextAlignment(.center)
                    .numericKeyboard(keyboard)
                    .focused(focus, equals: field)
                    .frame(maxWidth: .infinity, minHeight: Theme.Size.primaryControl)
                    .background(
                        Theme.Colors.fieldBackground,
                        in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    )
                    .accessibilityLabel("\(spokenName), \(spokenUnit)")
                    .accessibilityValue(text.isEmpty ? "empty" : text)
                    .accessibilityAdjustableAction { direction in
                        switch direction {
                        case .increment: adjust(by: step)
                        case .decrement: adjust(by: -step)
                        @unknown default: break
                        }
                    }
                stepButton(delta: step, symbol: "plus", verb: "Increase")
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func stepButton(delta: Double, symbol: String, verb: String) -> some View {
        Button {
            adjust(by: delta)
        } label: {
            Image(systemName: symbol)
                .font(.headline)
                .frame(width: Theme.Size.minTapTarget, height: Theme.Size.minTapTarget)
                .background(Theme.Colors.fieldBackground, in: Circle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel("\(verb) \(spokenName.lowercased()) by \(DisplayFormat.number(step)) \(spokenUnit)")
    }

    private func adjust(by delta: Double) {
        let current: Double = switch keyboard {
        case .decimal: WeightInput.parse(text) ?? 0
        case .number: WeightInput.parseReps(text).map(Double.init) ?? 0
        }
        let next = min(max(current + delta, range.lowerBound), range.upperBound)
        text = switch keyboard {
        case .decimal: WeightInput.text(forWeight: next)
        case .number: String(Int(next.rounded()))
        }
    }
}

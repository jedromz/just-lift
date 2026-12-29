import JustLiftKit
import SwiftUI

// MARK: Buttons

/// Full-width, 56 pt, accent-filled primary action.
struct PrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Typography.headline)
            .foregroundStyle(.white)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.primaryControl)
            .padding(.horizontal, Theme.Spacing.l)
            .background(Theme.Colors.accent, in: RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .contentShape(RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous))
    }
}

/// Accent text, no fill, at least 44 pt high.
struct SecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.Typography.headline)
            .foregroundStyle(Theme.Colors.accent)
            .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget)
            .contentShape(Rectangle())
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.4)
    }
}

extension ButtonStyle where Self == PrimaryButtonStyle {
    static var primary: PrimaryButtonStyle { PrimaryButtonStyle() }
}

extension ButtonStyle where Self == SecondaryButtonStyle {
    static var secondary: SecondaryButtonStyle { SecondaryButtonStyle() }
}

// MARK: Empty state

/// Centred symbol, heading, explanation and an optional primary action.
struct EmptyStateView<Actions: View>: View {
    let symbol: String
    let title: String
    let message: String
    @ViewBuilder var actions: () -> Actions

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(message)
        } actions: {
            actions()
        }
        .frame(maxWidth: Theme.Size.emptyStateWidth)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension EmptyStateView where Actions == EmptyView {
    init(symbol: String, title: String, message: String) {
        self.init(symbol: symbol, title: title, message: message) { EmptyView() }
    }
}

// MARK: Stat tile

/// Caption on top, large numeric value; one accessibility element.
struct StatTile: View {
    let label: String
    let value: String
    var spokenValue: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
            Text(label)
                .font(Theme.Typography.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(Theme.Typography.numericLarge)
                .foregroundStyle(.primary)
                .lineLimit(nil)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Theme.Spacing.l)
        .background(Theme.Colors.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.card, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(spokenValue ?? value)
    }
}

/// Lays out tiles side by side, stacking them at accessibility text sizes.
struct StatTileRow<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ViewBuilder var content: () -> Content

    var body: some View {
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(spacing: Theme.Spacing.m))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Theme.Spacing.m))
        layout { content() }
    }
}

// MARK: Set row

/// "[n]  100 kg × 5" with the volume trailing in secondary.
struct SetRow: View {
    let number: Int
    let weightKg: Double
    let reps: Int
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let volume = JustLiftKit.volume(weightKg: weightKg, reps: reps)
        let layout = dynamicTypeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Theme.Spacing.xs))
            : AnyLayout(HStackLayout(spacing: Theme.Spacing.m))
        layout {
            HStack(spacing: Theme.Spacing.m) {
                Text("\(number)")
                    .font(Theme.Typography.numeric.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 24, alignment: .leading)
                Text("\(DisplayFormat.weight(weightKg)) × \(reps)")
                    .font(Theme.Typography.numeric)
            }
            if !dynamicTypeSize.isAccessibilitySize { Spacer(minLength: Theme.Spacing.s) }
            Text(DisplayFormat.volume(volume))
                .font(Theme.Typography.numeric)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            "\(DisplayFormat.spokenSet(number: number, weightKg: weightKg, reps: reps)), volume \(DisplayFormat.number(volume)) kilograms"
        )
    }
}

// MARK: Exercise row

/// Exercise name with an optional secondary line and checkmark.
struct ExerciseRow: View {
    let name: String
    var detail: String?
    var isChecked = false

    var body: some View {
        HStack(spacing: Theme.Spacing.m) {
            VStack(alignment: .leading, spacing: Theme.Spacing.xs) {
                Text(name)
                    .font(Theme.Typography.headline)
                    .foregroundStyle(.primary)
                if let detail {
                    Text(detail)
                        .font(Theme.Typography.caption)
                        .foregroundStyle(.secondary)
                }
            }
            Spacer(minLength: Theme.Spacing.s)
            if isChecked {
                Image(systemName: "checkmark")
                    .font(.headline)
                    .foregroundStyle(Theme.Colors.accent)
                    .accessibilityHidden(true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: Theme.Size.minTapTarget, alignment: .leading)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: Inline error

struct InlineError: View {
    let message: String

    var body: some View {
        Label(message, systemImage: "exclamationmark.circle")
            .font(Theme.Typography.caption)
            .foregroundStyle(Theme.Colors.destructive)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension WorkoutError {
    /// User-facing message for set-entry errors.
    var message: String {
        switch self {
        case .invalidWeight: "Enter a weight from 0 to 999.9 kg."
        case .invalidReps: "Enter reps from 1 to 99."
        case .noCompletedSets: "Log at least one set to finish."
        case .workoutAlreadyActive: "A workout is already in progress."
        case .noActiveWorkout: "No workout is in progress."
        case .unknownExercise: "This exercise is no longer in the workout."
        case .unknownSet: "This set no longer exists."
        }
    }
}

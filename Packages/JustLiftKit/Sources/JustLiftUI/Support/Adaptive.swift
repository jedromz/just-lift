import SwiftUI

/// Width class used for adaptive layouts: compact = folded iPhone Duo, regular = unfolded.
public enum LayoutWidth: Sendable {
    case compact
    case regular
}

extension EnvironmentValues {
    /// Resolved from `horizontalSizeClass` by `resolvesLayoutWidth()`; `.regular` on macOS hosts.
    @Entry var layoutWidth: LayoutWidth = .compact
}

private struct LayoutWidthResolver: ViewModifier {
    #if os(iOS)
    @Environment(\.horizontalSizeClass) private var sizeClass
    #endif

    func body(content: Content) -> some View {
        content.environment(\.layoutWidth, resolved)
    }

    private var resolved: LayoutWidth {
        #if os(iOS)
        sizeClass == .regular ? .regular : .compact
        #else
        .regular
        #endif
    }
}

enum NumericKeyboard {
    case decimal
    case number
}

extension View {
    /// Publishes `layoutWidth` to the subtree; reacts live to fold / unfold.
    func resolvesLayoutWidth() -> some View {
        modifier(LayoutWidthResolver())
    }

    /// Numeric keyboard on iOS (decimal pad for weight, number pad for reps); no-op on macOS.
    @ViewBuilder
    func numericKeyboard(_ keyboard: NumericKeyboard) -> some View {
        #if os(iOS)
        keyboardType(keyboard == .decimal ? .decimalPad : .numberPad)
        #else
        self
        #endif
    }

    @ViewBuilder
    func inlineNavigationTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    @ViewBuilder
    func largeNavigationTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.large)
        #else
        self
        #endif
    }

    @ViewBuilder
    func insetGroupedListStyle() -> some View {
        #if os(iOS)
        listStyle(.insetGrouped)
        #else
        listStyle(.inset)
        #endif
    }

    /// "Done" button above the keyboard on iOS.
    @ViewBuilder
    func keyboardDoneButton(_ action: @escaping () -> Void) -> some View {
        #if os(iOS)
        toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done", action: action)
            }
        }
        #else
        self
        #endif
    }
}

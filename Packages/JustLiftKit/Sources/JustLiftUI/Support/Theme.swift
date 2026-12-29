import SwiftUI

/// Design tokens from `docs/design-system.md`. Only semantic system colours plus the asset-catalog
/// accent, so light and dark mode work automatically.
enum Theme {
    enum Spacing {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 32
    }

    enum Radius {
        static let card: CGFloat = 16
        static let control: CGFloat = 12
    }

    enum Size {
        static let minTapTarget: CGFloat = 44
        static let primaryControl: CGFloat = 56
        static let readableWidth: CGFloat = 720
        static let emptyStateWidth: CGFloat = 480
    }

    enum Typography {
        static let display = Font.largeTitle.weight(.bold)
        static let title = Font.title2.weight(.semibold)
        static let headline = Font.headline
        static let body = Font.body
        static let numericLarge = Font.system(.title, design: .rounded).weight(.semibold).monospacedDigit()
        static let numeric = Font.body.monospacedDigit()
        static let caption = Font.footnote
    }

    enum Colors {
        /// Brand accent (design system): light #0050D0, dark #4C9BFF. Defined in code rather than
        /// an asset catalog because actool cannot compile catalogs for the simulator on this toolchain.
        static var accent: Color {
            #if os(iOS)
            Color(uiColor: UIColor { traits in
                traits.userInterfaceStyle == .dark
                    ? UIColor(red: 0x4C / 255, green: 0x9B / 255, blue: 0xFF / 255, alpha: 1)
                    : UIColor(red: 0x00 / 255, green: 0x50 / 255, blue: 0xD0 / 255, alpha: 1)
            })
            #else
            Color(nsColor: NSColor(name: nil) { appearance in
                appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                    ? NSColor(srgbRed: 0x4C / 255, green: 0x9B / 255, blue: 0xFF / 255, alpha: 1)
                    : NSColor(srgbRed: 0x00 / 255, green: 0x50 / 255, blue: 0xD0 / 255, alpha: 1)
            })
            #endif
        }

        static var groupedBackground: Color {
            #if os(iOS)
            Color(uiColor: .systemGroupedBackground)
            #else
            Color(nsColor: .windowBackgroundColor)
            #endif
        }

        static var surface: Color {
            #if os(iOS)
            Color(uiColor: .secondarySystemGroupedBackground)
            #else
            Color(nsColor: .controlBackgroundColor)
            #endif
        }

        static var fieldBackground: Color {
            #if os(iOS)
            Color(uiColor: .tertiarySystemFill)
            #else
            Color(nsColor: .textBackgroundColor)
            #endif
        }

        static let destructive = Color.red
        static let success = Color.green
    }
}

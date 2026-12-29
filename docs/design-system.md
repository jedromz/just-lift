# Just Lift design system

Native SwiftUI only (iOS 18). No third-party UI. Semantic/system colours so dark and light mode work automatically. Tokens live in JustLiftKit (`DesignSystem` namespace).

## Typography (system font, Dynamic Type; never fixed sizes)
| Role | SwiftUI | Use |
|---|---|---|
| display | `.largeTitle.weight(.bold)` | screen titles, hero stat |
| title | `.title2.weight(.semibold)` | section/exercise headers |
| headline | `.headline` | row titles |
| body | `.body` | default text |
| numeric-large | `.system(.title, design: .rounded).weight(.semibold).monospacedDigit()` | weight/reps inputs, stat values |
| numeric | `.body.monospacedDigit()` | set rows, durations, volume |
| caption | `.footnote` / `.caption` | secondary labels (`.secondary`) |
Rules: use `.monospacedDigit()` for all numbers; never truncate numbers (allow `lineLimit(nil)` or `minimumScaleFactor(0.7)` only on non-critical labels).

## Spacing scale (pt)
`xs 4`, `s 8`, `m 12`, `l 16`, `xl 24`, `xxl 32`. Screen horizontal margin `l` (compact) / `xl` (regular). Section gap `xl`. Row vertical padding `m`. Corner radius: card 16, control 12 (continuous). Min tap target 44x44; primary logging controls 56 high.

## Colour roles
| Role | Value (adapts dark/light) |
|---|---|
| background | `Color(.systemBackground)` |
| surface (cards, rows) | `Color(.secondarySystemGroupedBackground)` on `systemGroupedBackground` screens |
| textPrimary | `.primary` |
| textSecondary | `.secondary` |
| separator | `Color(.separator)` |
| accent | one asset-catalog `AccentColor`: light #0A7AFF-family deep blue (#0050D0), dark #4C9BFF; contrast >= 4.5:1 against its background and for white text on filled accent in light mode |
| destructive | `.red` (system) |
| success | `.green` (system), used only for completion confirmation |
No other hues. Charts use accent for line/points; never colour alone to convey meaning.

## Components
- **PrimaryButton**: full-width, 56 pt, accent fill, white `.headline` label, radius 12; `.disabled` shows 0.4 opacity plus a hint text, not just dimming. Haptic `.success` on completion actions.
- **SecondaryButton**: 44+ pt, accent text, no fill (or `.bordered`).
- **NumberField**: labelled numeric entry (label above: "Weight (kg)", "Reps"), `numeric-large` text, 56 pt high, `keyboardType` `.decimalPad` (weight) / `.numberPad` (reps), flanked by minus/plus stepper buttons (44x44 min; weight +/-2.5, reps +/-1; long-press repeats). Selects all on focus. Keyboard toolbar has "Done".
- **SetRow**: `[set no.] [weight] kg x [reps]` with trailing volume in secondary; whole row is a 44+ pt tap target to edit; swipe-to-delete (also an accessibility action). Numbers `numeric`.
- **StatTile**: card with caption label on top, `numeric-large` value, optional unit caption. Combined into one accessibility element ("Best weight, 100 kilograms").
- **ExerciseRow**: name in headline, optional secondary line (e.g. "3 sets"), checkmark when already added; 44+ pt.
- **EmptyState**: centred SF Symbol (48 pt, `.secondary`), `.title2` heading, `.body` secondary explanation, optional PrimaryButton. Combined for VoiceOver.
- **ConfirmationDialog**: `confirmationDialog` for destructive actions (discard), destructive role button + Cancel.

## Motion
Short default animations (<= 0.25 s); gate non-essential animation behind `@Environment(\.accessibilityReduceMotion)` (use plain fade or none).

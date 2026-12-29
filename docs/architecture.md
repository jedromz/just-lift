# Just Lift — Architecture

Native, offline-first iOS app. Swift 6, SwiftUI, SwiftData, Swift Charts. No backend, accounts,
analytics or third-party dependencies.

## Modules and boundaries (ADR-0001)
```
App/ (JustLift app target)        entry point + composition root + assets only
  └─ JustLiftUI (package target)  SwiftUI views, Swift Charts, theme, adaptive helpers
       └─ JustLiftKit (package)   domain rules, value types, SwiftData schema + store (no SwiftUI)
```
- `JustLiftKit` must not import SwiftUI. All workout rules (validation, volume, 1RM, completion,
  history ordering, progress aggregation) live here as value types and are unit tested.
- `JustLiftUI` must compile for macOS 15 as well (host `swift test`): iOS-only modifiers go through
  `Support/Adaptive.swift`.
- Dependencies point downward only. No third-party packages.

## State and persistence (ADR-0003)
- `WorkoutSession` (`@MainActor @Observable`) owns the in-progress `ActiveWorkout` in memory and is
  injected via `.environment`.
- Only completed workouts are persisted (SwiftData `SchemaV1`: `CompletedWorkout` →
  `CompletedExercise` → `CompletedSet`). Writes go only through `WorkoutStore`; views read with
  `@Query` using shared descriptors.
- Schema changes require a new `VersionedSchema` and a migration stage.

## Navigation and layout
- Root `TabView` (Workout, History, Progress) with the iOS 18 `Tab` API.
- Adaptive for iPhone Duo folded (compact) and unfolded (regular) via `horizontalSizeClass`,
  `NavigationSplitView` and adaptive grids. Dynamic Type and semantic colors throughout.

## Platform and testing (ADR-0002, ADR-0004)
- Deployment target iOS 18.0 (interim; product target iOS 27 after the Xcode 27 upgrade).
- Unit tests: Swift Testing via `swift test` in `Packages/JustLiftKit` on the macOS host.
- App: `xcodebuild build` for the iOS Simulator plus manual checks; gate `scripts/gate-fast.sh`.

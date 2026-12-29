---
adr: 0001
title: Thin app target plus local package with domain and UI targets
status: proposed
date: 2026-12-29
---

# ADR-0001: Thin app target plus local package with domain and UI targets

## Context
The PO requires a thin Xcode app target and a local Swift package `Packages/JustLiftKit`, no
third-party dependencies, and core workout logic covered by unit tests. Unit tests can only run on
the macOS host via `swift test` (ADR-0004), which compiles every package target for macOS.

## Decision
- `App/` contains only `JustLiftApp.swift` (entry point, composition root) and assets.
- `Packages/JustLiftKit` exposes two library products:
  - `JustLiftKit`: domain and persistence (Foundation, Observation, SwiftData). No SwiftUI import.
    Value types (`ActiveWorkout`, `WorkoutSnapshot`, `ProgressSummary`) hold all rules.
  - `JustLiftUI`: SwiftUI views and Swift Charts; depends on `JustLiftKit`. iOS-only modifiers are
    wrapped in small helpers under `#if os(iOS)` so the target also compiles for macOS 15.
- App state pattern: one `@MainActor @Observable final class WorkoutSession` owned by the `App` as
  `@State` and injected with `.environment`; persisted data is read with `@Query` and written only
  through `WorkoutStore` (ADR-0003).
- Navigation: root `TabView` with the iOS 18 `Tab` API (Workout, History, Progress);
  `NavigationStack`/`NavigationSplitView` inside tabs; adaptivity via `horizontalSizeClass`.

## Consequences
- Business rules are testable without UI or simulator; reviewers can check "no SwiftUI in JustLiftKit".
- The UI target must stay compilable on macOS, a small cost (helpers in `Support/Adaptive.swift`).
- New features add files to these two targets; new targets need a new ADR.

## Alternatives considered
- Single package target: simpler, but mixes SwiftUI into the logic and weakens the boundary.
- Feature-per-target modularization: premature for one slice.
- Logic in the app target: not testable with `swift test`.

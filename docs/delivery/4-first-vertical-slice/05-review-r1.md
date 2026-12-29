---
issue: 4
stage: review
round: 1
verdict: pass                       # pass | changes_requested
findings_blocker: 0
findings_major: 0
findings_minor: 5
impact_classification_agrees: yes   # no => escalates to H2
---

# Code review — #4, round 1

Scope: `git diff main...HEAD` without `docs/delivery/`. That covers the app target, `JustLift.xcodeproj` (pbxproj + shared scheme), `Packages/JustLiftKit` (sources and tests), ADRs and docs, and the factory-integration commit `ea42206`, which touches `CLAUDE.md`, `factory/README.md`, `factory/stack.json`, `factory/stacks/docs-only.json`, `factory/tests/lib.sh` and `scripts/gate-fast.sh`.

Gate (run once): `scripts/gate-fast.sh` returned `{"passed":true,"tests":{"passed":85,"failed":0},"warnings":0}`, exit 0. The factory core tests (`factory/tests/run.sh`) were also run to check the `lib.sh` change: 102 passed, 0 failed.

## Findings
- **R-1 (minor)** `scripts/gate-fast.sh:17-18`
  - Problem: the pattern `'^. Test .+ passed after'` also matches the Swift Testing summary line ("Test run with N tests passed after ..."). The gate therefore reports one more test than really ran: 85 reported, but there are 84 `@Test` functions. In the implementation report it was 79 for 78 cases. On a failing run the summary line ("... failed after") also adds one to `failed`. Pass/fail is unaffected because it follows the `swift test` exit code, but the metrics are off.
  - Fix: leave summary lines out of both counts, e.g. `grep -E '^. Test .+ passed after' | grep -vc 'Test run with'` (and the same for `failed`). Alternatively, read the totals from the "Test run with N tests" line alone.
- **R-2 (minor)** `Packages/JustLiftKit/Sources/JustLiftKit/WeightInput.swift:46`, used at `Sources/JustLiftUI/Workout/EditSetView.swift:18`, `Workout/WorkoutScreenModel.swift:47`, `Workout/SetEntryView.swift:182`
  - Problem: AC-5 allows decimals with no step, so 41.25 kg is accepted (micro-plates). `text(forWeight:)` cuts field text to one decimal, which causes two problems:
    - Opening Edit Set on a 41.25 kg set pre-fills "41.2" (round-half-even). Pressing Save without touching anything quietly changes the stored weight.
    - The same rounding is used when pre-filling the next set's weight from the last set.
  - Fix: let the field text keep the precision that was entered, e.g. `fractionLength(0...2)` in `text(forWeight:)` (and in `DisplayFormat.number` if History should show it). Or decide in the product rules to round input to 0.1 at validation, and document that in AC-5.
- **R-3 (minor)** `Packages/JustLiftKit/Sources/JustLiftUI/Progress/ProgressDashboardView.swift:13`
  - Problem: every time `body` runs, the view maps all `CompletedWorkout` records to snapshots and recomputes the summary. That faults in and sorts every exercise and set of the whole history. It is fine at this slice's data sizes, but the cost grows with lifetime history on each re-render.
  - Fix: acceptable for now; track it as a follow-up. Options are to cache the summary in `@State`, recomputed in `.onChange(of: workouts.map(\.id))` or `.task(id:)`, or to compute from a lighter fetch.
- **R-4 (minor)** `docs/design-system.md:3` and `:28`
  - Problem: the doc says the tokens live in JustLiftKit (`DesignSystem` namespace) and the accent is an asset-catalog `AccentColor`. The implementation puts the tokens in `JustLiftUI/Support/Theme.swift` and defines the accent in code, because JustLiftKit must stay SwiftUI-free and `actool` fails for the simulator (implementation deviations 1 and 4). The doc is now out of date.
  - Fix: update both lines to point at `Theme.swift` and the code-defined accent, and keep the asset-catalog follow-up.
- **R-5 (minor)** `Packages/JustLiftKit/Sources/JustLiftUI/RootView.swift:8`
  - Problem: `@SceneStorage("selectedTab")` restores the last tab when the system restores the scene, e.g. after the app was terminated in the background. The app can then reopen on History or Progress, while AC-1 says Workout is selected by default when the app launches. A fresh launch is correct.
  - Fix: either accept this as standard state restoration (and note it against AC-1), or use `@State` with `AppTab.initial` so every launch opens on Workout.

No blocker or major findings. Areas checked:
- **Workout logic** (`ActiveWorkout`, `SetRules`, `WorkoutCompletion`, `WorkoutSession`):
  - Every mutation validates before it mutates.
  - Renumbering after delete is correct.
  - Completion drops exercises with no sets and clamps `endedAt >= startedAt`.
  - If saving fails, the active workout is kept.
- **SwiftData** (`SchemaV1`):
  - Inverse relationships are declared, with cascade delete rules from workout to exercise to set.
  - Explicit `order`/`number` fields are used, with sorted accessors.
  - `@Attribute(.unique) id` is set.
  - The container uses `cloudKitDatabase: .none`.
  - `Schema(versionedSchema:)` is combined with `JustLiftMigrationPlan`; there are no stages, which is correct for the first schema.
  - `save()` is explicit and rolls back on failure.
  - `historyDescriptor` is shared by `@Query` and the store, so the ordering under test is the ordering shown.
- **Swift 6 concurrency:** value types are `Sendable`. The session and store are `@MainActor` and use only the main context. The clock is `@Sendable`. Tests use a lock-guarded clock that is marked `@unchecked Sendable`, which is acceptable.
- **Size-class changes:**
  - All Workout presentation state (selection, drafts, errors, sheets, dialog) lives in `WorkoutScreenModel`, owned as `@State` by `WorkoutTabView`.
  - The sheets, dialog and alert are attached outside the compact/regular switch, so folding or unfolding keeps them.
  - Only `@FocusState` is lost, which the implementation notes acknowledge.

## Checks
- [x] Acceptance criteria satisfied: AC-1 to AC-15 and AC-17 are implemented and traced to tests. AC-16 and the screen-level parts of AC-13/14/15 still need QA's manual check (QA-1). That is a known limit of the toolchain, not a code defect.
- [x] Tests are meaningful, not tautological: boundaries, parameterized rejects with unchanged state, an on-disk reopen for AC-12, ordering through the real descriptor, and end-to-end QA cases. Nothing was weakened or removed. Gate is green.
- [x] No secrets, personal data, networking, analytics or logging code (grep for URLSession, Network, http, Analytics, print, Logger: none). JustLiftKit imports no SwiftUI, Charts or UIKit.
- [x] H3: protected paths are touched by commit `ea42206`: `CLAUDE.md`, `factory/README.md`, `factory/stack.json`, `factory/stacks/docs-only.json`, `factory/tests/lib.sh`, `scripts/gate-fast.sh`. The changes look correct and small: the profile moves to ios-swift, fixtures pin docs-only, and the new gate follows the factory-gate-v1 contract. Core tests stay green.
- [x] H4: `Packages/JustLiftKit/Package.swift` is new and is listed in `dependency_manifests`. It declares no external dependencies (Apple frameworks only), and no `Package.resolved` is committed.
- [x] Project file is sane:
  - objectVersion 77, synchronized `App` group, local package reference, both products linked.
  - iOS 18.0, iPhone only, Swift 6.0, bundle id `app.justlift.JustLift`, automatic signing with no team committed.
  - Shared scheme present, no xcuserdata committed.
  - The scheme's TestAction has no testables, which is consistent with ADR-0004 (host tests only).
- [x] Architecture impact classification is correct: `high` (new modules, platform target, new cross-cutting patterns), approved by the PO at H2. The actual diff matches that classification.

---
issue: 4
stage: architecture
impact: high   # low | high — high stops at H2 (see checklist)
---

# Architecture — #4 First vertical slice

> PO note: the module structure (thin app target + local package `Packages/JustLiftKit`),
> the technology (Swift, SwiftUI, SwiftData, Swift Charts, no third-party dependencies) and the
> platform constraints were pre-approved by the PO in session ("make technical decisions
> autonomously"). Impact is still classified honestly below: this slice creates the app's
> foundations, so several checklist items are necessarily "yes".

## Impact checklist (any "yes" => impact: high)
- [x] New module or change to module boundaries — creates the app target, the package and its two library targets (ADR-0001).
- [ ] Persistence schema change affecting shipped data (migration) — first schema, nothing shipped yet; `SchemaV1` is versioned for future migrations (ADR-0003).
- [ ] Reverses an accepted ADR — no ADRs existed.
- [x] Platform / minimum OS change — deployment target is iOS 18.0 (interim) instead of the iOS 27 product target, forced by the installed toolchain (ADR-0002).
- [x] New cross-cutting pattern (navigation, concurrency, persistence access) — TabView navigation, `@MainActor @Observable` session, SwiftData access via `@Query` + one store type (ADR-0001, ADR-0003).
- [ ] New external dependency (also flags H4) — none; Apple frameworks only.

New external dependency: none.

## Verified toolchain (orchestrator, this machine)
Xcode 16.1 (16B40), Swift 6.0.2, iOS 18.1 SDK only, macOS host 27.3, no XcodeGen/Tuist.
An iOS 18.0-target app built with Xcode 16.1 installs and launches on the iOS 27.3 "iPhone Duo"
simulator. `swift test` on the macOS host works with Swift Testing + SwiftData (in-memory).
`xcodebuild test` on simulators fails (test services do not connect) — therefore unit tests run
on the host and the app is verified by `xcodebuild build` + manual launch (`scripts/gate-fast.sh`).

## Design

### Repository layout
```
App/
  JustLiftApp.swift            @main; builds ModelContainer + WorkoutSession, shows RootView
  Assets.xcassets/             AppIcon, AccentColor
JustLift.xcodeproj/
  project.pbxproj              hand-written, objectVersion 77, PBXFileSystemSynchronizedRootGroup "App",
                               XCLocalSwiftPackageReference "Packages/JustLiftKit", products JustLiftKit + JustLiftUI
  xcshareddata/xcschemes/JustLift.xcscheme   shared scheme so `-scheme JustLift` is stable
Packages/JustLiftKit/
  Package.swift
  Sources/JustLiftKit/         domain + persistence (Foundation, SwiftData, Observation; NO SwiftUI)
  Sources/JustLiftUI/          SwiftUI views, Swift Charts, theme
  Tests/JustLiftKitTests/      Swift Testing, AC-2..AC-15, AC-17
  Tests/JustLiftUITests/       Swift Testing, AC-1 (tab model) + formatting smoke
```
Template for the pbxproj: the verified spike project (objectVersion 77, synchronized group,
local package reference). App build settings: `IPHONEOS_DEPLOYMENT_TARGET = 18.0`,
`TARGETED_DEVICE_FAMILY = 1`, `SWIFT_VERSION = 6.0`, `GENERATE_INFOPLIST_FILE = YES`,
`INFOPLIST_KEY_UILaunchScreen_Generation = YES`, all four orientations on iPhone (Duo unfolded may
rotate), `PRODUCT_BUNDLE_IDENTIFIER = app.justlift.JustLift`, automatic signing with no team
(gate builds with `CODE_SIGNING_ALLOWED=NO`).

### Package.swift (module manifest, exact shape)
```swift
// swift-tools-version: 6.0
import PackageDescription
let package = Package(
  name: "JustLiftKit",
  platforms: [.iOS(.v18), .macOS(.v15)],   // macOS only so `swift test` runs on the host
  products: [
    .library(name: "JustLiftKit", targets: ["JustLiftKit"]),
    .library(name: "JustLiftUI", targets: ["JustLiftUI"]),
  ],
  targets: [
    .target(name: "JustLiftKit"),
    .target(name: "JustLiftUI", dependencies: ["JustLiftKit"]),
    .testTarget(name: "JustLiftKitTests", dependencies: ["JustLiftKit"]),
    .testTarget(name: "JustLiftUITests", dependencies: ["JustLiftUI", "JustLiftKit"]),
  ]
)
```
Swift 6 language mode (tools 6.0 default), no `unsafeFlags`, no dependencies.

### JustLiftKit (domain + persistence) — files and types
| File | Types | Responsibility |
|---|---|---|
| `Exercise.swift` | `struct Exercise: Identifiable, Hashable, Sendable { id: String; name: String; equipment: Equipment }`, `enum Equipment { barbell, dumbbell, bodyweight }` | Library entry. `id` is a stable slug (`"squat"`, `"bench-press"`). |
| `ExerciseLibrary.swift` | `enum ExerciseLibrary { static let all: [Exercise]; static func exercise(id:) -> Exercise? }` | Fixed 10 exercises: Squat, Bench Press, Deadlift, Overhead Press, Barbell Row, Pull-up, Push-up, Dumbbell Bench Press, Dumbbell Curl, Romanian Deadlift. Code constant, read-only (AC-2). |
| `SetRules.swift` | `enum SetRules { static let weightRange = 0.0...999.9; static let repsRange = 1...99; static func validate(weightKg:reps:) throws(WorkoutError) }`, `func volume(weightKg:reps:) -> Double`, `func estimatedOneRepMax(weightKg:reps:) -> Double` | Validation (AC-5/6/7), volume = w x r (AC-8), Epley rounded to 0.1, r = 1 returns w (AC-14). Non-finite weights rejected. |
| `WeightInput.swift` | `enum WeightInput { static func parse(_ text: String, locale: Locale) -> Double?; static func parseReps(_ text: String) -> Int? }` | Locale-aware decimal parsing ("82,5" and "82.5"); returns nil for empty/garbage so the UI can disable "Log set" (AC-5, AC-16). |
| `ActiveWorkout.swift` | `struct ActiveWorkout: Sendable, Equatable { startedAt: Date; exercises: [ActiveExercise] }`, `struct ActiveExercise { exercise: Exercise; sets: [LoggedSet] }`, `struct LoggedSet: Identifiable { id: UUID; number: Int; weightKg: Double; reps: Int; var volume }` | Pure value model of the in-progress workout. Mutating methods: `addExercise(_:)` (idempotent, AC-4), `logSet(exerciseID:weightKg:reps:) throws(WorkoutError)` (append, number = count+1, AC-5/6/8), `editSet(exerciseID:setID:weightKg:reps:) throws(WorkoutError)` (AC-7), `deleteSet(exerciseID:setID:)` + renumber 1..n (AC-7), `removeExercise(id:)`. Computed `completedSetCount`, `totalVolume`, `canComplete` (≥ 1 set, AC-9). On any validation error the value is unchanged (throw before mutating). |
| `WorkoutError.swift` | `enum WorkoutError: Error, Equatable { invalidWeight, invalidReps, workoutAlreadyActive, noActiveWorkout, unknownExercise, unknownSet, noCompletedSets }` | Typed errors for tests and UI messages. |
| `WorkoutSnapshot.swift` | `struct WorkoutSnapshot: Sendable, Equatable { id: UUID; startedAt; endedAt; exercises: [ExerciseSnapshot] }`, `struct ExerciseSnapshot { exerciseID; exerciseName; sets: [SetSnapshot] }`, `struct SetSnapshot { number; weightKg; reps }` + computed `duration`, `totalVolume`, `exerciseCount` | Plain value representation of a completed workout: output of completion, input of progress/history math. Keeps calculations SwiftData-free and trivially testable. |
| `WorkoutCompletion.swift` | `extension ActiveWorkout { func completed(at end: Date, id: UUID = UUID()) throws(WorkoutError) -> WorkoutSnapshot }` | AC-9/AC-11: throws `noCompletedSets` if no sets; drops exercises with zero sets; `endedAt = max(end, startedAt)`. |
| `WorkoutSession.swift` | `@MainActor @Observable final class WorkoutSession { private(set) var active: ActiveWorkout?; init(store: WorkoutStore, now: @escaping @Sendable () -> Date = Date.init) }` | The single owner of the in-progress workout (in memory). `start()` throws `workoutAlreadyActive` (AC-3, single active workout), forwards add/log/edit/delete, `discard()` sets `active = nil` (AC-10; confirmation dialog is UI), `complete() throws` → `active.completed(at: now())` → `store.save(_:)` → `active = nil` (AC-11). If saving fails, `active` is kept so nothing is lost. |
| `Persistence/SchemaV1.swift` | `enum SchemaV1: VersionedSchema` containing `@Model final class CompletedWorkout { @Attribute(.unique) id: UUID; startedAt: Date; endedAt: Date; totalVolumeKg: Double; @Relationship(deleteRule: .cascade, inverse: \CompletedExercise.workout) exercises: [CompletedExercise] }`, `@Model CompletedExercise { order: Int; exerciseID: String; exerciseName: String; workout: CompletedWorkout?; @Relationship(deleteRule: .cascade, inverse: \CompletedSet.exercise) sets: [CompletedSet] }`, `@Model CompletedSet { number: Int; weightKg: Double; reps: Int; exercise: CompletedExercise? }`; top-level `typealias`es to the V1 classes | Persisted schema: completed workouts only. Explicit `order`/`number` fields because SwiftData to-many relationships are unordered; accessors `orderedExercises`, `orderedSets`. `totalVolumeKg` is stored (computed once at completion) for cheap History rows; `duration` is computed. `exerciseName` is a snapshot so history survives library renames. Mapping `init(snapshot:)` and `var snapshot: WorkoutSnapshot`. |
| `Persistence/JustLiftMigrationPlan.swift` | `enum JustLiftMigrationPlan: SchemaMigrationPlan { schemas = [SchemaV1.self]; stages = [] }` | Ready for future schema versions. |
| `Persistence/WorkoutStore.swift` | `@MainActor final class WorkoutStore { init(context: ModelContext); func save(_ s: WorkoutSnapshot) throws; func completedWorkouts() throws -> [WorkoutSnapshot] }`, `static func makeContainer(inMemory: Bool = false, url: URL? = nil) throws -> ModelContainer`, `extension CompletedWorkout { static var historyDescriptor: FetchDescriptor<CompletedWorkout> }` (sort `endedAt` descending) | The only code that writes SwiftData. `save` inserts and calls `context.save()` explicitly (no reliance on autosave, AC-12). `historyDescriptor` is used by both the History `@Query` and `completedWorkouts()`, so the ordering under test is the ordering shown (AC-13). |
| `ProgressCalculator.swift` | `struct ProgressSummary: Sendable, Equatable { workoutCount: Int; lifetimeVolumeKg: Double; exercises: [ExerciseProgress] }`, `struct ExerciseProgress: Identifiable { id: String (exerciseID); name; bestWeightKg; bestEstimatedOneRepMaxKg; trend: [TrendPoint] }`, `struct TrendPoint { date: Date (endedAt); estimatedOneRepMaxKg }`, `enum ProgressCalculator { static func summary(_ workouts: [WorkoutSnapshot]) -> ProgressSummary? }` | AC-14/15: returns `nil` for no workouts (UI shows empty state, no zero stats). Per exercise with ≥ 1 set: max weight, max e1RM, one trend point per workout (best e1RM in that workout), sorted chronologically. Exercises ordered by name; name taken from the most recent snapshot. |
| `DisplayFormat.swift` | `enum DisplayFormat { static func weight(_ kg: Double) -> String; static func volume(_ kg: Double) -> String; static func duration(_ t: TimeInterval) -> String }` | Locale-aware, unit "kg", at most 1 decimal; duration via `Duration.UnitsFormatStyle` (h/min). Pure, testable. |

Concurrency: value types are `Sendable`; `WorkoutSession` and `WorkoutStore` are `@MainActor`
and only use `container.mainContext`. No background contexts in this slice.

### In-progress workout behaviour (decision)
The active workout lives **only in memory** in `WorkoutSession` (value type `ActiveWorkout`). It is
not persisted, so it can never appear in History and needs no "draft" flag in the schema. It
survives tab switches, backgrounding and the Duo fold/unfold transition (same process, session is
owned by the `App` struct as `@State`), but is lost if the system or user kills the app — matching
the requirements' out-of-scope item. Revisit in a later issue (persisting a draft would be a schema
addition, not a migration of shipped data).

### JustLiftUI (presentation) — files
| File | Content |
|---|---|
| `RootView.swift` | `public struct RootView` — `TabView(selection:)` using the iOS 18 `Tab` API over `AppTab`; reads `WorkoutSession` from the environment. |
| `AppTab.swift` | `public enum AppTab: String, CaseIterable, Identifiable { case workout, history, progress }` with `title`, `systemImage` (`dumbbell`, `clock.arrow.circlepath`, `chart.line.uptrend.xyaxis`) and `static let initial = .workout` (AC-1). |
| `Workout/WorkoutTabView.swift` | No active workout: hero "Start workout" button. Active: `ActiveWorkoutView`. |
| `Workout/ActiveWorkoutView.swift` | Elapsed time (`TimelineView`), list of exercises with sets, swipe-to-delete set, tap set to edit, "Add exercise", "Complete" (disabled unless `canComplete`, AC-9), "Discard" with `confirmationDialog` (AC-10). |
| `Workout/ExercisePickerView.swift` | Library list; already-added exercises show a checkmark and are not duplicated (AC-4). |
| `Workout/SetEntryView.swift` | Weight + reps fields; numeric keyboards via `.numericKeyboard(.decimal / .number)` helper; "Log set" enabled only when `WeightInput` parses and `SetRules.validate` passes; inline error text otherwise (AC-5/6/7/16). Also used for edit. |
| `History/HistoryView.swift` | `@Query(CompletedWorkout.historyDescriptor)`; rows: date, duration, exercise count, total volume; `ContentUnavailableView` when empty (AC-13). |
| `History/WorkoutDetailView.swift` | Exercises in `order`, each set "number · weight kg × reps". |
| `Progress/ProgressDashboardView.swift` | `@Query` all completed workouts → `ProgressCalculator.summary` on their snapshots; `nil` → `ContentUnavailableView`, no chart (AC-15); otherwise overall stats + one card per exercise (AC-14). Named to avoid clashing with `SwiftUI.ProgressView`. |
| `Progress/ExerciseTrendChart.swift` | Swift Charts `LineMark` + `PointMark` of `trend` (date x e1RM). |
| `Support/Theme.swift` | Spacing scale, typography roles (rounded/monospaced digits for numbers), semantic colors from system materials so light/dark work automatically. Concrete values are the UX designer's call. |
| `Support/Adaptive.swift` | `enum LayoutWidth { compact, regular }` + `@Environment`-backed `layoutWidth` reading `horizontalSizeClass` under `#if os(iOS)` (macOS → `.regular`); `View.numericKeyboard(_:)` wrapping `.keyboardType` under `#if os(iOS)`; other iOS-only modifiers (`.navigationBarTitleDisplayMode`, `.listStyle(.insetGrouped)`) likewise go through tiny helpers. |

Because `swift test` compiles every package target for macOS, JustLiftUI must compile on macOS 15:
only APIs available on both iOS 18 and macOS 15 are used directly; iOS-only ones go through
`Support/Adaptive.swift`.

### Adaptive layout (compact vs expanded Duo)
- Mechanism: `horizontalSizeClass` (via `layoutWidth`), plus containers that adapt by themselves.
- Workout: compact = single `List`, exercise picker in a sheet. Regular (unfolded Duo) = `HStack`
  with the active workout list and the exercise library side by side (picker inline, no sheet);
  content constrained to a readable max width per column.
- History: `NavigationSplitView` (list + detail side by side when regular, collapses to a stack
  when compact) — no custom code needed.
- Progress: `LazyVGrid(columns: [GridItem(.adaptive(minimum: 320))])` for exercise cards → one
  column folded, two or more unfolded.
- Text uses Dynamic Type text styles only; numbers use `.monospacedDigit()`; no fixed heights, so
  nothing clips at large sizes. Colors are semantic → light and dark mode.

### Data flow
`JustLiftApp` → `let container = try WorkoutStore.makeContainer()` → `@State session =
WorkoutSession(store: WorkoutStore(context: container.mainContext))` → `RootView()
.environment(session).modelContainer(container)`.
Workout tab mutates `session` → `complete()` → `WorkoutStore.save` → SwiftData main context →
History/Progress `@Query` refresh automatically. Container creation failure is a fatal
programmer/environment error (`fatalError` with message) in this slice.

### Test strategy per AC
Host tests via `swift test` (Swift Testing, `@Test`/`#expect`, `@Suite` per file; test names
or `.tags`/comments carry the AC id). SwiftData tests run `@MainActor` with an in-memory
container, except AC-12 which uses an on-disk store in a temp directory.

| AC | Design element | Test |
|---|---|---|
| AC-1 | `AppTab`, `RootView` | `JustLiftUITests/AppTabTests`: `AppTab.allCases == [.workout, .history, .progress]`, `AppTab.initial == .workout`. Manual: launch on iPhone Duo simulator. |
| AC-2 | `ExerciseLibrary` | count in 8...12, ids unique and non-empty, names unique, `exercise(id:)` lookup; immutability is by construction (`static let`, no mutating API). |
| AC-3 | `WorkoutSession.start` | start sets `startedAt == now()` (injected clock) and zero exercises; second `start()` throws `workoutAlreadyActive` and leaves the first unchanged. |
| AC-4 | `ActiveWorkout.addExercise` | add then add again → one entry, order preserved. |
| AC-5 | `SetRules`, `logSet`, `WeightInput` | parameterized `@Test(arguments:)`: boundaries 0, 0.5, 999.9 accepted; -0.1, 1000, NaN, ∞ rejected; reps 1, 99 ok; 0, 100 rejected; rejected → workout `==` before; set numbers 1, 2, 3; parsing "82,5"/"82.5". |
| AC-6 | `logSet`, `volume` | weight 0, reps 10 accepted, counts in `completedSetCount`, volume 0. |
| AC-7 | `editSet`, `deleteSet` | invalid edit throws and leaves set unchanged; valid edit updates; delete middle of 3 → numbers 1, 2. |
| AC-8 | `LoggedSet.volume`, `totalVolume` | 100 kg × 5 = 500; workout total = sum. |
| AC-9 | `canComplete`, `completed(at:)`, `WorkoutSession.complete` | zero sets → throws `noCompletedSets`, store contains 0 workouts, session still active. |
| AC-10 | `WorkoutSession.discard` | after discard `active == nil`, store empty, `start()` allowed again. |
| AC-11 | `completed(at:)`, `WorkoutStore.save` | end time recorded, empty exercises dropped, `duration == end - start`, `totalVolumeKg` = sum; fetched record equals snapshot (in-memory container). |
| AC-12 | `makeContainer(url:)` | save via container A on temp file URL, release A, open container B on same URL, fetch → identical snapshots. |
| AC-13 | `historyDescriptor`, `DisplayFormat` | insert 3 workouts out of order → fetched newest-first by `endedAt`; detail sets in `number` order; empty → empty array. Row content: formatter unit tests (fixed `Locale(identifier: "en_US_POSIX")`). Empty state: manual. |
| AC-14 | `ProgressCalculator`, `estimatedOneRepMax` | Epley 100×5 = 116.7, r = 1 → w, rounding; best weight/e1RM per exercise; exercises without sets excluded; trend one point per workout, chronological, best-in-workout; workout count and lifetime volume. |
| AC-15 | `ProgressCalculator.summary` | `[]` → `nil`. View branch: manual. |
| AC-16 | `Adaptive.swift`, `Theme`, layouts | Manual checklist recorded by QA: iPhone Duo simulator folded/unfolded, light/dark, largest Dynamic Type, decimal pad on weight. Automated UI tests are not possible with this toolchain (simulator test services fail). |
| AC-17 | All of JustLiftKit | All rules above live in `JustLiftKit` (no SwiftUI import — reviewer checks); every AC-5..AC-15 has at least one test referencing its id. |

Gate: `scripts/gate-fast.sh` (= `swift test` + `xcodebuild build` for generic iOS Simulator).

### Xcode upgrade follow-up (iOS 27 product target)
The product targets iOS 27, but Xcode 16.1 only ships the iOS 18.1 SDK, so the deployment target is
18.0 for now (ADR-0002). Manual steps for the PO when ready:
1. Install Xcode 27 (Mac App Store, or https://developer.apple.com/download/applications/), keep it at `/Applications/Xcode.app`.
2. `sudo xcode-select -s /Applications/Xcode.app/Contents/Developer`
3. `sudo xcodebuild -license accept && xcodebuild -runFirstLaunch`
4. `xcodebuild -downloadPlatform iOS` (iOS 27 SDK + simulator runtime, if not bundled)
5. Verify: `xcodebuild -version` and `xcodebuild -showsdks | grep iphoneos27`.
Then a follow-up issue: set `IPHONEOS_DEPLOYMENT_TARGET = 27.0`, `platforms: [.iOS(.v27), .macOS(.v27)]`
(tools version as required), re-check whether `xcodebuild test` on the simulator works and, if so,
add simulator unit/UI tests to the gate, and adopt iOS 27-only APIs where useful.

## Technical assumptions taken autonomously
- Deployment target iOS 18.0 / macOS 15 (host tests only); iPhone-only device family.
- Two library targets (domain vs UI) instead of one, so business logic stays SwiftUI-free and testable.
- In-progress workout is memory-only; lost on app termination (out of scope per requirements).
- Weight stored as `Double` kg; inputs are bounded to 0...999.9 with ≤ 1 meaningful decimal, so binary floating point is adequate; display rounds to 0.1.
- Persisted sets store `exerciseID` + `exerciseName` snapshot (confirms the analyst's assumption).
- `totalVolumeKg` denormalized on `CompletedWorkout` (immutable after completion; editing completed workouts is out of scope).
- Trend uses the workout's `endedAt` as its date.
- Exercise list in Progress sorted alphabetically by name.
- Bundle id `app.justlift.JustLift`; no signing team committed.
- Shared scheme committed so `-scheme JustLift` works in the gate and CI.

## ADRs
All `proposed` because impact is high (pre-approved by the PO in session; the orchestrator decides the H2 checkpoint).
- `docs/adr/0001-module-structure.md` — thin app target + package with `JustLiftKit` (domain/persistence) and `JustLiftUI` targets; `@MainActor @Observable` session pattern.
- `docs/adr/0002-platform-and-toolchain.md` — iOS 18.0 interim deployment target with Xcode 16.1; iOS 27 after Xcode upgrade.
- `docs/adr/0003-persistence-swiftdata.md` — SwiftData, completed workouts only, versioned schema, memory-only active workout.
- `docs/adr/0004-testing-strategy.md` — host `swift test` with Swift Testing; app verified by simulator build + manual launch; hand-written `xcodeproj`.
- `docs/architecture.md` created.

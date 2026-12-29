---
issue: 4
stage: analysis
open_business_questions: 0
---

# Requirements — #4 First vertical slice of the Just Lift app

## Problem and outcome
A lifter wants to log a strength workout quickly in the gym, without an account or connectivity, and later review past workouts and see basic progress. This slice delivers the minimal end-to-end loop: pick exercises, start a workout, log sets (kg x reps), complete it, see it in History, and see initial Progress. Everything is stored on-device.

## Acceptance criteria
- **AC-1** Given the app launches, When the main screen appears, Then three tabs are shown in order: Workout, History, Progress, and Workout is selected by default.
- **AC-2** Given the exercise library, When it is listed, Then it contains a fixed predefined set of 8-12 common barbell/dumbbell/bodyweight exercises (e.g. Squat, Bench Press, Deadlift, Overhead Press, Barbell Row, Pull-up), each with a unique stable id and name, and users cannot add or edit exercises.
- **AC-3** Given no workout is in progress, When the user starts a workout, Then an active workout is created with a start time and zero exercises; only one active workout can exist at a time.
- **AC-4** Given an active workout, When the user selects an exercise from the library, Then it is added to the workout; adding an exercise already present does not duplicate it.
- **AC-5** Given an exercise in the active workout, When the user logs a set with weight w (kg) and reps r, Then the set is appended in order with a 1-based set number if w >= 0 and w <= 999.9 (decimals allowed, step 0.5 not enforced) and r is an integer 1..99; otherwise the set is rejected with no change to the workout.
- **AC-6** Given a weight of 0, When a set with reps >= 1 is logged, Then it is accepted (bodyweight set) and counts as a completed set with zero volume.
- **AC-7** Given a logged set, When the user edits or deletes it, Then the same validation as AC-5 applies to edits, and after deletion the remaining sets of that exercise are renumbered consecutively.
- **AC-8** Given a logged set, Then it is considered completed the moment it is logged (no separate check-off); a set's volume is weight x reps.
- **AC-9** Given an active workout with zero completed sets, When the user tries to complete it, Then completion is refused (nothing is saved); the user can instead discard it.
- **AC-10** Given an active workout, When the user discards it (after a confirmation), Then it and its sets are removed, nothing is persisted, and the app returns to the no-active-workout state.
- **AC-11** Given an active workout with at least one completed set, When the user completes it, Then it records an end time, exercises with zero sets are dropped, and the workout is persisted with SwiftData as completed, with duration = end - start and total volume = sum of set volumes.
- **AC-12** Given completed workouts were saved, When the app is relaunched (offline, no network), Then they are still present and unchanged.
- **AC-13** Given completed workouts exist, When History is opened, Then they are listed newest first by end time, each showing date, duration, exercise count, and total volume (kg); selecting one shows its exercises with every set (weight x reps). With none, an empty state is shown.
- **AC-14** Given completed workouts, When Progress is opened, Then per exercise (only those with logged sets) it shows: best weight (max weight among sets, kg), best estimated 1RM (Epley: w x (1 + r/30), rounded to 0.1 kg; for r = 1 it equals w), and a Swift Charts trend of the best estimated 1RM per workout over time (chronological). Overall it shows total workout count and total lifetime volume.
- **AC-15** Given no completed workouts, When Progress is opened, Then an empty state is shown with no chart and no zero-value statistics.
- **AC-16** Given the app is used in light mode, dark mode, and on compact and expanded (Duo) widths, When any screen is shown, Then it remains legible and usable (no clipped or inaccessible content); weight/reps entry works with the numeric keyboard.
- **AC-17** Given the core workout logic (validation, volume, 1RM, completion/discard rules, history ordering, progress aggregation), Then it is implemented as UI-independent code covered by unit tests that trace to AC-5 through AC-15.

## Out of scope
Backend/sync, authentication, subscriptions, social features, AI coaching, analytics SDKs, third-party dependencies, custom exercises, templates/programs, rest timers, pounds/unit switching, notes, body metrics, editing or deleting completed workouts, resuming across app kills of an unfinished workout (see assumptions), export/import, Apple Watch, widgets.

## Business questions for the PO
None open.

## Assumptions
- Decided autonomously per PO instruction for lightweight discovery.
- Unit is kilograms only; the weight limit and reps range in AC-5 are product defaults.
- Only completed workouts are persisted (per issue item 7). An in-progress workout may be kept in memory; whether it survives app termination is an architect decision, but if it does it must not appear in History. Architect to decide.
- Epley formula chosen for estimated 1RM; Progress uses best-per-workout points.
- The exercise library is a code-defined constant, not user data; stored sets reference exercise id plus name snapshot (architect to confirm).
- "Duo" means dual-screen/expanded width; architect/UX decide the adaptive layout mechanism.
- Date/time uses the device calendar and locale.
- Minimum iOS version and Xcode compatibility are architect concerns.

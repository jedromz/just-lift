---
adr: 0003
title: SwiftData persistence of completed workouts only, versioned schema
status: proposed
date: 2026-12-29
---

# ADR-0003: SwiftData persistence of completed workouts only, versioned schema

## Context
The app is offline-first with no backend. Requirements persist only completed workouts; the
exercise library is a code constant; editing completed workouts is out of scope; resuming an
unfinished workout after the app is killed is out of scope.

## Decision
- SwiftData, local store only (no CloudKit), via `WorkoutStore.makeContainer()`.
- `SchemaV1: VersionedSchema` with `CompletedWorkout` → `CompletedExercise` → `CompletedSet`
  (cascade delete). Explicit `order` / `number` fields because to-many relationships are unordered.
  Each exercise stores `exerciseID` plus an `exerciseName` snapshot. `totalVolumeKg` is stored at
  completion. `JustLiftMigrationPlan` lists `[SchemaV1]` with no stages yet.
- All writes go through `@MainActor WorkoutStore` using the main context with explicit `save()`.
  Reads in views use `@Query`; ordering descriptors are shared static properties so tests cover the
  exact query the UI uses.
- The in-progress workout is an in-memory value (`ActiveWorkout`) in `WorkoutSession`; it is never
  written to SwiftData, so it cannot leak into History or Progress.
- Calculations (history rows, progress) run on plain `WorkoutSnapshot` values mapped from models.

## Consequences
- An unfinished workout is lost if the app is terminated (accepted for this slice).
- Future schema changes add `SchemaV2` plus a migration stage.
- Domain logic is testable without SwiftData; persistence tests use in-memory or temp-file stores.

## Alternatives considered
- Persist the active workout with a status flag: survives kills, but every query must filter it
  and it adds schema surface now; deferred.
- Codable arrays of structs as a single attribute: fewer models, but weaker querying and known
  SwiftData quirks with composite arrays.
- Core Data / SQLite / files: SwiftData is mandated and sufficient.

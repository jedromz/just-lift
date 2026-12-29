---
adr: 0004
title: Host unit tests with swift test; app verified by simulator build
status: proposed
date: 2026-12-29
---

# ADR-0004: Host unit tests with swift test; app verified by simulator build

## Context
With Xcode 16.1 on this macOS, `xcodebuild test` fails on every simulator (test services do not
connect). `swift test` on the macOS host works with Swift Testing and SwiftData. No XcodeGen or
Tuist is installed and no third-party tools are allowed.

## Decision
- Unit tests use Swift Testing in package test targets (`JustLiftKitTests`, `JustLiftUITests`) and
  run on the host with `swift test`. XCTest is reserved for future UI/performance tests.
- The fast gate `scripts/gate-fast.sh` runs `swift test` and then `xcodebuild build` of the
  `JustLift` scheme for `generic/platform=iOS Simulator`.
- UI behaviour (tabs rendering, adaptive layouts, light/dark, numeric keyboard) is verified
  manually on the iOS 27.3 iPhone Duo simulator and recorded in the QA report.
- `JustLift.xcodeproj` is hand-written (objectVersion 77, `PBXFileSystemSynchronizedRootGroup`
  for `App/`, `XCLocalSwiftPackageReference` for the package) with a shared `JustLift` scheme.

## Consequences
- Fast, deterministic tests; the package must compile for macOS 15 (see ADR-0001).
- No automated UI tests until the toolchain is upgraded (ADR-0002 follow-up).

## Alternatives considered
- Simulator-hosted XCTest/Swift Testing: not working with the installed toolchain.
- XcodeGen/Tuist project generation: extra dependency, not installed.

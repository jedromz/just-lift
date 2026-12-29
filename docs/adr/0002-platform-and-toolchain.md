---
adr: 0002
title: Interim iOS 18.0 deployment target with Xcode 16.1
status: proposed
date: 2026-12-29
---

# ADR-0002: Interim iOS 18.0 deployment target with Xcode 16.1

## Context
The product targets iOS 27 on iPhone Duo (folded and unfolded). The installed toolchain is
Xcode 16.1 / Swift 6.0.2 with only the iOS 18.1 SDK; an iOS 27 deployment target cannot be built.
A spike verified that an iOS 18.0-target app built with Xcode 16.1 installs and launches on the
iOS 27.3 "iPhone Duo" simulator. The PO asked to continue implementation if an upgrade is needed.

## Decision
- `IPHONEOS_DEPLOYMENT_TARGET = 18.0`; package `platforms: [.iOS(.v18), .macOS(.v15)]` (macOS only
  for host tests). iPhone only (`TARGETED_DEVICE_FAMILY = 1`). Swift 6 language mode.
- Only iOS 18-era APIs are used. Duo support relies on size classes and adaptive containers, not
  on any Duo-specific API.
- Follow-up issue after the PO installs Xcode 27: raise targets to iOS 27, re-evaluate simulator
  testing, adopt iOS 27 APIs where useful. Manual upgrade steps are in
  `docs/delivery/4-first-vertical-slice/02-architecture.md`.

## Consequences
- The app runs on iOS 18+ devices too; nothing iOS 27-specific is available yet.
- Raising the target later is a build-setting change plus a review of deprecated APIs.

## Alternatives considered
- Block until Xcode 27 is installed: rejected by the PO's instruction to continue.
- Target iOS 17: unnecessary; iOS 18 gives the `Tab` API and current SwiftData.

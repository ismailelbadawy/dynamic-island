# 0001: Clean Architecture enforced by SwiftPM modules

- Status: Accepted
- Date: 2026-12-18

## Context
The engineering phase follows Clean Architecture and Clean Code. Layer rules that only live in conventions erode over time.

## Decision
Each layer is its own SwiftPM target: `Domain`, `Application`, `Infrastructure`, `UI`, and the composition root `DynamicIslandApp`. Target dependencies only point inward, so the compiler rejects a forbidden import.

## Consequences
- Domain and Application stay testable without AppKit or SwiftUI.
- New capabilities follow the port (Domain) → adapter (Infrastructure) → use case (Application) → wiring (CompositionRoot) path.
- Slightly more boilerplate (`public` APIs across modules).

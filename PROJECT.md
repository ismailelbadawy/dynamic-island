# DynamicIsland: Project Guide

A Dynamic Island for macOS: a menu-bar agent app (no Dock icon) that shows a live, interactive island at the top-centre of the screen.

This document defines **how the product is developed, built, released and validated**. Product decisions are not recorded here up front. They come out of the design sprint and are written into the templates linked below.

| | |
|---|---|
| Product name | DynamicIsland |
| Bundle ID | `com.ismailelbadawy.dynamic` |
| Platform | macOS 15 Sequoia and later |
| App style | Agent app (`LSUIElement`): island overlay + menu-bar item |
| Language / build | Swift 6, Swift Package Manager |
| Architecture | Clean Architecture: Domain / Application / Infrastructure / UI / App |
| Tests / formatting | Swift Testing, swift-format |
| Versioning | SemVer `MAJOR.MINOR.PATCH`, git tag `vX.Y.Z`, build number = commit count |
| Distribution | Notarized DMG on GitHub Releases |
| Signing | Developer ID Application + notarization (keychain profile) |
| Updates | Sparkle 2, feed = latest release asset `appcast.xml` |
| CI | None. Build and release run from local scripts. |
| Repository | https://github.com/ismailelbadawy/dynamic-island (public) |
| License | MIT, © Ismail El Badawy |

---

## Product development lifecycle

```
 ┌──────────────┐   ┌──────────────┐   ┌──────────┐   ┌────────────────────┐
 │ 1. Develop   │──▶│ 2. Build     │──▶│ 3.Release│──▶│ 4. Test hypothesis │
 │ Design Sprint│   │ Clean Arch + │   │ DMG +    │   │ measure, learn,    │
 │ (Knapp)      │   │ Clean Code   │   │ Sparkle  │   │ decide             │
 └──────────────┘   └──────────────┘   └──────────┘   └─────────┬──────────┘
        ▲                                                        │
        └──────────────────────── loop ──────────────────────────┘
```

Each loop iteration has a number (`NN`). Its artifacts live in:

- `docs/sprints/NN-<name>.md`: sprint record (copy [docs/sprints/TEMPLATE.md](docs/sprints/TEMPLATE.md))
- `docs/experiments/NN-<name>.md`: hypothesis and results (copy [docs/experiments/TEMPLATE.md](docs/experiments/TEMPLATE.md))
- `docs/adr/NNNN-<title>.md`: architecture decisions made while building (copy [docs/adr/TEMPLATE.md](docs/adr/TEMPLATE.md))

### Phase 1: Develop the product (Design Sprint, Jake Knapp's *Sprint*)

Five days, one Decider, a team of about 7 or fewer, and a time-boxed path from a big problem to a tested prototype.

| Day | Goal | Output (record in the sprint doc) |
|---|---|---|
| **Mon: Map** | Agree on the long-term goal; list sprint questions; map the customer journey; Ask the Experts (How Might We notes); pick a target | Long-term goal, sprint questions, map, HMW notes, target customer + moment |
| **Tue: Sketch** | Lightning demos; four-step sketch (notes, ideas, Crazy 8s, solution sketch) | Solution sketches |
| **Wed: Decide** | Art museum, heat map, speed critique, straw poll, Decider supervote; storyboard | Winning solution(s), storyboard |
| **Thu: Prototype** | Build a realistic facade: just enough to test (Figma or a throwaway SwiftUI build) | Prototype + interview script |
| **Fri: Test** | Five 1:1 customer interviews; team watches and notes patterns | Interview findings, patterns, answers to the sprint questions |

**Exit criteria:** the sprint questions are answered (yes/no/unclear), and the Decider has chosen what to build. That choice becomes one or more **testable hypotheses** in an experiment doc *before* engineering starts.

### Phase 2: Build the engineering (Clean Architecture + Clean Code)

#### Module graph

Dependencies only point inward. The compiler enforces this through SwiftPM target dependencies in [Package.swift](Package.swift).

```
DynamicIslandApp (composition root, AppKit lifecycle, Sparkle)
   ├── UI ──────────────┐   SwiftUI views + @Observable view models
   ├── Infrastructure ──┤   Adapters to macOS APIs / other apps (implement Domain ports)
   │                    ▼
   └──────────────▶ Application ──▶ Domain
                    use cases        entities, value objects, ports (protocols)
```

| Module | Contains | May import |
|---|---|---|
| `Domain` | Entities, value objects, business rules, ports (protocols) | Swift stdlib only |
| `Application` | Use cases that orchestrate domain objects through ports | `Domain` |
| `Infrastructure` | Port implementations (system frameworks, persistence, networking) | `Application`, `Domain`, Apple frameworks |
| `UI` | SwiftUI views, view models (call use cases) | `Application`, `Domain`, SwiftUI |
| `DynamicIslandApp` | `main`, `AppDelegate`, window/panel setup, wiring in `CompositionRoot`, Sparkle | everything |

Rules:
- `UI` and `Infrastructure` never import each other. They only meet in `CompositionRoot`.
- A new external capability means: a **port** in `Domain`, an **adapter** in `Infrastructure`, a **use case** in `Application`, wired in `CompositionRoot`.
- Every use case and view model has unit tests that use stub ports (see `Tests/`).
- Record significant decisions as ADRs in `docs/adr/`.

#### Clean Code conventions

- Intention-revealing names; no abbreviations except well-known ones (`URL`, `ID`).
- Small functions that do one thing at one level of abstraction.
- Types have a single responsibility; depend on protocols, not concrete types, across layers.
- No force-unwraps or `try!` (enforced by `.swift-format`).
- Comments explain *why*, not *what*.
- Boy Scout rule: leave code cleaner than you found it.
- Before every commit: `scripts/format.sh && scripts/lint.sh && scripts/test.sh`.

### Phase 3: Release

Releases are cut locally from `main` with `scripts/release.sh X.Y.Z` (see [Releasing](#releasing)). SemVer:
- **MAJOR**: incompatible change to behaviour users rely on
- **MINOR**: new, backwards-compatible capability (typically a new validated feature)
- **PATCH**: fixes

Every release that ships an experiment links to its experiment doc in the GitHub release notes.

### Phase 4: Test the hypothesis and loop

For each experiment doc:
1. **Hypothesis**: *We believe that [building X] for [these users] will result in [this outcome]. We will know we are right when we see [this measurable signal].*
2. **Method + success threshold**: decided *before* release.
3. **Results**: collected after release for the agreed duration.
4. **Decision**: persevere / pivot / kill, with reasoning. The decision feeds the next sprint's long-term goal and sprint questions.

---

## Repository layout

```
.
├── Package.swift              SwiftPM manifest (modules = architecture layers)
├── VERSION                    Current SemVer version
├── Sources/
│   ├── Domain/
│   ├── Application/
│   ├── Infrastructure/
│   ├── UI/
│   └── DynamicIslandApp/
├── Tests/                     One Swift Testing target per layer
├── Resources/                 Info.plist template, entitlements
├── Config/
│   ├── app.env                       Non-secret config (committed)
│   └── release.local.env.example     Signing/notary config template (copy, git-ignored)
├── scripts/                   Build, test, format, run, release
└── docs/
    ├── sprints/               Design sprint records
    ├── experiments/           Hypotheses and results
    └── adr/                   Architecture decision records
```

## Scripts

| Script | Purpose |
|---|---|
| `scripts/bootstrap.sh` | Check tools, resolve packages, create `Config/release.local.env` |
| `scripts/build.sh [debug\|release]` | Build and assemble `build/<config>/DynamicIsland.app` (release = universal arm64 + x86_64) |
| `scripts/run.sh` | Build debug and launch |
| `scripts/test.sh` | Run all unit tests |
| `scripts/format.sh` | Format sources with swift-format |
| `scripts/lint.sh` | Strict swift-format lint |
| `scripts/sparkle-keys.sh` | Create/show the Sparkle EdDSA key (private key stays in your keychain) |
| `scripts/notary-setup.sh` | Store notarization credentials as a keychain profile |
| `scripts/release.sh X.Y.Z` | Full release (see below) |

## Releasing

### One-time setup

1. Install a **Developer ID Application** certificate in your login keychain (`security find-identity -v -p codesigning`).
2. `cp Config/release.local.env.example Config/release.local.env` and set `DEVELOPER_ID_APPLICATION` and `NOTARY_KEYCHAIN_PROFILE`.
3. `scripts/notary-setup.sh`: stores Apple ID / Team ID / app-specific password under that profile.
4. `scripts/sparkle-keys.sh`: paste the printed public key into `SU_PUBLIC_ED_KEY` in `Config/app.env` and commit it. **Back up the private key** (`generate_keys -x <file>`): without it, existing users can't receive updates.

### Each release

```sh
scripts/release.sh 1.2.3
```

It: checks preconditions (on `main`, clean tree, tag unused, credentials present) → lint + tests → bumps `VERSION` and commits → builds a universal app signed with hardened runtime → notarizes + staples the app → builds, signs, notarizes and staples `DynamicIsland-1.2.3.dmg` → generates `appcast.xml` → tags `v1.2.3`, pushes, and creates the GitHub release with the DMG and `appcast.xml`.

Installed apps check `https://github.com/ismailelbadawy/dynamic-island/releases/latest/download/appcast.xml` for updates.

## Decisions log (project setup)

| Decision | Choice |
|---|---|
| Project tool | Swift Package Manager |
| Min macOS | 15 Sequoia |
| Distribution | GitHub Releases (DMG) |
| Signing | Developer ID + notarization |
| Notary credentials | Keychain profile |
| Versioning | SemVer |
| Auto-update | Sparkle, appcast as latest-release asset |
| CI | Local scripts only |
| App style | Agent app (no Dock icon) |
| Code tools | Swift Testing, swift-format |
| Layers | Domain / Application / Infrastructure / UI / App |
| License | MIT |
| Sprint content | Empty templates, filled in during the first sprint |

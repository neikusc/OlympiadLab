# Implementation Plan — OlympiadLab Version 1.0

**Spec Kit identifier** — `001-olympiad-practice`  
**Date** — 2026-12-06  
**Input** — [Version 1.0 spec](spec.md), [named profiles](../002-named-student-profiles/spec.md), [multiple-choice submissions](../003-multiple-choice-submissions/spec.md), and the [constitution](../../.specify/memory/constitution.md).

## Summary

Build a native, offline-first SwiftUI app for mathematical practice on macOS. Implement portable Swift domain and assessment logic, versioned SQLite learning storage, validated folder-based content, and Swift Charts dashboards. This product plan covers both supplemental specifications. PlayBreak integration, iPadOS delivery, and additional subjects remain outside Version 1.0. See [research](research.md) for decisions and the policy questions still open.

## Technical Context

| Area | Decision |
| --- | --- |
| Development environment | Observed macOS 26.5.2 on arm64, Xcode 26.6, Swift 6.3.3, and macOS and iOS simulator SDKs 26.5. The workspace contains Spec Kit and contest archives, with no application target or detected Git checkout. OlympiadLab 1.0 is greenfield with no prior production app, store, records or signing identity. |
| Language and deployment | Swift 6, macOS 15 minimum. Build reusable packages with an iPadOS 18 compatibility target for compilation only. Test the minimum macOS runtime separately from the observed host. |
| Native frameworks | SwiftUI, Swift Charts, Foundation, AppKit for lifecycle and platform adapters, WebKit for restricted math rendering, SQLite3, Security, CommonCrypto, and CryptoKit. |
| Data | App Sandbox Application Support contains versioned learning records and managed immutable content assets, independent of the executable. User-selected folders are import and backup boundaries. |
| Testing | Swift Testing for domain and store tests. XCTest/XCUITest for macOS integration and UI. Temp directories, explicit test clocks, and synthetic content keep verification offline and isolated. |
| Scale and performance | One local installation with multiple student profiles. Commit student actions before acknowledgement. Keep file validation and analytics off the main actor, load assets on demand, and test 30-question views and a populated multi-profile upgrade fixture. |
| Build and release | One Xcode project, shared app scheme, and one local Swift package. Establish production schema and signed identity in 1.0. Preserve the container and identity across later releases and retain representative 1.0 fixtures. Add no third-party dependencies in the initial plan. |

## Constitution Check

Gates reviewed at design entry and after the Phase 1 artifacts. The design satisfies the gates below. The approved remediation decisions are incorporated into the requirements, contracts and tasks.

| Principle | Design and release evidence |
| --- | --- |
| I. Educational accuracy | Exact grading and declared approximations, reviewed fixture content, reproducible rule-based mastery and readable explanations. |
| II. Student experience | One problem in focus, keyboard and VoiceOver coverage, scrollable layout, image enlargement, accessible charts and semantic math. |
| III. Persistence | Stable IDs and immutable revisions. Verify complete recovery packages, encrypted export and restore, and synthetic migration failures in 1.0. Verify actual supported prior release updates on every subsequent release. |
| IV. Modular architecture | Domain and use cases compile without desktop UI or storage frameworks. Native adapters provide platform services. |
| V. Configuration | Validate typed policies, capture attempt settings and rules at start, and preserve historical calculations. |
| VI. Content independence | External manifest and figures, local validation and source provenance, stable references after revision or retirement. |
| VII. Reliability | Automated scoring, timing, interruption, progress, and migration tests, with measurable end-to-end checks. |
| VIII. Privacy | Local role checks and isolated developer stores. No network entitlement, account service, or telemetry. |
| IX. Incremental development | Work in testable slices from synthetic fixtures through recovery and charts. Trace acceptance to all three specifications. |
| X. Governance | No planned deviations. Destructive store changes require the applicable approval and verified backups. |

## Project Structure

### Documentation

```text
specs/001-olympiad-practice/
├── plan.md
├── research.md
├── data-model.md
├── contracts/
│   ├── test-content.md
│   └── local-workflows.md
└── quickstart.md
```

### Proposed source layout

```text
OlympiadLab.xcodeproj
App/OlympiadLab/                   # SwiftUI scenes, lifecycle, Charts, composition
Packages/OlympiadKit/
├── Sources/
│   ├── OlympiadCore/              # Models, use cases, assessment, repository ports
│   ├── OlympiadPersistence/       # SQLite, migration, and backup adapters
│   └── OlympiadContent/           # Manifest decoding, validation, managed assets
└── Tests/
    ├── OlympiadCoreTests/
    ├── OlympiadPersistenceTests/
    └── OlympiadContentTests/
Tests/OlympiadLabUITests/          # App workflows and accessibility
Tests/Fixtures/                    # Original content and synthetic historical stores
```

The native app composes the three package targets and supplies platform adapters. Core owns the subject, test, answer, and assessment types and port interfaces. Persistence and Content depend on Core. Content publication uses a transactional port, so UI and storage details stay outside the parser. Implement math as the first subject with subject-scoped topics and tests. Add an assessment strategy boundary at the point where alternatives actually differ.

## Delivery Sequence

1. **Foundation** — Bootstrap the project, app container, portable packages, profile authorization, and original fixtures. Implement store initialization and complete recovery packages before destructive migration support. Qualify synthetic migrations and record the 1.0 compatibility baseline.
2. **Official testing** — Validate and publish test folders. Implement selection, clear problem presentation, exact grading, one-submit multiple choice, pause and recovery, and immutable finalization. Gate official selection on revision-specific mathematical approval. Qualify atomic selection, deadline expiry and restart durability.
3. **Learning and reporting** — Add badge presentation, review/hints, parent solutions, ratings/mistakes, mastery and Swift Charts dashboards. Use approved metrics, badge thresholds and review rules.
4. **Release qualification** — Exercise backup/restore with edited and retired content, crash scenarios, restricted roles, offline rendering, and the reference production fixtures. Confirm supported runtime coverage. Later releases must also qualify replacement of actual supported prior releases.

Each slice uses the [data model](data-model.md), [content contract](contracts/test-content.md), [local workflow contract](contracts/local-workflows.md), and [quickstart acceptance matrix](quickstart.md).

## Complexity Tracking

No constitutional deviations identified.

# Quickstart Validation — OlympiadLab Version 1.0

Use the shared Xcode scheme and isolated original fixtures to reproduce the checks below. See the repository [README](../../README.md) for local installation, importing tests, and backing up learning data.

## Implementation validation

- Host and toolchain were Apple silicon, macOS 26.5.2 (25F84), Xcode 26.6 (17F113), and Apple Swift 6.3.3. The portable Core module compiled and Content and Persistence type-checked for `arm64-apple-ios18.0-simulator` using iPhoneSimulator SDK 26.5.
- The Swift package suite passed 42 cases, including grade eligibility, exact numeric boundaries, single-choice submission, quotas, capped clock rollback, paused closure, badges, mastery, revision approval, concurrent start retries, durable settings, cross-profile denial, rollover recovery, migration and encrypted restore.
- The native macOS suite passed three cases. It launched a fresh isolated workspace, verified student denial of protected actions, and used the actual parent and student UI to stage and approve a sample, change a multiple-choice selection without submitting it, submit once, and open the finalized result in review.
- The local Release bundle is `arm64`, targets macOS 15, and uses ad hoc signing. Signature inspection verifies App Sandbox and user-selected file access, with network and debugging entitlements absent.
- The approved-test integration test submits and pauses a test, reopens the SQLite store, resumes on the next day, finalizes and reviews it, and restores it alongside another paused profile. The [schema 1 fixture](../../Tests/Fixtures/Compatibility/README.md) independently verifies opening the captured database and recovering its historical figure references.
- Device-local parent recovery requires an independent recovery code and macOS authentication. Immutable revision assets are digest-addressed within the SQLite snapshot so backup and restore can verify and switch the entire record set atomically. Synthetic content is staged pending review.

### Release qualification still open

- Run the full acceptance matrix, including the offline walkthrough, minimum macOS 15 layout and VoiceOver, actual system sleep and clock changes, native credential recovery, and interrupted or canceled restores. Automated simulations cover portions of these scenarios.
- Validate installation replacement in an isolated account using the intended production signing identity. Version 1.0 has a captured synthetic schema 1 database and content. Publisher-signed replacement and production release acceptance still require the release environment.
- The remaining [implementation tasks](tasks.md) include manual qualification and broader app-level or fault-injection regressions. The implementation proceeded under the approved reviewer-checklist override.

| Evidence still needed | Open tasks |
| --- | --- |
| Expanded authorization, timed and interrupted transactions, restore and compatibility cases | T006, T007, T023, T024, T043, T046, T047 |
| Selection and finalization UI, dashboard projections and minimum-size math rendering | T015, T035, T039 |
| End-to-end walkthroughs for testing, recovery, review, badge progression, charts, content readability, and offline protected operations | T022, T027, T030, T033, T037, T042, T045 |
| Release qualification, publisher-signed replacement and release disposition | T049, T050 |

## Environment

- Use the selected Xcode with the macOS SDK and Swift 6 language mode. Have a macOS 15 runtime available for floor validation and a current macOS runtime for normal development.
- Run qualification against an isolated student store and a stable, signed app identity. Version 1.0 is greenfield. Run synthetic migration and recovery in an isolated account and preserve representative 1.0 database and content fixtures. For every subsequent release, replace each supported prior signed app in an isolated account and preserve its container.
- Use original validated fixtures. Include a 25-question set for each grade from 3 to 8, a mixed-answer test, folders with eligible and exhausted examples, 19- and 20-question gold boundary cases, two same-name profiles, and versioned question-bank and database fixtures. Leave purchased and computing archives outside the fixture bundles.

From the repository root, check the environment.

```sh
xcodebuild -version
swift --version
xcrun --sdk macosx --show-sdk-version
xcrun --sdk iphonesimulator --show-sdk-version
```

After project bootstrap, run the proposed build and test entry points.

```sh
swift test --package-path Packages/OlympiadKit
xcodebuild -project OlympiadLab.xcodeproj -scheme OlympiadLab -destination 'platform=macOS' build
xcodebuild -project OlympiadLab.xcodeproj -scheme OlympiadLab -destination 'platform=macOS' test
```

On the minimum macOS runtime, run the same suite and check the UI with assistive technologies. After a package scheme is available, use Xcode to compile the reusable package targets against the iPadOS 18 simulator deployment target. The iPadOS probe is a compatibility check of those targets.

## Acceptance matrix

| Finding | Validation scenario and expected result |
| --- | --- |
| C1 | Qualify a synthetic populated migration in 1.0 and preserve a representative signed release fixture with its store and assets. In later releases use actual supported prior-release fixtures and compare records and references after replacement. |
| C2 | Inject crashes immediately before and after answer and settings/rating/mistake acknowledgement, draft save at the two-second bound, completed navigation, and pause/resume persistence. Acknowledged values survive, scheduled draft and navigation bounds hold, and ordinary restarts do not add time or submissions. A detected clock rollback is handled by D1. |
| C3 | Import a staged revision with a structurally valid but wrong key. Pending and rejected packages are ineligible. A separately corrected and approved revision becomes selectable only after the review record is committed. A historical attempt still reads the prior approved revision. |
| C4 | For a destructive migration, verify the package contains the database and historical assets before migration. Interrupt before and after marker activation, and verify a whole generation and exact historical references remain recoverable. |
| B1 | Rotate through three folders including an exhausted one. Restart, revise the catalog, cross midnight, change application time zone, and retry a completed test from the same day. Cursor and used dates persist, eligible days reset at midnight, no repeat ID is selected without permission, shared problems are allowed across tests, and duplicate IDs inside a test are rejected. |
| B2 | Advance a fake clock and manually sleep or close the app in both active and authorized paused states. An unattended run expires once, a recovered expired run finalizes before input, repeated finalization changes nothing, and a paused overnight run retains its time. |
| D1 | Restart active attempts after detected backward clock changes. Verify normal recovery keeps the deadline, positive recalculation below the cap is retained, 45 minutes caps longer tests, and a shorter configured duration caps shorter tests. Repeat recovery and verify one adjustment and unchanged submissions and quota. A graded attempt stays graded. |
| Closed paused attempt (C1 follow-up) | Pause, then interrupt an attempt whose captured policy disallows resumption. Recover twice and verify one terminal ungraded closure, retained submissions and quota, no result, awards, mastery or finalized review, and a new start available when quota and other rules allow. |
| B3 | Verify ordered copper, cumulative silver and gold, 19/20-question gold availability and configured thresholds that are unattainable. Check all four FR-034 ratios including zero denominators, mixed cohorts and repeats. Review every finalized item and confirm no official grade or badge changes. |
| B4 | With the app offline, confirm an export is password-encrypted and lacks device-local secrets. On same-device and fresh-install paths, reject unauthorized access and wrong passwords before activation. Test authenticated parent recovery where supported and failed recovery without erased records. |
| I1 | Change a single selected option multiple times, submit once and recover after restart. In a separate finalized run leave the selection as a draft. Observe one locked submission in the first run and an unattempted but reviewable problem in the second. |
| I2 | Compare exact signed numeric equivalents. Exercise 12 versus 13 digits for student inputs and keys, positive and negative ties, exact tolerance boundary and just outside it, zero denominator and malformed input. Invalid inputs consume nothing. |
| G1 | Save current settings and restart before starting a test. Change them after a start and verify the existing captured rules are unchanged. Reject an ineligible problem in both import and official selection. |
| G2 | Race and retry starts and finalization, including interruption around commit. Observe one attempt and quota/cursor advance and one complete result with all badge and mastery evidence. |
| G3 | Inspect the versioned generation and backup records and prove unsupported versions, mismatched integrity digests and missing or invalid file sizes are rejected before activation. |
| G4 | At 1024 × 768 logical points, verify default math text is at least 22 points, then enlarge to 200%. All math and figures remain accessible without clipping. Verify keyboard focus and VoiceOver labels for question navigation, feedback and completion without per-tick timer announcements. |
| G5 | Parameterize default eligibility for grades 3–8. With networking disabled, complete parent import, encrypted backup and restore and student practice and review. Run the task coverage matrix for all FR, NFR and SC identifiers. |

Continue running the original feature regressions for mastery thresholds and aging, same-name profile isolation, developer scratch stores, and math/figure formats. Compare dashboard projections to seeded records and observe student and parent walkthroughs. Use [local workflows](contracts/local-workflows.md), [test content](contracts/test-content.md), [tasks](tasks.md) and the [spec](spec.md) to track outcomes.

# Technical Research — OlympiadLab Version 1.0

## Toolchain and platform

**Decision** — Use the installed Xcode 26.6 and Swift 6.3.3 in Swift 6 language mode. Set macOS 15 as the deployment floor, with iPadOS 18 as the portable package compatibility floor.

**Rationale** — The requested UI and chart frameworks have native support. macOS 15 also supports the checked fixed-width arithmetic used by the numeric validator. A temporary Swift 6 probe typechecked SwiftUI, Swift Charts, WebKit, SQLite3, Int128, CommonCrypto, CryptoKit, Security, and LocalAuthentication for arm64 macOS 15 and iPadOS 18 simulator targets under the installed SDK. Actual minimum-version runtime and UI checks remain release evidence.

**Alternatives considered** — macOS 13 can show baseline charts, but would require a different arithmetic implementation. Targeting the installed macOS 26 only would exclude older systems without a feature dependency.

Sources [Swift Charts](https://developer.apple.com/documentation/charts) and [Swift Int128 proposal](https://github.com/swiftlang/swift-evolution/blob/main/proposals/0425-int128.md).

## Persistence and backups

**Decision** — Use system SQLite3 with a small serial Swift adapter and an initial rollback journal. Apply ordered schema migrations using `user_version`, enable foreign keys per connection, verify data at migration boundaries, and take SQLite-managed snapshots. Use immutable assets on the same local store, coordinated with the catalog. Provide one complete recovery-package service shared by exports and migrations. Verify a package containing the database, historical revisions and assets before destructive migration. Restore or migrate a staged candidate and switch the active-generation marker only after validation. Retain the previous recoverable generation through activation. Use synthetic migration fixtures in greenfield 1.0 and preserve representative 1.0 database/content fixtures for subsequent real upgrades.

**Rationale** — SQLite makes constraints, joins, and historical snapshots explicit. The backup API captures committed data without relying on a filesystem copy of a live database. A serialized writer fits one local app and simplifies import, backup, and finalization ordering.

**Alternatives considered** — SwiftData supports versioned schemas and is suitable for simpler stores. Core Data supports mature migrations. Both require integration work for the coordinated content restore and authorization queries here. JSON-only storage would require custom multi-record transactions, migrations, and indexes. Preserve the rollback journal until measured concurrency justifies changing it.

Sources [SQLite backup](https://www.sqlite.org/backup.html), [SQLite PRAGMAs](https://www.sqlite.org/pragma.html), and [SwiftData migrations](https://developer.apple.com/documentation/swiftdata/schemamigrationplan).

## Content authoring and display

**Decision** — Import versioned JSON manifests with relative local assets via a SwiftUI folder picker. Use native SwiftUI for navigation and controls. Render app-generated, allowlisted MathML and tables in an offline, script-free WebKit view. Prefer native image display for validated raster figures.

**Rationale** — Structured content is reviewable, versionable, and independent of releases. Native controls preserve keyboard interaction. WebKit supplies fraction, exponent, and radical layout. Width-dependent measurement, scrolling, and VoiceOver behavior need a prototype on macOS 15. Prevent arbitrary loaded documents, navigation, script execution, and external asset requests. Carry textual equivalents for formulas and figures.

**Alternatives considered** — A custom equation layout engine adds typographic and accessibility work. Bundled MathJax or KaTeX adds JavaScript and a distribution dependency. PDF pages preserve source layout but are poor canonical question and answer records. Use static rendered references for verification only.

Sources [WebKit MathML changes](https://webkit.org/blog/13966/webkit-features-in-safari-16-4/), [WKWebView](https://developer.apple.com/documentation/webkit/wkwebview), and [App Sandbox](https://developer.apple.com/documentation/security/app-sandbox).

### Existing content inventory

| Resource | Planning disposition |
| --- | --- |
| [CEMC Grade 5/6 BCC](../../output/pdf/cemc-bcc-grade-5-6/README.md) | Ten 2017–2026 source folders contain PDFs and per-question figure indexes. This is computing content, outside Version 1.0 math scope, and its files lack canonical graded manifests. Use its layout as a reference. Preserve ownership and item-level terms before any future adaptation. |
| [2025 Math Kangaroo Grade 5/6](../../output/pdf/math-kangaroo-usa-grade-5-6/2025/README.md) | The staging JSON has 30 multiple-choice questions with text, PNG figures, and choice images. The answer key, worked solutions, and canonical metadata are incomplete. Keep the purchaser copy local. Source points and timing are historical metadata. It remains outside graded import until verified content and permission for the intended use are available. |
| Original test fixtures | Produce validated assets and keys for each supported grade and the default 25-question case. Add short, mixed-format, malformed, revised, and retired cases. Fixtures are independent of both archives and contain synthetic learning data. |

## Assessment, timing, and analytics

**Decision** — Parse supported numeric answers into reduced signed rationals with checked `Int128` arithmetic. Use the approved 12-digit bound per numeric component, excluding sign and separators. Count the digits in a decimal token together and apply the same grammar to student input and authored keys. Reject out-of-range or malformed values before consuming an attempt. Validate boundary fixtures and confirm the range is sufficient for release content. Apply rounding with the configured scale and ties away from zero or inclusive absolute tolerance only when disclosed by the captured problem revision. Use stable option IDs for choices.

**Rationale** — Equivalent exact forms compare without floating-point drift. Bounded components keep intermediate exact comparisons representable, including tolerance comparisons. Use separate rule evaluators for scoring, badges, and mastery. Record immutable official evidence. Compute mastery with integer half-points, unrounded level comparisons, stable deduplication, and an injectable grading calendar. Swift Charts consumes projections with labels and accessible text summaries.

**Alternatives considered** — Binary floating point cannot guarantee exact rational equivalence. A general symbolic engine and arbitrary-precision dependency are unnecessary for the specified input types. Charts should visualize approved metrics and derive no policy itself.

**Decision** — Persist UTC start and deadline, phase, and authorized pause/resume events. An absolute deadline counts active sleep and downtime. Use an injected clock and an awake expiry scheduler. Check the deadline at every official command and launch or wake. A pause stores remaining duration, and resumption shifts the deadline only by the authorized paused interval. Restore an expired active attempt by retry-safe finalization before accepting input. Compare wall time on recovery with the most recent durable observed reading. For a detected backward change before established expiry, active remaining time becomes the old deadline minus current wall time, clamped between zero and min(45 minutes, configured duration). Persist the new deadline, updated observation and adjustment event together so repeating the same recovery does not repeat the adjustment. Only detected regressions use this exception. A paused attempt keeps its frozen duration unless resumption is denied. In that case recover it as closed-ungraded, with submissions and quota retained.

**Rationale** — Process-local timer ticks cannot account for expiry behind a closed app or across reboot. Persisted deadlines are authoritative and independent of the application time zone used for daily quota and reporting. Commit an accepted answer and consumed allowance before acknowledgement, save drafts within two seconds and navigation by completion, and commit result, awards and mastery evidence together.

**Alternatives considered** — A suspending countdown omits sleep by design and does not meet the approved rule. A wall-clock expiry detached from persisted pause state loses legitimate pause time.

Source [Swift Charts](https://developer.apple.com/documentation/charts).

## Local authorization

**Decision** — Use explicit Student(profile ID), Parent, and Developer capabilities checked at each use-case boundary. Use separate app-local passphrases for student profiles and parent access with device-local, non-synchronizing Keychain storage and salted PBKDF2 verification. Apply rate limiting, clear unlocked state at relaunch and role switch, and keep private data out of diagnostics. Establish the first parent during trusted local setup. Require authenticated parent control or authorized operating-system authentication for parent recovery where available. Keep protected access locked and data intact if recovery is unavailable. Store no plaintext passwords. Require separate developer authorization and bind developer tools to a scratch store.

**Rationale** — The Mac account can be shared by siblings. OS user presence can help protect bootstrap and recovery, while profile-level authorization distinguishes children. The app threat model covers unauthorized app use under a shared Mac account, and relies on the OS account and sandbox boundary for filesystem access. Preserve the app’s signing and bundle identity. On restore, re-establish unavailable local credentials through the protected parent flow before opening restored profiles. Require existing or freshly established local parent authority and the correct backup password. Export no device-local secrets.

**Alternatives considered** — A profile picker alone grants visibility to siblings. OS owner authentication alone has shared-account ambiguity. Online identity adds external data handling and is outside scope.

Sources [Keychain Services](https://developer.apple.com/documentation/security/keychain-services), [device owner authentication](https://developer.apple.com/documentation/localauthentication/lapolicy/deviceownerauthentication), and [App Sandbox](https://developer.apple.com/documentation/security/app-sandbox).

## Approved analysis remediation

| Area | Decision and rationale |
| --- | --- |
| Baseline and compatibility | Version 1.0 starts with a new production identity and schema. Synthetic migrations test the mechanism now. Preserve representative release fixtures and require real supported-version regression for subsequent releases. |
| Encrypted backups | Use a versioned authenticated encryption envelope, CryptoKit AES-GCM for payload authentication and confidentiality, and a password-derived key using salted, versioned CommonCrypto PBKDF2 parameters. Use unique nonces and bounded chunks for large assets. Authenticate envelope and manifest metadata, reject password or integrity failures before activation and keep cleartext staging private and temporary. Internal pre-migration recovery packages remain inside protected storage. |
| Calendar and selection | Use persisted application time zone and stable folder/test IDs for selection order. Resume from the last persisted cursor after catalog changes. Apply a zone change at the next midnight in the previous zone, never re-opening a counted or earlier quota date. Mutate the attempt, quota, revision snapshot and cursor in one idempotent transaction. |
| Publication | Structural validation and recorded parent/developer mathematical approval are separate. Use Draft, Pending Review, Approved and Rejected for exact revisions. This makes third-party material reviewable without requiring a mathematical verification engine. |
| Reporting and review | Use FR-034 denominators, independent of mastery. Copper follows configured initial positions. All finalized problems are reviewable. Keep official scores and awards immutable and enforce the existing hint/parent solution boundaries. |
| UI validation | Qualify 1024 × 768 logical points, 22-point default math and 200% enlargement. Verify focus and accessible math or figures, and meaningful announcements with timer-tick narration suppressed. |

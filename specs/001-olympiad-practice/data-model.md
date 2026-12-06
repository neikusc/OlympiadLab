# Data Model — OlympiadLab Version 1.0

Logical design. The SQLite adapter owns physical schema details. Stable IDs have equality independent of display names, sort order, file paths, and content revision.

## Subjects and catalog

| Entity | Key fields and relationships | Invariants |
| --- | --- | --- |
| Subject and topic | Subject ID, topic ID, optional parent topic ID, names and revisioned labels | Math is the only enabled subject. Topic hierarchy cannot cycle or cross subjects. |
| Catalog group | Stable folder ID, catalog order, active test membership | Display and filesystem names are irrelevant to identity. Profile rotation refers to the folder ID. |
| Test revision | Stable test ID, revision, group reference, subject, eligible grades, title, ordered problem revision IDs, source metadata | One published revision may be current. History pins exact revision. No automatic truncation or assembly. |
| Problem revision | Stable problem ID, revision, grade applicability, statement blocks, figure references, option IDs and labels, answer rule, topic assignments, difficulty, hints, solution, provenance | Content and accepted rule stay immutable after publication. Choices use unique option IDs and one accepted ID. |
| Content approval | Revision ID, state, reviewer ID, reviewed at, decision | Draft → Pending Review after structural validation, then Approved or Rejected by an authorized parent or developer. A changed revision enters as Draft. An earlier approved revision referenced by history is retained. |
| Asset | Content digest, media type, byte count and storage location under the managed store | Immutable and resolvable by digest. No cleanup while a retained revision or backup depends on it. |

## Profiles, configuration, and official tests

| Entity | Key fields and relationships | Invariants |
| --- | --- | --- |
| Profile | Stable local profile ID, display name, disambiguator, optional parent-set grade | Multiple profiles may share a name. No official start before a valid grade and authorized profile selection. |
| Local credentials | Role and optional profile ID, local verifier, rate-limit state | Private device-local security data. Access is never inferred from the profile name or restored learning records. |
| Parent settings | profile ID, current settings | Persist before save acknowledgement. Current settings and captured rules are distinct. |
| Application calendar | application time zone, pending time zone | Installation-wide. Changes do not re-open an already-used or earlier quota date. |
| Rules snapshot | Snapshot ID, profile, approved settings, grading and reward rule version, calendar policy version | Append-only. An attempt captures one snapshot at start. |
| Start and rotation | Profile ID, start event ID, date key, folder ID, selection cursor, selection reference, start request ID | Transaction updates rotation and quota only when a new official attempt commits. Resumption uses the same attempt ID. |
| Official attempt | Attempt ID, profile ID, exact test revision, original grade, rules snapshot, phase, started at, deadline, last observed wall time, pause/resume events, clock adjustment events, navigation cursor, terminal cause | Ordered question membership is fixed at start. At most one official result per attempt. Closed-ungraded is terminal without a result. |
| Attempt question | Attempt ID, position, exact problem revision, draft, applicable limit, persisted timing evidence as needed | Multiple choice limit is one. For numeric questions use the captured setting. The durable submission ledger determines consumption and official answered status. |
| Official submission and result | Submission ID, attempt question, accepted ordinal, canonical answer, correctness, timing evidence. Result captures score, terminal cause, grading time and rule version | Invalid input creates no official submission. An accepted submission and consumption commit together. Final score counts distinct solved questions. Historical recalculation never rewrites records. |
| Badge award | Profile, attempt, badge kind, awarded time, captured threshold and eligibility evidence | Unique per attempt and kind. Multiple kinds can coexist. Short tests can still produce other awards. |
| Review and reflection | Profile, source attempt and question, review submissions, hint levels, personal difficulty rating, mistake categories and notes | Review writes stay separate from official submission/result/award tables. Parent solution access and hints are separately authorized. |
| Mastery assessment | Profile, topic, evaluation and window dates, rule version, eligible test/problem counts, weighted evidence, level | Only the earliest qualifying occurrence of a stable problem in the window can contribute to that topic. Deduplicate parent rollups. Record evidence and historical levels as they were calculated. |

## Lifecycle and transaction boundaries

- An active test has a persisted UTC start and deadline. Authorized pause records a timestamp and the remaining duration. Resume establishes a deadline from that frozen duration. Persist the events and state atomically. Active time continues during sleep, closure and termination. If the deadline has passed, finalize once on recovery before accepting input. An unsubmitted choice at finalization stays unattempted. On detected rollback of an active clock reading, atomically record the adjustment and rebase the deadline using FR-015’s cap of the lesser of 45 minutes or the configured duration. Never reopen established expiry. Close an interrupted paused attempt with resumption denied in one transaction, retaining submissions and the quota record while removing the active-start restriction.
- Serialize writes for start, accepted submission, pause/resume, finalization, catalog activation, and restore. A start atomically creates the attempt, snapshots rules and exact revisions, consumes quota, and advances the cursor. A unique request ID and per-profile active-start guard prevent duplicate starts. Commit accepted answers and consumption before acknowledgement. Commit settings, ratings and mistake classifications before save acknowledgement, navigation by completion and drafts within two seconds. Validate the persistence revision and authorization when applying commands. A repeated command either returns the saved result or is rejected with the existing state. Multiple-choice competitors cannot both consume the same allowance.
- Finalize on explicit finish, active-time expiry, or all correct. The transaction saves one official result, any badge awards, and the associated evidence needed for mastery. Derive read-only projections from the committed evidence. Retry after interruption without duplicating results, history, or awards.
- Before the expiry boundary a valid submission can be accepted if the current phase allows it. At or past that boundary, the result finalizes via expiry. Enforce on the write path as well as in UI.
- Reevaluate mastery when relevant grade evidence changes or ages outside the 90-day window. Preserve recorded evaluations. Within the window, choose the earliest eligible grading date and deterministic tie ordering for repeat problem IDs. Compare thresholds in integer half-points before rounding for display.

## Files and recovery

| Entity | Key fields | Invariants |
| --- | --- | --- |
| Store | active generation, schema version | Publish only a validated candidate. Retain its verified predecessor through successful activation. |
| Backup | backup format version, creation metadata, integrity digests, supported schema range, file sizes | A complete package includes learning data, referenced revisions and assets. Export payloads are password-encrypted and exclude device-local credentials. |

Under the stable app container’s Application Support directory, keep one active generation with the versioned SQLite database and managed immutable content files. Keep staged imports and restores inactive. Update the active marker atomically on the same volume only after a candidate generation is valid. Separate backup-format version, SQLite schema version, manifest version, content revision, and grading rule version.

A backup captures the SQLite snapshot and every asset used by its catalog and historical records under one serialized operation. Complete recovery-package creation and verification must precede destructive migration. The manifest records format, creation, digests, supported schema range and sizes. Restore checks paths, digests, database integrity, foreign keys, and application invariants. Unsupported or corrupt inputs fail before activation. See the [recovery contract](contracts/local-workflows.md#backup-restore-and-upgrade).

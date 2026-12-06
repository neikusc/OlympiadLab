# Feature Specification — OlympiadLab Version 1.0

**Feature Branch** — None assigned

**Created** — 2026-12-06

**Status** — Clarified for implementation planning

**Input** — OlympiadLab Version 1.0 product brief

**Governance** — [OlympiadLab Constitution v1.0.0](../../.specify/memory/constitution.md)

OlympiadLab helps students in grades 3–8 develop mathematical reasoning through regular Mathematical Olympiad practice. Students work independently, learn from mistakes, and see their progress. Parents configure the experience and review learning evidence. Developers validate the app and its mathematical content in a protected environment. Version 1.0 supports macOS.

## Clarifications

### Session 2026-12-06

- Q: Which questions qualify for copper? → A: The first five in test order specifically.
- Q: Which earned badges does a student keep? → A: Keep each earned badge, up to all three per official test.
- Q: What test size allows gold? → A: Gold is only available on tests with at least 20 questions.
- Q: When are hints available, and do they reduce the score? → A: After the student has submitted all questions and the official test has been graded. Hints do not reduce the official score.
- Q: Does time run while the app is closed, and can a student pause? → A: Superseded by B2 below. Only an authorized pause stops the clock.
- Q: Can an official test resume on a later day? → A: Yes.
- Q: How many children can have an account, and who can create one? → A: Multiple children can have separate local profiles. A child or parent can create one.
- Q: How are tests selected? → A: Select predefined tests.
- Q: How many attempts are available during review? → A: Unlimited.
- Q: What evidence should OlympiadLab require before assigning mastery? → A: Option A. Use the first eligible official attempt for each distinct problem in the last 90 days. Require at least 10 distinct problems across at least three graded official tests. Average 1 point for a first-submission solve, ½ point for a later solve, and 0 for an attempted but unsolved problem. Below 60% is Needs Practice, 60% to below 75% is Developing, 75% to below 90% is Proficient, and 90% or higher is Mastered. Review is outside the calculation.
- Q: Should OlympiadLab match PlayBreak’s break and unlock rules in Version 1.0? → A: No. OlympiadLab uses its own pause and resume rules. PlayBreak behavior is outside Version 1.0.
- Q: How should daily test selection use the question-bank folders? → A: Take one eligible predefined test from each folder in rotation, skipping folders with no eligible test.
- Q: After a student pauses a test, when should they be allowed to resume it? → A: As soon as the test’s resumption settings allow. There is no timed break or waiting period. B2 below defines the current deadline behavior.
- Q: When should a rounded numeric answer count as correct on an official test? → A: Require exact equivalence by default. A problem may specify a rounding rule or tolerance.
- Q: If a test has too few questions for one of its configured badge thresholds, should it remain an official test? → A: Yes. Show unattainable badges as unavailable and record every badge the student earns.

- Q: What is the production baseline? (C1) → A: Version 1.0 is greenfield. Use synthetic migration fixtures now, preserve representative 1.0 fixtures, and verify actual prior-release compatibility in subsequent releases.
- Q: When does work become durable? (C2) → A: Commit before acknowledgement, autosave drafts within two seconds, save completed navigation, and persist timing and pause events. Results, badges and mastery evidence commit together.
- Q: How does a content revision get published? (C3) → A: Structural validation precedes recorded revision-specific mathematical approval by an authorized parent or developer.
- Q: What protects destructive migration? (C4) → A: Verify the complete recovery package, stage and validate the migration, and retain the previous generation through successful activation.
- Q: How are daily tests selected? (B1) → A: Use persisted app time zone and midnight boundaries, deterministic folder rotation and restart-safe quota and cursor. Permit shared problems across separate tests.
- Q: What happens during active sleep or termination? (B2) → A: The deadline continues. Only an authorized pause stops time. Finalize once at expiry or immediately on recovery after expiry.
- Q: How do badges, reports and review work? (B3) → A: Copper stays ordered, every earned badge is retained, reporting uses defined denominators and every finalized problem is eligible for review.
- Q: How are credentials, backups and restoration protected? (B4) → A: Use device-local protection, OS-authorized parent recovery where available, and password-encrypted exports with parent authorization and password for restore.
- Q: What counts as a multiple-choice submission? (I1) → A: Only one accepted official submission is allowed. Selecting one option is a draft and stays unattempted at finalization if unsubmitted.
- Q: What are the numeric acceptance boundaries? (I2) → A: Twelve digits per component, exact equivalence by default, inclusive disclosed tolerance and half-away-from-zero rounding when required.
- Q: What current settings and grade fields are recorded? (G1) → A: Persist current settings separately from captured rules and grade applicability for each problem revision.
- Q: What operations are atomic and retry-safe? (G2) → A: Start commits quota, cursor and captured revisions. Finalization commits the result, badges and mastery evidence. Both operations are idempotent.
- Q: Which recovery entities are canonical? (G3) → A: Store and Backup use explicit canonical fields for active generation, schema, backup format, creation, integrity, sizes and compatibility.
- Q: What makes the test view measurable? (G4) → A: Support 1024 × 768 points, 22-point default math text, 200% enlargement, accessible figures, keyboard focus and meaningful announcements without each timer tick.
- Q: What acceptance coverage is required? (G5) → A: Parameterize grades 3–8, test offline parent import, backup and restore, and trace implementation and acceptance to all FRs, NFRs and SCs.

- Q: How should recovery handle a detected backward clock change? (D1) → A: Recalculate remaining time for an active attempt using the saved deadline and current time. It may increase up to the lesser of 45 minutes and the attempt’s configured duration. Preserve submissions and quota.
- Q: What happens to a paused attempt that cannot resume under its saved policy? (C1 follow-up) → A: Close it without grading, retain accepted answers and the original start, and release the unfinished-attempt restriction.

## User Scenarios & Testing *(mandatory)*

Priorities indicate delivery order and risk. All stories are in scope for Version 1.0. Each story can be verified with the fixtures described in its independent test.

### User Story 1 — Configure and take a daily Olympiad test (P1)

A parent sets up grade-appropriate practice. The student opens today's test, works through it, and receives an official result.

**Why this priority** — This is the primary learning activity.

**Independent test** — Use a local profile and a validated bank containing eligible tests with known answers. See FR-001–FR-013 and FR-052–FR-053.

1. **Given** a parent creates a grade 5 profile and keeps the default test settings, **when** the student starts an official test, **then** the app presents 25 grade 5 problems, a 45-minute timer, and three submissions per numeric problem or one per multiple-choice problem, with a daily limit of one official test.
2. **Given** an active test, **when** the student skips a problem, visits another, and returns via the navigation panel, **then** the same problem and its saved state are available, with accurate answered, unanswered, correct, and incorrect counts.
3. **Given** a problem accepting fractions and a correct value of one half, **when** the student enters malformed input and then submits `2/4`, **then** the malformed input consumes no attempt and the equivalent fraction counts as correct. The answer key also accepts `1/2` and `0.5` for that item.
4. **Given** the student has exhausted a problem's allowed submissions, **when** another official answer is submitted, **then** the submission is blocked and the history and score remain unchanged.
5. **Given** an active test, **when** the student submits the test, time expires, or the last unsolved problem is answered correctly in three separate runs, **then** each run produces one official result with at most one scored solve per problem and a reviewable submission history.
6. **Given** repeats are disabled and all otherwise eligible tests were completed, **when** the student tries to start another official test, **then** the app offers no silent repeat and informs the parent that more eligible tests are needed.
7. **Given** an active attempt under one set of test rules and a profile whose parent changes its grade and settings, **when** the student finishes the attempt and later starts an eligible new attempt, **then** the existing result retains its own content and settings and the new attempt uses the new grade and settings.
8. **Given** a configured 20-question count and a bank with an eligible predefined 20-question test and a 25-question test of the same grade, **when** a student starts a test, **then** the app presents the predefined 20-question test in its original order. If only the 25-question test is available, it reports no eligible test.

9. **Given** three test folders in rotation order, with eligible tests in the first and third folders and no eligible test in the second, **when** the student starts successive permitted official tests, **then** the app selects from the first folder, skips the second, and selects from the third.

10. **Given** one problem expects exactly one third and another states that answers may be rounded to two decimal places, **when** the student submits `0.33` for each, **then** the first records a valid but incorrect submission and the second records a correct submission. An exactly equivalent response is correct under the default rule.

11. **Given** a multiple-choice problem on an official test, **when** the student switches choices before submitting and then submits one, **then** the choice changes consume no submissions and the submitted answer is locked for the attempt even if incorrect. The lock persists on resumption.

### User Story 2 — Resume practice and preserve learning records (P1)

A student can recover work after an interruption. A parent can upgrade the app, back up learning data, and restore a valid backup.

**Why this priority** — Loss of work or historical progress violates a core project requirement.

**Independent test** — Use a populated profile with completed and in-progress tests, imported content, and a compatible backup. See FR-014–FR-016 and FR-046–FR-051.

1. **Given** a student has used 12 minutes of a 45-minute test, **when** they pause, close the app, and resume the following day, **then** the same official attempt resumes with 33 minutes remaining and its saved answers, submission limits, and position intact.
2. **Given** an active test with saved progress, **when** the app exits unexpectedly or the computer restarts, **then** the app recovers the saved answers, used attempts, position, and timer state. Time spent closed reduces remaining time unless an authorized pause is in force. An expired attempt is graded once before further submissions.
3. **Given** an interrupted paused attempt cannot resume under its captured policy, **when** the student returns, **then** the app closes it once without grading, explains the closure, preserves its accepted answers and quota usage, and permits another start when normal eligibility allows. No score, awards, mastery evidence, or finalized-test review is created.
4. **Given** a student with completed tests, badges, difficulty ratings, mistake classifications, notes, mastery history, settings, imported content, and an unfinished test, **when** the parent replaces the app with a newer compatible version, **then** the records and settings remain available and accurate, including the unfinished test's recoverable state.
5. **Given** a populated installation and a verified compatible backup, **when** the parent restores it with parent authorization, the correct backup password and the required confirmation, **then** the learning records and their content references match the backup. A corrupted or incompatible backup is rejected before current records change, and canceling a destructive restore preserves current records.
6. **Given** a migration that fails, **when** the parent reopens the app, **then** the app reports the failure and existing learning records remain intact or recoverable from the verified backup without a silent reset.

7. **Given** a student pauses an official test with 18 minutes remaining, **when** the computer sleeps or restarts and the student returns, **then** resumption is immediately available if permitted by the test’s policy, and selecting Resume restarts the test clock from 18 minutes.
8. **Given** an active test is unattended, sleeps or closes before its deadline, **when** expiry occurs or the app recovers after expiry, **then** one result, its earned badges and mastery evidence commit together and no further official answer is accepted.
9. **Given** one daily start remains, **when** two requests race and one is retried after interruption, **then** only one attempt, quota consumption and folder advance exist.
10. **Given** a detected backward clock change after restart would leave an active attempt with more than 45 minutes, **when** the app recovers it, **then** the recalculated time is capped at 45 minutes or the configured test duration if shorter. A smaller positive recalculation is allowed and recorded once. Submissions and daily quota do not change.

### User Story 3 — Get hints and learn from past attempts (P2)

Students use progressive guidance, review attempts, rate difficulty, and reflect on mistakes. Parents can review the full reasoning with them.

**Why this priority** — Feedback turns test performance into opportunities to learn.

**Independent test** — Use a saved attempt with a missed problem and a worked solution, plus a graded test in which all questions received a submission and review hints are enabled. See FR-021–FR-028.

1. **Given** review hints are enabled, **when** the student asks for a hint before grading and again after all questions have a valid official submission and the test is graded, **then** the app withholds the first request and provides progressive guidance for the second. Hint use is recorded and the official score stays the same.
2. **Given** a problem available for review after the official submission limit was reached, **when** the student submits four or more valid review answers, **then** each is accepted for practice and neither the official submission history nor the official score or badges change.
3. **Given** a completed test with an incorrect answer and an unfinished problem, **when** the student reviews the problems, rates difficulty, and records or revises multiple mistake categories and optional notes, **then** the review shows the updates and preserves the original score, submissions, and badge record.
4. **Given** a parent and a student viewing the same problem in their respective roles, **when** each requests the full solution, **then** the parent can open the grade-appropriate worked solution and review it with the student, while independent student access is blocked.
5. **Given** a finalized test contains a selected but unsubmitted choice, **when** the student opens review, **then** the problem is available and its official record remains unattempted.

### User Story 4 — Earn badges and see student progress (P2)

A student receives supportive feedback and can see today's test, achievements, and recent learning on an age-appropriate dashboard.

**Why this priority** — The dashboard helps students return to practice and see what they have accomplished.

**Independent test** — Use official test runs whose correct answers cross each badge threshold and a profile with completed and unfinished work. See FR-017–FR-020 and FR-035.

1. **Given** the default 25-problem test, **when** problems 1–5 are solved correctly, then 10 total and then 20 total are solved correctly, **then** copper, silver, and gold eligibility is shown as the thresholds are reached. The finalized test retains all three badges, each recorded once.
2. **Given** five correct solves that omit one of the first five numbered problems, **when** badge eligibility is evaluated using the default copper rule, **then** copper is not earned under that rule. When reward thresholds change later, historical badges remain unchanged.
3. **Given** otherwise comparable tests with 19 and 20 problems and all problems solved correctly, **when** badges are finalized using default thresholds, **then** gold is unavailable on the 19-problem test and earned on the 20-problem test.
4. **Given** saved official and unfinished work, **when** the student opens the dashboard, **then** it shows today's status and the applicable start or resume action, latest score, completed-test count, earned badges, recent achievements and progress, topic mastery, and unfinished problems available under review policy.

5. **Given** an eligible 15-question test with default badge thresholds, **when** the student takes it officially and solves the first five problems and ten in total, **then** the official result retains both copper and silver and shows gold as unavailable.

### User Story 5 — Understand topic mastery and performance (P2)

Students and parents explore a topic mastery map. Parents can examine trends and trace dashboard measures back to test evidence.

**Why this priority** — Students and parents need to understand where practice is helping and where more practice is needed.

**Independent test** — Seed one profile with a known mixture of recent and older attempts, overlapping topics, sparse evidence, hints, mistakes, difficulty ratings, badges, and timing records. See FR-029–FR-038.

1. **Given** a topic without sufficient evidence and a topic with sufficient evidence of low performance, **when** the student opens the map, **then** the map distinguishes the two, shows attempt counts and success rates, and explains the evidence behind each label.
2. **Given** known test evidence across topics and subtopics, **when** a parent opens a topic and compares its history, **then** the app identifies strengths and practice needs, shows how mastery changed, and explains how the documented assessment criteria produced the result.
3. **Given** known attempts across multiple dates, grades, topics, and difficulties, **when** a parent opens daily, weekly, and monthly views and applies supported filters, **then** the metrics reflect the selected records and the parent can inspect the tests, problems, and individual submissions behind them.
4. **Given** one topic has nine distinct attempted problems across three official tests and another has ten across two, **when** the student opens the mastery map, **then** both show Not Yet Assessed. A topic with ten distinct attempted problems across three official tests qualifies for assessment.
5. **Given** eligible evidence for ten distinct problems across three official tests, **when** the total weighted points are 5.5, 6, 7.5, or 9 in separate fixtures, **then** the labels are Needs Practice, Developing, Proficient, and Mastered, respectively. Review solves and later official repeats within the evidence window leave those results unchanged.
6. **Given** a topic qualifies at the evidence minimum, **when** a contributing graded test ages out of the 90-day window and the remaining evidence falls below the minimum, **then** the current level becomes Not Yet Assessed and prior levels remain in the history.

### User Story 6 — Manage and display the question bank (P2)

A parent imports additional validated tests. Students can read and work with all problem content in a resizable window.

**Why this priority** — A maintained bank keeps practice available and readable.

**Independent test** — Import valid and invalid sample folders into an installation with existing attempt history, then preview representative notation, figures, and long content. See FR-039–FR-045 and FR-052–FR-053.

1. **Given** a folder with a valid grade-level test and associated assets, **when** the parent imports it and an authorized reviewer approves it, **then** the eligible test appears in bank availability and can be taken without an application source change.
2. **Given** separate folders containing a missing figure, an invalid answer, a duplicate identifier, or incomplete required metadata, **when** each folder is imported, **then** the parent receives actionable validation feedback, the invalid content remains unavailable, and existing valid tests remain usable.
3. **Given** a revision of a problem or test already used in an official attempt, **when** the revision is imported, **then** that historical attempt still shows the original problem content, order, and applicable answers and rules.
4. **Given** a long problem with notation and figures, **when** the student resizes the window to a supported size and scrolls or enlarges a figure, **then** all essential content remains reachable, the figure retains its proportions, and answer and navigation controls can be located.
5. **Given** a structurally valid revision with an incorrect key, **when** an authorized reviewer rejects it, **then** it stays ineligible and the decision is recorded. A corrected revision remains ineligible until independently approved.

### User Story 7 — Protect local records and validate safely (P2)

Parents control access to settings and student records. Developers can preview content and run diagnostics with isolated sample data. Students can practice offline.

**Why this priority** — Age-appropriate access and reliable local operation are release requirements. Role protection and offline operation apply from the first official test.

**Independent test** — Use protected and student sessions, real and sample records with known differences, and a disconnected macOS test environment. See FR-003 and FR-054–FR-057.

1. **Given** student access, **when** the student attempts to open parent settings, full solutions, data management, or developer tools, **then** the app denies access unless the role authorization required for that operation is present.
2. **Given** real student records exist, **when** an authorized developer previews sample problems, tests answer checking, badges, timing, interruption recovery and migrations, generates sample learning records, and inspects diagnostics, **then** the developer sees the sample outcomes and the real records remain unchanged.
3. **Given** a local profile and local content with networking disabled, **when** the parent configures practice and the student starts, finishes, and reviews a test, **then** the results and progress are available without an external account or a connection.
4. **Given** the app is offline, **when** an authorized parent imports content, backs up and restores with the correct password, **then** those workflows complete locally. Unauthorized or wrong-password restores on a fresh or existing installation leave data and access unchanged.

### Edge Cases

| Condition | Expected outcome |
| --- | --- |
| No test can meet the configured grade or question count | Show unavailability and notify the parent. Preserve active settings and test history. Only a predefined test with the exact configured grade and question count is eligible. Skip a folder without an eligible test. Show unavailability only if no folder has an eligible test. |
| Daily allowance is reached or an official test is already active | Block a new start at the limit. Offer the active attempt's applicable recovery action under its policy. |
| A fraction has a zero denominator, a numeric response is malformed, or a choice is invalid | Explain the format error and preserve the submission allowance. |
| A submission request is repeated, or completion and a submission occur together | Apply each accepted submission once and produce a single finalized result. Accept an official submission only before the deadline while active. A selected draft at cutoff stays unattempted. |
| The device restarts, the calendar day changes, or the clock changes during a test | Preserve consumed submissions and saved state. Use the saved deadline and pause events. An expired active attempt finalizes once. A date or zone change does not restart the timer or create an official start. A detected backward system clock change uses FR-015’s bounded recalculation. An interrupted paused attempt that cannot resume closes ungraded. |
| A grade, test configuration, or badge threshold changes mid-test | The affected attempt keeps its original rules. Later eligible attempts use the new rules. |
| A problem has no applicable figure or alternate solution | Render the required statement and solution. Missing assets referenced by the content cause validation failure. |
| A duplicate identifier appears during import | Reject conflicting reuse. Treat an explicitly identified new revision of the same item as a content update, preserving earlier references. |
| An attempt includes multiple topics, repeated submissions, or hints | Preserve evidence for each applicable topic. The visible criteria explain how the evidence contributes and how duplicates are treated. |
| A test has no scored submissions or a reporting filter matches no records | Display an empty or insufficient-evidence state with applicable counts. Keep undefined rates distinct from zero accuracy. |
| A restore is canceled, a backup fails validation, or migration fails | Preserve current data or keep it recoverable. Explain the outcome. |

## Requirements *(mandatory)*

### Functional Requirements

#### Roles and student profiles

- **FR-001** — The app MUST support Student, Parent, and Developer roles. Students can take and review tests, use eligible hints, rate problems, classify mistakes, and view badges and mastery. Parents can manage profiles, settings and content, review records and full solutions, and back up and restore data. Developers can use the protected tools in FR-054–FR-056.
- **FR-002** — Children MUST be able to create their own named local student profiles, and parents MUST be able to create profiles on their behalf. An installation MUST support multiple selectable profiles. Parents MUST be able to configure each profile for grades 3–8 and change its grade later. Learning records, achievements, and mastery statistics MUST remain associated with the correct profile and retain their historical grade context. See [Named Student Profiles](../002-named-student-profiles/spec.md) for profile selection, access, and record-isolation requirements.
- **FR-003** — The app MUST protect parent-only and developer-only actions from unauthorized access, including direct attempts to reach full solutions, records management, or diagnostics.

#### Official tests and configuration

- **FR-004** — Default official practice MUST allow one start per application calendar day, 25 problems, 45 minutes and three submissions per numeric problem at the profile’s configured grade. Parents MUST be able to configure these values. Each multiple-choice problem allows at most one accepted official submission per attempt.
- **FR-005** — Select a whole approved predefined test matching configured grade and question count. Preserve test order and require each problem revision to be grade-eligible, with no duplicate stable problem ID in a single test. Per profile, rotate folders in stable folder ID order, skip ineligible folders and pick by stable test ID within the folder. Persist the cursor, daily quota and test history across restarts and catalog changes. Do not repeat completed test IDs unless permitted. The same problem may appear in different tests and retain each historical attempt. Use the persisted application time zone and reset eligibility at midnight. A zone change MUST NOT create extra eligibility for the current period or an already-used day. Atomically commit start, quota, cursor and captured revisions. An existing unfinished official attempt prevents another fresh start for that profile. Concurrent duplicate starts and retries MUST NOT duplicate the attempt or counters. Report exhaustion to the parent.
- **FR-006** — The app MUST present one problem at a time and provide a question navigation panel, ways to skip and return, and counts of answered, unanswered, correct, and incorrect problems. The remaining time MUST be visible with the problem as the main visual focus.
- **FR-007** — Accept supported integers, finite decimals, signed fractions and single-choice responses. Limit numeric components to 12 digits excluding sign and separators. Apply the same grammar and limits to authored keys and student input. Compare exact equivalents by default. A problem MAY disclose a decimal precision or absolute tolerance before submission. Use round-half-away-from-zero when rounding is required and include the tolerance boundary. Grade using the rule captured with the problem revision.
- **FR-008** — Validate before consuming an official submission, explain rejected formats, and record accepted answers, correctness and remaining allowance. A student may select at most one option, change it before explicit submission, or leave it unanswered. An unsubmitted choice is unattempted at finalization. The first accepted choice locks the problem even if incorrect and after resumption. See [Multiple-Choice Submissions](../003-multiple-choice-submissions/spec.md).
- **FR-009** — Each correctly solved problem MUST contribute at most once to the official score, regardless of submission history.
- **FR-010** — Finalize once at explicit submission, active deadline expiry or all problems solved correctly. The official result, earned badges and mastery evidence MUST commit atomically with the complete accepted submission history preserved. Retries return the committed result without duplicate effects. If the deadline passes while the app is closed or the computer asleep, finalize immediately on recovery before accepting another answer.
- **FR-011** — Each official attempt MUST retain its original grade, the ordered questions and content revisions presented, and the applicable test, assessment, and reward rules. Later settings, content revisions, and review activity MUST preserve the official score and submission history.
- **FR-012** — Parents MUST be able to configure repetition, pause, interrupted-session resumption, save preferences within FR-014, review hints, parent-only solution availability and reward thresholds. Defaults permit authorized pause and later resumption. All finalized problems remain eligible for review. Keep persisted current parent settings separate from immutable official-start snapshots.
- **FR-013** — Settings MUST be validated before application. Invalid or contradictory settings MUST be rejected with an understandable explanation. Changes MUST preserve existing official results and their explainability.

#### Interruption and recovery

- **FR-014** — Commit an accepted answer and the consumed allowance before acknowledging submission. Persist parent settings, difficulty ratings and mistake classifications before successful save. Autosave drafts within two seconds and save position by navigation completion. Persist test start time, deadline, last observed clock reading, and authorized pause/resume and clock-adjustment events. Restart MUST NOT replenish submissions or consume another daily start. Time changes only under the timing rules in FR-015.
- **FR-015** — An active test consumes time through sleep, closure and unexpected termination. Only an authorized explicit pause freezes the timer and blocks submissions. A permitted resume has no required break countdown, can take place on a later day and retains the original attempt and allowance. On normal recovery an unexpired active test keeps its deadline. If FR-010 expiry was already established, finalize without reopening it. If recovery detects a backward system clock reading for an active attempt, recalculate remaining time as the saved deadline minus current wall time, bounded to zero and the lesser of 45 minutes and the configured duration. Persist the adjustment once with its new deadline. At zero, apply FR-010. A clock change does not thaw an authorized pause. If an interrupted paused attempt cannot resume under its captured policy, close it once without grading, preserve accepted history and quota, and release the restriction on starting another official test. An ungraded closure creates no result, rewards, mastery evidence, or finalized-test review.
- **FR-016** — Every problem in a finalized test is eligible for unlimited review practice, including skipped, incorrect and unanswered problems. Preserve official submissions, timing, scores, awards and mastery evidence during review.

#### Achievements

- **FR-017** — Default copper eligibility MUST require correctly solving the first five problems in the original test order. Default silver eligibility MUST require at least ten correct solves. Gold MUST require a test with at least 20 questions. Its default threshold is 20 correct solves on eligible tests. Badge thresholds MUST use absolute counts without scaling with test size.
- **FR-018** — Parents MUST be able to configure positive thresholds. Validate them against test size and show unreachable badges as unavailable without blocking official eligibility or silently changing thresholds. Copper requires correct answers in the first configured number of positions. Silver and gold use any correct questions and gold still requires a test of at least 20 questions. Preserve every earned badge and all historical awards.
- **FR-019** — An official attempt MUST show progress as badge requirements are met. Every badge earned MUST be retained, including all three when qualified. Each badge MAY be earned at most once per official test, and review MUST award no official test badges.
- **FR-020** — The app MUST retain a dated badge history associated with the student and official attempt and display earned achievements on the student dashboard.

#### Hints, solutions, difficulty, and mistakes

- **FR-021** — Problems MUST support multiple progressively more helpful hint levels. The first hint MUST guide the student without revealing the final answer.
- **FR-022** — Hints MUST be available only during review, after every question has received a valid official submission and the official test has been graded, subject to the parent's hint availability and level settings. Hint use MUST leave the official score unchanged.
- **FR-023** — The app MUST record review hint use by problem and level and distinguish review solves made independently from those made with assistance.
- **FR-024** — Each problem MUST provide a complete, mathematically validated, grade-appropriate worked solution. Solutions MUST support notation and diagrams, and MUST support multiple approaches where supplied. Full solutions MUST require parent access, with the parent able to review them alongside the student.
- **FR-025** — Students MUST be able to add or revise a personal rating after attempting or reviewing a problem. The initial scale MUST be 1 Very Easy, 2 Easy, 3 Medium, 4 Hard, and 5 Very Hard.
- **FR-026** — The app MUST retain personal difficulty ratings separately from original question-bank difficulty across updates, show ratings in problem history, and surface personally challenging problems and topics to parents. Ratings MUST preserve official scores.
- **FR-027** — When reviewing an incorrect answer, students MUST be able to select one or more mistake categories, add optional notes, and revise both. Available categories MUST initially include careless mistake, arithmetic or calculation error, misunderstood the question, misunderstood a mathematical concept, incorrect problem-solving strategy, incomplete reasoning, ran out of time, did not know how to solve the problem, and other.
- **FR-028** — Mistake classifications MUST stay associated with the relevant test and problem. The app MUST show parents mistake frequencies and recurring patterns over time. Classification MUST remain optional and outside official completion, preserving original submissions and results.

#### Mastery and dashboards

- **FR-029** — The question bank MUST support hierarchical topics and multiple topic assignments per problem. Initial topics MUST include arithmetic, number theory, algebra, geometry, measurement, fractions and decimals, ratios and proportions, counting and combinatorics, probability, logical reasoning, patterns and sequences, and mathematical word problems.
- **FR-030** — Assess each student's topic or subtopic using graded official tests from the preceding 90 days, measured by grading date. Include only problems with at least one valid official submission. Use the earliest qualifying occurrence of each stable problem ID within the window. A topic MUST show Not Yet Assessed until at least 10 distinct problems contribute evidence from at least three distinct official test runs. Review work and hints MUST be excluded from mastery scoring. A problem tagged to multiple topics MAY contribute once to each applicable topic and only once to any one topic, including its parent-topic rollup.
- **FR-031** — For each eligible distinct problem, award 1 point for a correct first valid official submission, ½ point for a later correct official submission, or 0 points for an attempted problem left unsolved. Divide the total points by the count of eligible distinct problems and apply levels to the unrounded percentage. Below 60% is Needs Practice, at least 60% but below 75% is Developing, at least 75% but below 90% is Proficient, and at least 90% is Mastered. Explain the level using the evidence window, problem and test counts, submission outcomes, point calculation, and threshold. Show question-bank difficulty and review hint use as separate context where available. The window and minimum number of tests determine how recency and evidence across tests affect eligibility.
- **FR-032** — Students and parents MUST be able to explore topics and subtopics on a visual mastery map, see attempted-problem counts and success rates, identify strengths and topics needing practice, and see mastery changes over time.
- **FR-033** — The app MUST retain topic-level learning evidence and mastery history for the correct profile, including after grade changes and application updates.
- **FR-034** — Accuracy is correctly solved problems divided by attempted problems. Test score is correctly solved problems divided by assigned problems. First-attempt accuracy is problems solved on the first accepted submission divided by attempted problems. Completion rate is finalized official tests divided by started official tests. An attempted problem has an accepted official submission. Each permitted repeat is a separate official start. Interrupted and closed-ungraded starts enter the completion denominator only. Use the cohort started in the selected application-calendar period for completion and grading dates for finalized score and accuracy. Zero denominators display Not Available. Review stays outside official metrics.
- **FR-035** — The student dashboard MUST show today's test status, the applicable start or resume action, latest official score, total completed tests, earned badges, recent achievements, topic mastery, recent progress, and previously unfinished problems available for review.
- **FR-036** — The parent dashboard MUST show daily, weekly, and monthly performance, historical test scores, overall accuracy, first-attempt accuracy, average submissions per problem, completion rates, solving time, hint usage, badge history, student difficulty ratings, mistake statistics, topic mastery, and topics needing practice.
- **FR-037** — Parents MUST be able to inspect individual tests, problems, answers, and submission histories from the parent dashboard.
- **FR-038** — The parent dashboard MUST support date, grade, topic, and difficulty filters on applicable views and make the current filters visible.

#### Content and import

- **FR-039** — Maintain content separately from application source. Each problem revision MUST include stable ID, eligible grades, statement and expressions, applicable figures, answer type and rule, topics, difficulty, progressive hints, worked solution and provenance including applicable rights.
- **FR-040** — Test content MUST support a permanent unique ID, name, grade, ordered problem collection, optional test-specific metadata, and a content version.
- **FR-041** — Parents MUST be able to import tests from organized folders containing content and associated assets, and view question-bank availability. Routine imports MUST require no application source changes.
- **FR-042** — A revision MUST enter as Draft and pass structural validation before Pending Review. Validate assets, IDs, grade applicability, duplicate problem IDs within a test, supported answer grammar and required metadata. Invalid imports stay unavailable and preserve the prior bank.
- **FR-043** — An authorized parent or developer MUST review each Pending Review revision’s questions, keys, hints, explanations, figures, grades and applicable rights. Record reviewer, timestamp, exact revision and Approved or Rejected decision. Only Approved applicable revisions may be selected. Mathematical changes enter as a new Draft requiring fresh approval. Preserve historical approved revisions. Automated mathematical verification is outside Version 1.0.
- **FR-044** — Problem and test identifiers MUST survive revisions. Historical attempts MUST stay interpretable with the original content after a test or problem is revised or retired.
- **FR-045** — The release MUST provide representative sample tests for development and validation, including the supported answer types and mathematical content used in acceptance scenarios.

#### Data preservation and parent recovery

- **FR-046** — Persistent data MUST be independent of the application executable. It MUST include profiles, parent settings, daily history, official scores, and active attempts with their submissions, remaining attempts, navigation and timing state. It MUST also retain hint use, ratings, mistake classifications and notes, badges, mastery, and imported content.
- **FR-047** — Version 1.0 establishes production schema and app identity. Validate migration and recovery with synthetic development data and retain representative 1.0 database and content fixtures. Later releases MUST verify compatibility against actual supported prior-release data and preserve stable IDs, history and student records on app replacement.
- **FR-048** — Before destructive database or referenced-content migration, obtain required constitutional approval and verify a complete recovery package containing the database, historical revisions, figures, assets and backup metadata. Stage and validate the candidate and retain the previous recoverable generation through successful activation. Test interruption before and after activation. Report failure without silently resetting data.
- **FR-049** — Parent-authorized export MUST create a complete backup of learning data, settings and referenced content encrypted using a parent-provided backup password. Device-local authentication secrets are excluded.
- **FR-050** — Restore MUST require parent authorization and the correct backup password and verify compatibility and integrity before changing active data. Before destructive replacement, disclose consequences, require explicit confirmation and verify a complete recoverable package of current data. Restored records MUST NOT grant access by themselves.
- **FR-051** — Backup, restore, failed recovery, and compatible upgrades MUST be verified using representative populated profiles, including interrupted tests and historical content references.

#### Mathematical content rendering

- **FR-052** — Content views MUST render fractions, exponents, square roots, equations, mathematical symbols, geometry diagrams, tables, graphs, and illustrations with readable mathematical text.
- **FR-053** — Support a 1024 × 768 logical-point window, default mathematical text of at least 22 points and enlargement to at least 200%. Keep essential expressions and figures reachable through scrolling or enlargement, preserve figure proportions and avoid clipping. Provide logical keyboard focus and meaningful labels and announcements for question navigation, answer feedback and completion. Do not announce every timer tick.

#### Developer validation and offline operation

- **FR-054** — Developers MUST be able to prepare new problems and tests through the folder-based content workflow. Protected developer mode MUST preview problems, mathematical expressions, and figures, and validate question-bank content.
- **FR-055** — Protected developer mode MUST support testing answer validation, badge calculations, different test durations, interrupted and resumed tests, and data migrations, and provide sample learning records and useful diagnostics.
- **FR-056** — Developer actions MUST use isolated records by default. Any supported developer operation that would alter actual student records MUST require explicit authorization, with constitutional approval and backup requirements applied when destructive.
- **FR-057** — Core workflows, including parent import, backup and restore, MUST work offline without an external account. Minimize collected child data and keep it private and local. External transmission requires explicit parental authorization. Protect parent credentials using native device-local security with no plaintext passwords. Where available, support authorized OS authentication for secure parent credential recovery. Recovery failure MUST keep protected access locked and preserve all records.

### Non-Functional Requirements

| ID | Requirement | Verification |
| --- | --- | --- |
| NFR-001 | Mathematical content MUST be accurate and feedback MUST encourage reasoning, problem-solving and continued practice. Feedback after an error MUST explain the result or offer a constructive next step using age-appropriate language. | For every item in the release validation set, verify the answer, accepted equivalents, reasoning, notation and figures. Review feedback for known incorrect, exhausted, and interrupted states. |
| NFR-002 | The interface MUST meet FR-053’s layout, text, keyboard and accessibility requirements. | At 1024 × 768 logical points verify at least 22-point defaults and 200% enlargement, essential content access, logical focus and meaningful announcements without per-tick narration. |
| NFR-003 | Unexpected termination MUST honor FR-014’s commit and save boundaries, preserve attempts and apply only the authorized bounded time recalculation in FR-015. | Inject interruption just before and after each acknowledgement, completed navigation, draft save deadline, start, finalization and timing transition. Verify active and paused sleep, unattended expiry, backward-clock recovery and unresumable paused closure. |
| NFR-004 | Automated coverage MUST include grading, scoring, badges, timing, progress, mastery, persistence and migrations. | Version 1.0 verifies migration and recovery on synthetic fixtures. Later releases also MUST pass actual supported prior-release compatibility checks. |
| NFR-005 | Core practice and data management MUST remain private and functional with networking disabled. Unauthorized access to protected actions MUST fail. | Run configuration, testing, review, dashboard, local import, backup and restore offline. Check protected entry points as an unauthorized student and verify that student data is never transmitted during these workflows. |
| NFR-006 | Version 1.0 MUST run on supported macOS versions. Core business logic MUST be reusable on a future iPadOS release. Future changes to grades, topics, and subjects MUST be considered during planning. | Run release acceptance on the supported macOS range defined during planning. Review the technical plan for reusable core responsibilities and extension paths. |
| NFR-007 | Progress and mastery MUST be explainable, and official results and achievements MUST stay reproducible from retained evidence and applicable rules. | Reproduce known historical scores and badges after configuration changes. Compare mastery outputs to the published criteria and evidence for representative profiles. |

### Key Entities *(include if feature involves data)*

| Entity | Meaning and relationships |
| --- | --- |
| Student profile | Belongs to the student role and holds current grade. Owns settings, attempts, ratings, awards, and progress records. An attempt retains its own grade context. |
| Parent configuration | Holds test, learning, pause, recovery, saving, and badge rules for a profile. Each official attempt retains the applicable rules or a retrievable version. |
| Question bank | Collection of problem and test definitions and versions, with associated assets, validation outcomes, and availability by grade. |
| Problem and problem revision | Stable problem ID with versioned statement, assets, answer rules, hints, solution, difficulty, attribution, and one or more topic links. |
| Test and test revision | Stable test ID with versioned grade, name, metadata, and ordered problem references. |
| Official attempt and problem state | Profile's run of a test revision. Retains question order, settings, timing, current position, per-problem state, completion status, and result. An attempt has many problem states. |
| Submission and hint-use record | An accepted answer or a hint level used for one problem in the context of an attempt or review, as applicable. Submissions retain answer and correctness. Hint records indicate assistance. |
| Review record | Student activity on an attempted or unfinished problem under review policy, linked to its historical attempt without changing the official record. |
| Difficulty rating | Student's editable personal rating for a problem. The problem revision carries the independent question-bank difficulty. |
| Mistake reflection | A test-and-problem-linked record with student-selected mistake categories and optional notes, associated with original evidence. |
| Badge award | Achievement linked to one profile and one official attempt, under that attempt's reward rules. |
| Topic and mastery record | A topic can have subtopics and many associated problems. A profile's mastery record links the topic to its evidence window, distinct problem and test counts, weighted score, classification, and change over time. |
| Backup | Recoverable set of learning records, settings, and content needed for restore and interpretation, with compatibility and integrity information. |
| Developer sample records | Test records used for validation and diagnostics in an isolated context. |

### Functional Dependencies

| Area | Depends on |
| --- | --- |
| Official tests | Profile and validated settings, eligible question-bank content, mathematical rendering, answer checking, and durable attempt state. |
| Review and reflection | Historical attempt and problem context, review policy, role protection for full solutions, and separate review activity. |
| Badges and mastery | Persisted attempt evidence, applicable assessment rules, and topic metadata for mastery. |
| Dashboards | Profile-scoped attempt results, dashboard metric definitions, topic assessments, reviews, hints, ratings, and badges. |
| Import and content updates | Validation rules, role protection, stable identifiers, and preservation of historical problem and test revisions. |
| Upgrade and recovery | Versioned records, recoverable backups, and valid references across settings, learning records, and imported content. |
| Developer mode | Role protection, isolated sample records, and representative content and simulated attempt and migration states. |

## Success Criteria *(mandatory)*

### Measurable Outcomes

| ID | Version 1.0 acceptance measure |
| --- | --- |
| SC-001 | For each of grades 3–8, a parent can configure a grade-appropriate eligible test. With defaults, a student can navigate and complete a 25-problem test, and a run left active finalizes at the 45-minute limit. |
| SC-002 | All expected outcomes in the acceptance scenarios pass for the five requested answer forms, exact equivalence, problem-specific rounding and tolerance, malformed entries, the three-submission numeric default, and all three completion paths. Switching multiple-choice options consumes zero submissions, and at most one valid official choice can be submitted per problem even after resumption. Correct solves count once per problem. |
| SC-003 | Default badge cases pass below, at, and above each applicable threshold. Gold is unavailable on 19-question tests and can be earned on 20-question tests. A short test remains official and retains all earned badges when another badge is unavailable. A qualifying test retains all three badges once each, and review adds zero official awards. |
| SC-004 | A student can rate a problem and save and revise a mistake reflection on an eligible review. A parent can open a full solution and inspect the relevant history. An eligible problem accepts more review submissions than the official cap. Post-grading hint use and review submissions leave official scores and submissions unchanged. |
| SC-005 | Mastery fixtures verify both evidence minimums, the 90-day cutoff, point values of 0, ½, and 1, and classification at and immediately below 60%, 75%, and 90%. Repeated official problems contribute once per topic, review contributes zero official mastery evidence, and displayed counts reconcile with the graded records. |
| SC-006 | Only structurally valid and mathematically approved revisions become eligible. Pending and rejected revisions stay unavailable, including a structurally valid revision with a wrong key. Original historical revisions remain available. Verify FR-053 at the specified dimensions and scale. |
| SC-007 | Crash and restart preserve acknowledged submissions, consumption and completed position saves. Drafts save within two seconds. Active sleep and closure consume time, authorized paused sleep does not, and unattended or recovered expiry finalizes exactly once. A detected rollback is capped at the lesser of 45 minutes and the configured duration. Unresumable paused attempts close without grade, refund, award, mastery or review and no longer block eligible new starts. |
| SC-008 | Encrypted backup and restore preserve all populated records and historical references. Wrong passwords, unauthorized or canceled restores, invalid inputs and interrupted migration preserve recoverability. Later releases also preserve actual supported previous-release data on app replacement. |
| SC-009 | Offline parent import, encrypted backup and restore, and student practice and review complete without an account. Unauthorized same-device and fresh-install restores and protected access are denied. |
| SC-010 | Both dashboards match the expected values for the seeded progress history across demonstrated reporting periods and filters. In an observed walkthrough, a representative student and parent each complete their primary dashboard task without assistance. |
| SC-011 | All developer validation scenarios can run on isolated records and leave the populated real student profile unchanged. |

## Assumptions

- Official test settings and content are fixed for an attempt when it starts. Changed settings apply to later attempts.
- First-five copper eligibility refers to the test's order. Copper, silver, and gold are evaluated against their respective conditions. Mid-test badge progress is visible, with the official award recorded at finalization.
- Answered means at least one accepted submission. Correct and incorrect describe answered problems based on whether a correct solve has been recorded. Unanswered means no accepted submission. An incorrect problem can remain eligible for a retry.
- An answer-format error is feedback and consumes no submission. A test can finalize with unanswered problems under FR-010. Review hints unlock only when the graded test has a valid official submission for every question.
- Official scoring uses count of distinct correct solves. A displayed ratio or percentage uses that attempt's actual problem count. The score is independent of personal difficulty ratings.
- The bank-exhaustion notification can be delivered locally in the protected parent experience.
- An installation supports multiple named local student profiles. The protected parent experience can manage each profile, and a complete parent backup preserves each profile and its record associations. See [Named Student Profiles](../002-named-student-profiles/spec.md).
- Core workflows include local configuration, testing, review, dashboards, bank import, backup, and restore. Release acceptance presumes local content is available.
- The 90-day mastery window uses the official grading date. A multi-topic problem contributes at most once per topic or parent-topic rollup. Question-bank difficulty and review hint use appear as context without reweighting the approved official mastery score.

## Resolved Decisions

- C2 and B1–B3 resolve Q1–Q3 and Q5. [Named Student Profiles](../002-named-student-profiles/spec.md) resolves Q4.
- A zone change takes effect at the next midnight under the previous zone. Retain quota date history and never reuse an already-used or earlier quota date after a zone change.
- The parent solution setting controls availability inside the authorized parent experience. It cannot grant independent student access. Finalized problems are available for review even if hints stay locked.

## Scope Boundaries

Version 1.0 is a macOS application for grades 3–8 Mathematical Olympiad practice. Cloud synchronization, online accounts, multiplayer competitions, public leaderboards, AI-generated mathematical problems, AI tutoring or conversational assistants, subscriptions or payments, an iPadOS release, and PlayBreak or MathBreak integration require separate approval. OlympiadLab defines its own test pause and resume rules. Matching PlayBreak’s break countdowns and unlock rules is outside Version 1.0.

Future considerations include iPadOS, additional grades and mathematical topics, additional school subjects, more advanced mastery, and personalized practice recommendations. These are outside Version 1.0 delivery. The [technical plan](plan.md) records the implementation design.

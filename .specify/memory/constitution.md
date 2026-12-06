<!--
Sync Impact Report
Version change: unratified scaffold → 1.0.0 (initial adoption)
Principles added: I. Educational Quality and Mathematical Accuracy;
II. Student-Centered User Experience; III. Data Persistence and Backward Compatibility;
IV. Modular and Extensible Architecture; V. Configurability Over Hardcoding;
VI. Content Independence and Maintainability; VII. Testing and Reliability;
VIII. Privacy and Offline-First Design; IX. Incremental Development and Code Quality;
X. Governance.
Sections added: Planning Decisions, Compliance Review.
Governance: Initial amendment procedure and versioning rules established.
Sections removed: None.
Follow-up TODOs: No unresolved placeholders. Architectural decisions are recorded
in Planning Decisions.
-->

# OlympiadLab Constitution

OlympiadLab helps students in grades 3–8 practice Mathematical Olympiad problems.

## Core Principles

### I. Educational Quality and Mathematical Accuracy

- Mathematical accuracy is non-negotiable. All problems, answers, explanations, mathematical
  expressions, and figures MUST be validated before publication and after relevant revisions.
- Practice and feedback MUST develop mathematical reasoning, problem-solving skills, and continuous
  learning. Activities SHOULD ask students to apply or explain reasoning as appropriate.
- Student progress and mastery MUST use transparent criteria. Explanations MUST identify what
  evidence counts and how it affects the assessment.

### II. Student-Centered User Experience

- The interface MUST be intuitive and age-appropriate, with clear controls and a clean layout
  that keeps mathematical problems in focus and avoids unnecessary distractions.
- Mathematical notation, text, diagrams, and figures MUST render correctly and be readable
  across supported layouts. Every essential part of a problem MUST remain accessible without
  clipping or being hidden by interface controls.
- Rewards and feedback MUST encourage continued learning. When students make mistakes, feedback
  MUST help them understand the result or identify a constructive next step.

### III. Data Persistence and Backward Compatibility

- Preserving student progress across application updates is non-negotiable. Student profiles,
  test history, answers, mistake classifications, difficulty ratings, badges, topic mastery,
  and parent settings MUST be stored independently of the executable. Replacing or upgrading
  the application MUST preserve existing user data.
- Persistent schemas MUST be versioned and support safe migrations. Migrations MUST be tested
  against data from supported prior versions. A recoverable backup MUST be created and verified
  before any potentially destructive change.
- Problem identifiers MUST remain stable across question-bank updates and MUST never be reused for
  unrelated problems. Historical records MUST retain their association with the problems attempted.
- Users MUST have a reliable mechanism to back up and restore their learning data. Both operations
  MUST be verified through a backup-and-restore test.

### IV. Modular and Extensible Architecture

- The application MUST separate the user interface, business logic, mathematical content,
  assessment logic, and data persistence through clear module boundaries.
- macOS is the primary platform. Core business logic MUST be reusable on iPadOS without a rewrite.
- Prefer native platform capabilities. Third-party dependencies MUST solve a documented need.
  Optimization and architectural complexity MUST address a demonstrated requirement.

### V. Configurability Over Hardcoding

- Educational settings, test configurations, difficulty levels, reward thresholds, and assessment
  rules MUST use validated configuration where variation is required. Permanent domain invariants
  MAY be expressed directly in code.
- Parent-configurable settings MUST be separate from student-facing functionality. Configuration
  values MUST be validated before they take effect.
- Configuration changes MUST preserve the validity and explainability of historical test results.
  Each result MUST retain the rules or a retrievable reference to the rules used to produce it.

### VI. Content Independence and Maintainability

- Mathematical problems, solutions, explanations, figures, topic classifications, and difficulty
  metadata MUST be managed independently of application source code. Routine content additions
  and updates MUST be possible without changing core application logic.
- The content format MUST support mathematical notation and associated visual figures.
- Question-bank updates MUST preserve existing student progress and keep historical attempts
  interpretable when problems are corrected, revised, or retired.
- Content sources and usage rights MUST be documented where applicable.

### VII. Testing and Reliability

- Critical business logic MUST have automated tests covering answer validation, scoring, badge
  calculations, test timing, progress tracking, mastery calculations, data persistence, and
  database migrations.
- The application MUST handle unexpected termination and interrupted tests without unnecessary
  data loss. Recovery behavior and the point at which student work is durable MUST be defined
  and tested.
- Every new feature MUST have measurable acceptance criteria. Bug fixes MUST include regression
  tests whenever practical.
- Application updates MUST pass data-preservation tests before release.

### VIII. Privacy and Offline-First Design

- Student information and learning records MUST remain private. The application MUST collect only
  information necessary for educational functionality.
- Core educational functionality MUST work without an internet connection.
- External transmission of student data MUST require explicit parental authorization before
  transmission occurs.
- Parent-only and developer-only functionality MUST be protected from unauthorized access.

### IX. Incremental Development and Code Quality

- Use GitHub Spec Kit for spec-driven development. Deliver features in independently testable
  phases and keep requirements, implementation plans, tests, and documentation consistent.
- Keep code readable, documented, and reusable where it serves existing needs. Use Git for
  version control and maintain a meaningful commit history.
- Limit each feature or fix to its approved scope. Speculative features require an approved
  specification before implementation.

### X. Governance

- This constitution governs all future specifications, technical plans, implementation tasks,
  and code changes.
- Any deviation MUST be explicitly documented and approved before implementation. Destructive
  changes affecting student data MUST receive explicit approval and follow Principle III.
- Amendments MUST be versioned and documented. Prefer the simplest maintainable solution that
  satisfies the approved requirements and constitutional obligations.

## Planning Decisions

The technical plan MUST resolve and document the following decisions before implementing the
work that depends on them.

| Area | Decision to resolve during planning |
| --- | --- |
| Platform and modules | Choose the macOS UI stack, minimum supported OS version, and module boundaries that allow iPadOS to reuse the core. |
| Persistence and recovery | Select the storage technology and location, schema versioning and migration strategy, and backup and restore format. Define compatibility, recovery on migration or restore failure, and how to verify data preservation during upgrades. |
| Interrupted tests | Define when answers, timing state, and submissions become durable, and how timers and sessions behave after an interruption. |
| Question bank and rendering | Choose formats and tooling for problems, mathematical notation, figures, and rights metadata. Define the validation and update workflow, stable identifier policy, and handling of corrections and retired problems. |
| Assessment and settings | Define supported answer formats and equivalence rules, scoring, mastery, difficulty, mistake classification, and rewards. Decide which settings parents can change and how to version or preserve the rules used by past attempts. |
| Privacy and access | Define the essential student data, the offline feature boundary, and how parent-only and developer-only access will be protected. If external transmission is proposed, define how parental authorization is obtained and enforced. |

## Compliance Review

- Each specification MUST include measurable acceptance criteria for its new features. Each plan
  MUST show how the work satisfies applicable principles and link any approved deviations.
- Implementation tasks and change reviews MUST verify compliance against the approved specification
  and plan. Release review MUST confirm that relevant automated checks pass, including
  data-preservation tests for application updates.

## Governance

A proposed amendment MUST record the affected principles, rationale, and impact on existing
specifications, plans, tasks, tests, and documentation. The project owner MUST approve the
amendment before it takes effect. Record the approved change, version, effective date, and any
required follow-up in project history.

Use semantic versioning for amendments. Increment MAJOR for incompatible removals or
redefinitions, MINOR for new principles or materially expanded guidance, and PATCH for
clarifications that preserve existing obligations.

A deviation request MUST identify each affected principle, explain the justification and impact,
and document safeguards and approval. The project owner MUST approve the deviation before
implementation and explicitly approve any destructive change affecting student data.

**Version**: 1.0.0 | **Ratified**: 2026-12-06 | **Last Amended**: 2026-12-06

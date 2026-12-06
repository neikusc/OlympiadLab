# Feature Specification — Named Student Profiles

**Feature Branch** — None assigned

**Created** — 2026-12-06

**Status** — Ready for planning

**Input** — A parent or child can create a named account for a child. Each child can have a separate account that holds their tests and results.

**Dependencies** — [OlympiadLab Version 1.0](../001-olympiad-practice/spec.md) and the [OlympiadLab Constitution](../../.specify/memory/constitution.md)

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Create a named profile (P1)

A child creates their own local student profile by entering a name. A parent can also create a profile on the child's behalf.

**Independent test** — Disable networking and create a profile through each role's flow on the same installation.

1. **Given** a child is in the student experience, **when** they create a profile with their chosen name, **then** their new profile is available for selection and has an empty test history.
2. **Given** a child's profile already exists, **when** a parent creates a named profile for another child, **then** both profiles remain available and each has its own history. Creating a profile through either flow grants student access only.
3. **Given** an empty or whitespace-only name, **when** the user tries to create a profile, **then** the app explains that a name is required and creates no profile.

### User Story 2 — Return to the right tests and results (P1)

Children sharing an installation select their own profiles and return to their own tests, results, and progress.

**Independent test** — Use two same-name profiles with different test results and one unfinished test. Switch profiles, relaunch the app, and verify each record's ownership.

1. **Given** two children enter the same display name, **when** the second profile is created, **then** both profiles remain distinct and the app gives users a way to tell them apart without requiring additional personal information.
2. **Given** one child has an unfinished test and a completed result, **when** a second child opens their own profile and takes a test, **then** the first child's tests and results stay with the first profile and the second child's result is saved under the second profile.
3. **Given** both children have saved records, **when** the app relaunches and each child opens their own profile, **then** each child sees only their own history and progress. An authorized child can resume their own unfinished test when its deadline and resumption rules allow it. An expired active test finalizes once on recovery.
4. **Given** a child is authorized only for their own profile, **when** they try to open another child's test or a parent-only setting, **then** access is denied.

### User Story 3 — Review and recover separate records (P2)

A parent uses the protected parent experience to review each child's results and manage the installation's learning data.

**Independent test** — Seed two profiles with different results. Inspect both through the parent experience, then back up and restore the fixture using the Version 1.0 recovery flow.

1. **Given** the parent is in the protected parent experience, **when** they select each profile in turn, **then** the parent sees that child's results and can configure that child's grade independently.
2. **Given** learning data from two profiles is backed up, **when** the authorized parent restores a compatible backup with the correct backup password, **then** the restored tests, results, and progress remain attached to their original profiles.

### Edge Cases

| Condition | Expected outcome |
| --- | --- |
| Two names match or differ only in case | Names can be used for display. Distinct profiles remain separate, and labels that would otherwise be indistinguishable are disambiguated. |
| No profile is active | Require profile selection or creation before starting a test. |
| A child leaves a profile during an official test | Preserve the test under its original profile and apply the existing interruption policy. |
| An existing installation already has student records | Preserve each record's existing profile association when enabling named profiles. |

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** — A child MUST be able to create their own named student profile. An authorized parent MUST be able to create a named student profile on a child's behalf.
- **FR-002** — The app MUST accept a display name or nickname, reject a blank or whitespace-only name with an explanation, and require no email address or external account to create a profile.
- **FR-003** — One installation MUST support multiple local student profiles. Duplicate display names MUST be supported, and users MUST be able to distinguish profiles whose display names match. Each profile MUST have a stable identity independent of its name.
- **FR-004** — Users MUST be able to select a profile they are authorized to access and see which profile is active. Starting a test MUST require an active student profile.
- **FR-005** — Each test attempt, submission, official result, and related progress record MUST belong to the profile under which the attempt starts. That association MUST survive profile switches, relaunches, upgrades, and compatible backup restoration. Interrupted attempts MUST remain associated with their original profile and follow the Version 1.0 recovery rules.
- **FR-006** — Student history, results, and progress MUST be limited to the authorized student profile currently in use. Creating or switching a profile MUST grant neither access to another child's records nor access to protected parent or developer functionality.
- **FR-007** — Authorized parents MUST be able to select a local student profile, review its tests and results, and configure its grade under the existing parent controls.
- **FR-008** — Parent-authorized, password-encrypted backup and restore MUST preserve separate profiles and ownership. Authorized parent access and the correct password are required. Restored records MUST NOT unlock profiles or roles by themselves. Device-local authentication secrets are excluded. Existing records MUST retain their profile associations through compatible upgrades.

### Non-Functional Requirements

- **NFR-001** — Profile creation, selection, and test history MUST work offline. Profile names and learning data MUST follow the Version 1.0 local privacy requirements.
- **NFR-002** — Profile creation and selection MUST use language and controls suitable for students in grades 3–8. The active profile MUST be identifiable before the student starts or resumes a test.

### Key Entities *(include if feature involves data)*

- **Student profile** — A named local account for one child, with a stable identity and its own grade and learning history.
- **Active profile** — The authorized student profile currently selected for practice or review.
- **Learning record** — A test attempt, submission, result, or related progress entry owned by one student profile.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** — With networking disabled, a child and a parent can each create a student profile by supplying a name, and both profiles appear on the same installation.
- **SC-002** — In a fixture with two same-name profiles and different results, every test and result remains with its original profile after switching and relaunching. Opening a test under the other child's student access is denied.
- **SC-003** — A populated two-profile fixture retains all record associations after a compatible upgrade and a backup-and-restore round trip.
- **SC-004** — In an observed walkthrough, a representative student creates and locates their profile without assistance, and a parent can select each child's profile and identify the corresponding results.

## Assumptions

- An account in this feature is a local student profile. A parent may create it for a child through the protected parent experience. The existing Parent and Developer roles continue to govern privileged access.
- A first name or nickname is sufficient. Grade configuration stays with the parent under the Version 1.0 rules.
- The protected parent experience can manage the student profiles on the installation. The existing parent backup covers all those profiles and preserves their associations.
- Profile authorization and restore credential recovery follow the Version 1.0 local access contract.

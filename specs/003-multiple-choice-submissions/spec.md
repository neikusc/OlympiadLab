# Feature Specification — Multiple-Choice Submissions

**Feature Branch** — None assigned

**Created** — 2026-12-06

**Status** — Ready for planning

**Input** — A student can switch choices on a multiple-choice problem before submitting. They can submit once.

**Dependencies** — [OlympiadLab Version 1.0](../001-olympiad-practice/spec.md) and the [OlympiadLab Constitution](../../.specify/memory/constitution.md)

## User Scenarios & Testing *(mandatory)*

### User Story 1 — Choose and submit one answer (P1)

A student can consider different choices before committing an answer. Once they submit, the recorded choice is final for that official attempt.

**Independent test** — Use a test with a multiple-choice question and the default three-submission setting for numeric questions.

1. **Given** a multiple-choice problem with no official submission, **when** the student selects one choice and then switches to another, **then** the second choice is selected, the question still has one submission available, and no official answer has been recorded.
2. **Given** no valid choice is selected, **when** a submission is attempted, **then** the app indicates a choice is required, records no answer, and leaves one submission available.
3. **Given** a valid choice is selected, **when** the student submits it, **then** the app grades that choice, records one submission, shows zero remaining, and prevents further changes or submissions for that problem in the attempt. This applies to correct and incorrect answers.

### User Story 2 — Keep the official result during recovery and review (P1)

A student can return to an interrupted official test with the submitted choice intact, and can practice the problem separately if eligible for review.

**Independent test** — Use an in-progress test with an acknowledged multiple-choice submission and an eligible problem in a graded test under review.

1. **Given** one multiple-choice answer has been recorded, **when** the student navigates away and back or resumes the same unexpired test after restarting the app, **then** the submitted choice stays locked and the submission allowance remains zero.
2. **Given** the graded problem is eligible for review, **when** the student tries several answers in review, **then** the existing unlimited review policy applies and the official choice, score, and badges remain intact.
3. **Given** a mixed test and a parent-configured numeric submission limit, **when** the student reaches the limit on each problem type, **then** the multiple-choice problem accepts at most one official submission and the numeric problem uses the captured configured limit.

### Edge Cases

| Condition | Expected outcome |
| --- | --- |
| Student submits twice in quick succession | Record only the first accepted official response and grade it once. |
| Student skips a problem after selecting a draft | Selecting an option leaves the question officially unanswered until a valid submission is accepted. A selected but unsubmitted option at finalization remains unattempted. |
| An eligible test is repeated as a new official attempt | The same question has a new allowance of one for the new attempt. The previous answer remains attached to the earlier attempt. |

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001** — On an active official multiple-choice problem, the app MUST permit at most one selected option and allow the student to change it before explicitly submitting or leave the question unanswered. A selected but unsubmitted choice MUST remain unattempted at finalization. Selecting or changing an option MUST consume zero official submissions and MUST leave the problem officially unanswered until a submission is accepted.
- **FR-002** — Each multiple-choice problem MUST allow at most one valid official submission per official test attempt, independent of the parent's submission limit for numeric problems. An absent or invalid choice MUST leave the allowance available.
- **FR-003** — The first accepted official choice MUST be recorded and graded exactly once. The app MUST show that zero submissions remain and block changes and further official submissions for that problem even when the recorded answer is incorrect.
- **FR-004** — The recorded choice and exhausted allowance MUST be recovered together when the same official test resumes after navigation, application closure, or restart.
- **FR-005** — Eligible review problems MUST retain unlimited practice submissions according to the Version 1.0 review rules. Review activity MUST preserve the official answer, result, and badge record.

### Key Entities *(include if feature involves data)*

- **Draft choice** — The option currently selected on a multiple-choice problem before submission.
- **Official submission** — The accepted option and its correctness, associated with one problem in one official attempt.
- **Review submission** — A practice response kept separate from the official submission.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001** — After three or more pre-submission choice changes, the official submission count is zero and one submission remains available.
- **SC-002** — For both correct and incorrect first submissions, exactly one official answer is recorded. Any second submission, including after a restart and recovery, leaves the answer and score unchanged.
- **SC-003** — A mixed test applies one official submission to multiple-choice questions and the configured allowance to numeric questions. An eligible multiple-choice problem accepts multiple practice submissions in review and preserves its original official record.

## Assumptions

- The once-only rule applies to official tests. Review follows the existing unlimited practice policy.
- The rule applies per problem, per official attempt. Multiple-choice means selecting one option from the problem’s available choices.

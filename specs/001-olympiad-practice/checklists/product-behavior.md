# Product Behavior Checklist — OlympiadLab Version 1.0

**Purpose** — Review functional completeness, break and resume behavior, mathematical answer validation, and the measurability of student and parent experiences.

**Created** — 2026-12-06

**Feature** — [Version 1.0 spec](../spec.md)

**Source documents** — [Multiple-choice spec](../../003-multiple-choice-submissions/spec.md), [implementation plan](../plan.md), [research](../research.md), and [local workflows](../contracts/local-workflows.md).

**Review ownership** — The reviewer marks `[x]` once the written requirement meets the criterion. The mark records requirements quality. The review is intended for the spec author and product reviewers before task acceptance.

## Functional Completeness and Selection

- [ ] CHK001 Are official eligibility, exact grade and question count, predefined problem order, skipped folders, the repeat-test exception, and exhaustion messages specified consistently? [Completeness, Spec FR-004–FR-005]
- [ ] CHK002 Are initial folder order, test tie-breaks within a folder, and rotation after a catalog update defined well enough to determine the next eligible test? [Gap, Spec FR-005, Research Product Decisions]
- [ ] CHK003 Does the spec distinguish a repeated test ID from overlap in problem IDs across tests and state whether prior exposure affects eligibility? [Ambiguity, Spec FR-005/FR-044, Research Product Decisions]
- [ ] CHK004 Is the calendar boundary for daily quota explicit across midnight, time-zone changes, and next-day resume, including what counts as a new start? [Ambiguity, Spec FR-004–FR-005/FR-015, Q1]
- [ ] CHK005 Are configurable badge thresholds bounded and ordered where required, including whether a changed copper threshold still refers to the first positions, while preserving the approved short-test rule and all earned badges? [Ambiguity, Spec FR-017–FR-020, Q2]
- [ ] CHK006 Are review eligibility, unlimited practice, the all-submitted-and-graded hint gate, and the parent full-solution setting defined for unfinished, unattempted, and completed problems? [Ambiguity, Spec FR-012/FR-016/FR-021–FR-024, Q5]
- [ ] CHK007 Are mastery evidence, deduplication, time boundaries, threshold rounding, and the meaning of insufficient evidence stated consistently with mastery acceptance criteria? [Consistency, Spec FR-029–FR-033/SC-005]
- [ ] CHK008 Are parent report numerators, denominators, time periods, and the treatment of repeated, interrupted, or empty attempts defined for every displayed metric? [Ambiguity, Spec FR-034–FR-038/SC-010, Q3]

## Break Timing and State Transitions

- [ ] CHK009 Are active, paused, interrupted, sleeping, and graded states distinguished, including whether a running attempt returns from sleep active or requires manual resume? [Ambiguity, Spec FR-010/FR-014–FR-016, Local Workflows]
- [ ] CHK010 Do the requirements agree that pause, sleep, and app closure stop the official clock, that a permitted resume has no break countdown, and that PlayBreak behavior is outside scope? [Consistency, Spec FR-015/SC-007 and Scope Boundaries]
- [ ] CHK011 Are the supported pause and resumption settings and the disposition of an interrupted attempt when resumption is disabled sufficiently explicit to determine its result, quota, and review eligibility? [Coverage, Spec FR-010/FR-012/FR-015–FR-016]
- [ ] CHK012 Do the acceptance criteria specify precedence when expiry, final submission, pause, or explicit finish coincide, and define one grading outcome? [Edge Case, Spec FR-008/FR-010/FR-015 and Edge Cases]

## Mathematical Answer Requirements

- [ ] CHK013 Are accepted input forms, locale behavior, and numeric magnitude and precision limits stated for student input and authored answer keys? [Gap, Spec FR-007–FR-008, Research Assessment]
- [ ] CHK014 Do the requirements distinguish format errors from valid incorrect answers and define the allowance impact of each, including blank, malformed, and out-of-range responses? [Clarity, Spec FR-007–FR-008 and Edge Cases]
- [ ] CHK015 Are exact equivalence and exception semantics objective, including disclosed precision, rounding ties, and whether the tolerance boundary is inclusive? [Measurability, Spec FR-007/SC-002, Research Assessment]
- [ ] CHK016 Do the product and feature specs define the multiple-choice rule consistently as a maximum of one accepted official submission, with zero required for skipped questions and no consumption while selecting options? [Consistency, Spec FR-008/FR-010, Multiple-Choice FR-001–FR-003/SC-002]
- [ ] CHK017 Are accepted-answer and score requirements consistent for submitted responses, retries, duplicate requests, resumption, changed content, and later review? [Coverage, Spec FR-008–FR-011/FR-016, Multiple-Choice FR-003–FR-005]
- [ ] CHK018 Are content accuracy, provenance, and publishability requirements clear when a source lacks a verified key, hints, solutions, figures, or usage rights? [Completeness, Spec FR-039–FR-045, Test Content Contract]

## User Experience and Acceptance Criteria

- [ ] CHK019 Are minimum supported layouts, text scaling, scrolling, and figure enlargement described with objective readability and clipping criteria? [Measurability, Spec FR-052–FR-053/NFR-002/SC-006]
- [ ] CHK020 Are keyboard operation, focus order, screen-reader identification of math and image-only choices, and an equivalent description for charts specified as requirements? [Gap, Spec NFR-002/FR-032/FR-052–FR-053, Plan Constitution Check]
- [ ] CHK021 Are status and guidance requirements measurable for a missing grade, exhausted bank, invalid answer, paused or expired test, and unavailable badge or hint? [Coverage, Spec FR-005–FR-008/FR-013/FR-015/FR-018/FR-022/FR-035]
- [ ] CHK022 Can reviewers determine what constitutes a successful, age-appropriate independent walkthrough for each role, with a defined task and completion criterion? [Measurability, Spec NFR-001–NFR-002/SC-010]

## Notes

- Findings below identify gaps in the documents. Each checklist item remains open for reviewer evaluation.
- `$speckit-implement` reads checklist status as a gate. Reviewer decisions control the checkboxes.
- **Open selection policy** — FR-005 fixes per-profile folder rotation but leaves ordering within the eligible pool and cross-folder problem exposure unresolved. The daily boundary remains open in Q1.
- **Break behavior gap** — FR-015 establishes that sleep stops the clock and that a permitted manual resume has no wait. The post-wake state for a test that was actively running at sleep is less explicit than the deliberately paused scenario.
- **Numeric and choice wording** — The plan adds a numeric input bound and concrete rounding and tolerance semantics. FR-007 does not specify them at the student-facing boundary. Multiple-Choice FR-002 says “exactly one” while skipped problems can have zero accepted submissions.
- **Remaining decisions and UX** — Badge overrides, reporting denominators, and review access remain in Q2, Q3, and Q5. Accessibility appears in the plan, while the spec leaves keyboard and screen-reader outcomes open and does not quantify supported layouts or text scaling.

# Data Protection and Compatibility Checklist — OlympiadLab Version 1.0

**Purpose** — Review persistence, recovery, backward compatibility, child privacy, and failure-case requirements.

**Created** — 2026-12-06

**Feature** — [Version 1.0 spec](../spec.md)

**Source documents** — [Named profiles](../../002-named-student-profiles/spec.md), [constitution](../../../.specify/memory/constitution.md), [data model](../data-model.md), and [local workflows](../contracts/local-workflows.md).

**Review ownership** — The reviewer marks `[x]` once the written requirement meets the criterion. The mark records requirements quality. The review is intended for the spec author and product reviewers before task acceptance.

## Persistence and Recovery Measurability

- [ ] CHK001 Is the complete durable record set defined for profiles, rules, official state, review activity, achievements, analytics, and all content versions referenced by history? [Completeness, Spec FR-011/FR-014/FR-046–FR-049, Named Profiles FR-005/FR-008]
- [ ] CHK002 Is the point where a submission becomes acknowledged defined so the selected answer, consumed allowance, correctness, and remaining state are recoverable together? [Measurability, Spec FR-008/FR-014/NFR-003, Multiple-Choice FR-004]
- [ ] CHK003 Are maximum acceptable losses for drafts, navigation, and elapsed time separately quantified, and are early exit and saving preferences bounded by that guarantee? [Gap, Spec FR-012/FR-014–FR-015/NFR-003, Q1]
- [ ] CHK004 Are error outcomes and data guarantees explicit when saving, finalization, backup, or recovery is interrupted by disk failure, missing assets, or app termination? [Coverage, Spec FR-014/FR-048–FR-051 and Edge Cases, Local Workflows]

## Backward Compatibility and Restore

- [ ] CHK005 Does the spec define which prior database, backup, and content formats are supported, and what outcome to require for newer, corrupt, or otherwise unsupported versions? [Ambiguity, Spec FR-042/FR-047–FR-051, Local Workflows]
- [ ] CHK006 Are data-preservation requirements equivalent across routine upgrades, replacing the app, and restoring compatible backups, including paused attempts, duplicate-name profile ownership, and historical grades? [Consistency, Spec FR-002/FR-046–FR-051, Named Profiles FR-003/FR-005/FR-008]
- [ ] CHK007 Is the expected outcome for retired, revised, and conflicted content documented so historical references and grading remain interpretable across imports and updates? [Coverage, Spec FR-011/FR-042/FR-044/FR-047, Test Content Contract]
- [ ] CHK008 Are backup completeness and integrity measurable for learning records, settings, referenced historical figures, and post-restore profile access? [Measurability, Spec FR-049–FR-051/SC-008, Local Workflows]
- [ ] CHK009 Are approval requirements, failure communication, cancellation, and the recovery outcome after a partially completed restore or migration mutually consistent? [Consistency, Spec FR-048–FR-051, Constitution III/X, Local Workflows]
- [ ] CHK010 Are release data-preservation acceptance criteria defined in terms of record equivalence and retained historical evidence, rather than successful reopening alone? [Measurability, Spec FR-047/FR-051/NFR-004/SC-008]

## Child Privacy and Access Boundaries

- [ ] CHK011 Are the allowed and prohibited accesses defined by role and profile, including same-name profiles, parent-only solutions, developer records, and profile switches? [Completeness, Spec FR-001–FR-003/FR-024/FR-054–FR-057, Named Profiles FR-003–FR-007]
- [ ] CHK012 Are setup, forgotten credentials, relaunch, and restore access outcomes specified so that a missing credential cannot expose a child's records or unlock a protected role? [Gap, Spec FR-003/FR-049–FR-050/FR-057, Named Profiles FR-004–FR-008, Local Workflows]
- [ ] CHK013 Does the specification define necessary child data and privacy boundaries for display names, notes, diagnostics, exported backups, and the separate developer store? [Ambiguity, Spec FR-027/FR-046/FR-049/FR-055–FR-057, Constitution VIII]
- [ ] CHK014 Are offline core workflows and the external transmission boundary explicit, including whether any Version 1.0 workflow can transmit child data and how absent authorization is handled? [Clarity, Spec FR-057/NFR-005/SC-009 and Scope Boundaries]
- [ ] CHK015 Are ownership and disclosure requirements for a parent-exported backup, including what may be present and how access is protected outside the active app, expressed as user-facing acceptance criteria? [Gap, Spec FR-049–FR-050/FR-057/NFR-005, Local Workflows]
- [ ] CHK016 Do developer-mode requirements specify which diagnostics may include student information and whether any operation on real records is supported, consistent with isolation and authorization requirements? [Clarity, Spec FR-054–FR-057, Local Workflows]

## Notes

- Findings below identify gaps in the documents. Each checklist item remains open for reviewer evaluation.
- `$speckit-implement` reads checklist status as a gate. Reviewer decisions control the checkboxes.
- **Unmeasured crash-loss tolerance** — Acknowledged submissions must survive. Q1 still leaves the maximum loss for elapsed time, navigation, and unsubmitted work open.
- **Unknown compatibility window** — FR-047–FR-051 refer to compatible or supported data without naming the compatibility range. The recovery contract adds outcomes for unsupported and partially staged data that need traceable acceptance criteria.
- **Restore and privacy requirements** — The plan and contracts describe device-local credentials and reauthorization on restore. The spec needs clearer outcomes for lost credentials, exported backup protection, and limits on personally identifying information in diagnostics.

# Test Content Contract — Version 1

This is the proposed canonical folder interface. Existing source archives remain staging material.

## Package shape

```text
<Test bank folder>/
├── manifest.json
└── assets/
    ├── diagram.png
    └── option-b.png
```

| Manifest section | Required semantics |
| --- | --- |
| Header | Supported schema version, stable folder ID, title, subject ID. Current student-facing subject is math. |
| Tests | Stable test ID, positive revision, title, supported eligible grades, ordered problem revision references, provenance and optional source metadata. The selection engine uses the exact length and preserves order. Each stable problem ID occurs at most once within a test. The same ID may appear in different tests. |
| Problems | Stable problem ID and positive revision, grade applicability, source difficulty, hierarchical topic IDs, ordered statement and figure blocks, grading rule, ordered progressive hints, approved worked solution, attribution and usage rights. Reference definitions by exact revision. |
| Figures | Safe relative path under `assets/`, allowed media type, decoded size, SHA-256, and useful accessibility text. Image-based answer choices have their own stable option IDs and descriptions. |
| Grading | Tagged numeric or single-choice rule. Numeric uses exact acceptable values as signed decimal or fractional strings, or an explicitly disclosed rounding/tolerance rule. The same 12-digit component limit applies to author keys and student input, excluding signs and separators. Rounding uses half-away-from-zero and tolerance is inclusive. Choice options have stable IDs, text and/or image, and exactly one valid correct ID. |
| Rendering | Structured text, list, table, equation, figure blocks. Use a supported MathML subset generated from typed elements for fractions, exponents, radicals and equations. Require accessible text equivalents. Assets are validated PNG/JPEG in the first contract, with figures and graphs authored or converted to those formats. |

Optional source time limits and source points are informational. OlympiadLab uses the official attempt rules and scoring in the spec. Staging packages with missing keys, hint or solution requirements, or rights metadata are not eligible for student publication.

## Import outcomes

- A protected parent session selects a local folder. Copy the authorized regular files into managed staging before releasing the security scope. Validate shape, SHA-256, references and paths, every problem’s grade applicability, supported notation and grading rules, decoded asset bounds, stable identities, revision conflicts and duplicate problem IDs within a test. Report errors with relative file and item IDs.
- Reject path traversal, links, network resources, unrecognized active content, and inconsistent revisions. Treat a repeat import of identical content as idempotent. A changed revision with the same ID and revision number is a conflict. A new revision can supersede an earlier one without altering any historical references.
- Publish catalog rows only after validated assets are available immutably. A failed import leaves eligibility and earlier records intact. Clean up only unpublished staging and confirmed unreferenced temporary files.
- Track Draft, Pending Review, Approved and Rejected per exact revision. Structural success moves a Draft to Pending Review. An authorized parent or developer checks questions, answers, hints, explanations, figures, grade applicability and applicable rights and records reviewer identity, time, revision and decision. The official selector requires approval for the test and all referenced problem revisions. Rejecting a candidate does not replace the currently approved revision. Revised content requires fresh approval. Preserve approved historical revisions. Structured validation does not do mathematical verification.

See the [local workflows](local-workflows.md) for eligibility and the [data model](../data-model.md) for historical linkage.

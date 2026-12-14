---
name: verify-milestone
description: Independently verify a milestone in a fresh context and report reproducible evidence for its acceptance criteria.
---

1. Read the approved brief, referenced acceptance criteria, and candidate diff or revision. Use the spec to decide what success means.
2. Inspect test entry points before running them. Run applicable checks within the approved scope and compare results with independent inputs where available. Do not rewrite tests to resolve a failure.
3. Report the candidate identity and relevant tool, cluster, or image versions. For each acceptance ID, give **pass**, **fail**, or **blocked**, the command or inspection, and the result. Cite paths or line numbers for findings.
4. Return only useful evidence and the smallest actionable findings. Do not edit files or commit. Redact credentials and keep raw logs out of the report.

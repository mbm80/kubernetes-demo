---
name: spec-to-checks
description: Turn a proposed Cluster Observatory milestone into a bounded task brief with measurable acceptance criteria.
---

1. Read the product spec and only the ADRs relevant to the slice.
2. State the outcome, scope, exclusions, dependencies, and allowed operations. Write down any assumption that needs the user's decision.
3. Give each check an ID, an expected observation, a verification method, and a deadline for asynchronous work. Use an independent source such as `kubectl` when checking displayed cluster state.
4. Identify setup and cleanup for stateful checks. Distinguish automated assertions from human inspection.
5. Hand off the brief for approval before implementation. Update the spec when acceptance changes rather than silently adjusting the test.

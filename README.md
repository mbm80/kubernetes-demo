# Cluster Observatory

Cluster Observatory is a Windows PowerShell lab for learning Kubernetes and practicing spec-driven engineering with OpenCode. The roadmap starts with local Git and independent verification, then adds a read-only dashboard in kind and a disposable workload for scaling, self-healing, rolling updates, and rollback.

- [Product spec and acceptance criteria](docs/spec.md)
- [M0 workflow baseline and evidence](docs/milestones/000-workflow-baseline.md)
- [Architecture decisions](docs/adr/)

## Engineering workflow

Open this directory in **OpenCode Desktop V2**. On the inspected machine Desktop is `2.5.1`, while the bare `opencode` command in PowerShell resolves to CLI `1.19.6`; the project configuration uses V2 syntax.

1. **Plan**: Write a short brief with scope, exclusions, acceptance IDs, relevant decisions, and the operations that need approval. Use the `spec-to-checks` skill. The human approves the brief before Build edits.
2. **Build**: Implement and run the checks for that slice. Send Verify the brief and spec paths, candidate revision or staged diff, test entry points, known gaps, and approved lab operations. A separate transcript is unnecessary.
3. **Verify**: Ask Build to start a **new `verify` child session** for that candidate. The child uses the `verify-milestone` skill, independently inspects the diff and runs applicable checks, then returns pass/fail/blocked evidence to the parent. Approve only the required shell commands; review any script before authorizing it. Tool permissions do not sandbox a shell process.
4. **Correct and checkpoint**: Allow up to two fix-and-reverify rounds, using a fresh child for each candidate. Escalate unresolved findings or spec changes to the human. With approval, checkpoint the milestone and record evidence tied to the inputs tested.

Use a capable reasoning model for architecture, RBAC, and infrastructure review. Local Qwen is a candidate for bounded tasks with explicit checks after confirming it can use the tools the task needs. Leave model selection in the session until exact provider/model IDs and access are verified; the verifier inherits the parent model by default. Hosted model access is a development choice and is separate from application runtime.

Git is the source of truth for specs, decisions, and verification. Obsidian is optional for personal learning notes: record a prediction, the actual result, and a link back to the repo. Vault writes outside this project require approval.

## Local lab roadmap

The cluster setup begins at M1. Use `.tools/` for approved portable tools and `.local/` for the private kubeconfig, evidence logs, and cache artifacts. Docker startup, downloads, cluster creation, and teardown have separate approval gates. The runtime entry points are added when their milestones are approved.

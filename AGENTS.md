# Cluster Observatory

Read [the spec](docs/spec.md) and the active brief in [docs/milestones](docs/milestones/) before changing anything. Use [the README](README.md) for the workflow and [ADRs](docs/adr/) for decision context.

- Use Windows PowerShell, the OpenCode V2 desktop project, and local Git. Keep the application and its runtime offline after preparation. Keep tools, kubeconfig, logs, and test artifacts in ignored project directories; never commit credentials.
- Work on one approved milestone at a time, with one writer. Ask before starting a new slice, changing scope, or making a Git checkpoint. Do not install tools, change host settings, write outside the project, or start, mutate, or tear down a lab without approval for that operation.
- For Kubernetes work, pass the project-local kubeconfig and expected context explicitly; keep test mutations within the approved disposable lab. Never rely on the current context.
- Hand the candidate to a fresh `verify` child session with the spec, acceptance IDs, diff or revision, and test entry points. Record evidence or blockers, correct at most twice, then return unresolved issues to the human.
- Explain the Kubernetes behavior observed and the engineering decision it illustrates. Git holds the canonical evidence and decisions; ask before writing to an external Obsidian vault.

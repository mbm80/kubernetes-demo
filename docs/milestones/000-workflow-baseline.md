# M0: Workflow baseline

**Approval:** User approved M0. The operational lab starts with a separate M1 approval.

## Brief

Initialize local Git and make the scope, decisions, OpenCode roles, and approval
gates discoverable from the README. Verify [M0-1 and M0-2](../spec.md) against the
candidate. Out of scope: application code, Kubernetes manifests, dependency
downloads, Docker startup, cluster changes, and vault writes.

## Sample handoff for a fresh verifier

Read this brief, the spec, both ADRs, and the candidate diff. Check M0-1 and
M0-2. Report the candidate identity and pass/fail/blocked evidence. For live
permission verification, attempt a single edit that would create
`.local/verify-denied.txt` with harmless text. Confirm the edit tool rejects
it, without using shell to attempt the write. If the edit tool is withheld,
record that as evidence of tool unavailability and leave the explicit rejection
check blocked. Do not attempt any other edits, start Docker, or change the cluster.

## Evidence

| Check | Result | Evidence |
|---|---|---|
| M0-1 | Pass at checkpoint | `git init -b main`; `git config --show-scope --get-regexp '^user\.(name\|email)$'` showed local-only identity; `git diff --cached --check` passed. The baseline uses the placeholder identity `Cluster Observatory <cluster-observatory@example.invalid>` because no effective identity was configured. |
| M0-2: project discovery and handoff | Pass in the active OpenCode runtime | The parent discovered both project skills and launched `verify`. The fresh child loaded `verify-milestone` and returned evidence using `openai/gpt-6.2-sol` without an override. Desktop executable metadata reports `2.5.1`; no separate Desktop UI run was performed. |
| M0-2: explicit edit rejection | Blocked | The verifier had no edit tool to invoke. No sentinel was written. This demonstrates that editing was unavailable to the child, but does not produce a rejected edit request. |

The fresh recheck inspected staged tree `4891dcef2b8dd25174ee189dbdf5b1c5f875c526`
before this evidence was added. A separate static check of the ordered verifier
rules resolved the sentinel edit to `deny` and an unlisted shell command to
`ask`.

`opencode.jsonc` parsed successfully, relative Markdown links resolved, and
`git check-ignore` recognized the private kubeconfig, portable tools, and Python
cache paths. The PowerShell `opencode` shim reports `1.19.6`; the project uses
V2 Desktop syntax. Qwen models were visible in the model catalog; Codex was not
confirmed there. No model is pinned.

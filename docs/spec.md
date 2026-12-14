# Cluster Observatory — product specification

## Outcome

From a Windows PowerShell workspace, run a small dashboard in a single-node kind
cluster. Observe real Kubernetes state while driving a separate demonstration
workload from `kubectl`. The repo should also show how the work was specified,
approved, independently verified, and checkpointed without a remote repository.

## First release

- One Python standard-library service serves plain browser assets and a normalized Kubernetes snapshot. The browser reaches it through loopback port forwarding.
- The snapshot lists Nodes and the demo namespace's Deployments, ReplicaSets, Pods, and Services. Show node readiness, Deployment desired/updated/ready/available replicas and rollout conditions, Pod phase/readiness/restarts, and Service type and ports. Service listing alone does not establish traffic health.
- Refresh about every five seconds. Show the data timestamp, mark the last good snapshot stale after a failed read, and show an explicit error if no snapshot is available. Kubernetes resource lists are fetched separately and can briefly disagree.
- The app uses a dedicated read-only ServiceAccount. The demo workload has a readiness probe, exposes its version, and can be changed without replacing the dashboard.
- After approved preparation of tools and images, the runtime and demo work offline. No external runtime service, remote repo, registry serving local images, hosted frontend assets, or LLM calls are needed.

Out of scope: dashboard mutations, cross-namespace navigation, metrics history,
ingress, autoscaling, multi-node failover, and continuous delivery.

## Acceptance criteria

| ID | Expected observation |
|---|---|
| M0-1 | Local Git, a repo-local commit identity, a spec, the first ADRs, and an approved checkpoint are in place. |
| M0-2 | Desktop V2 discovers `verify` and both skills. A fresh verifier handles the M0 sample brief and an intentional, harmless edit attempt is denied. Record the model used where known; only verified selectable IDs may be pinned. |
| M1-1 | Approved Linux Docker engine is reachable; pinned kind, node image, and compatible `kubectl` create a Ready node with the project-local kubeconfig. |
| M1-2 | The lab preflight rejects a missing kubeconfig or an unexpected cluster context before mutation. |
| M2-1 | The loopback dashboard lists all five resource kinds. An acceptance check compares representative fields and replica counts with `kubectl`; the browser renders the state and its timestamp. |
| M2-2 | Automated tests cover first-read failure and staleness after prior success. Authorization checks show the ServiceAccount cannot read Secrets, write workloads, or list workload resources outside the demo namespace. |
| M3-1 | Scale `1 → 3 → 1`; ready replicas converge in Kubernetes and the dashboard. Delete one demo Pod; a new UID becomes ready while the desired count stays unchanged. |
| M3-2 | Roll from locally loaded `v1` to `v2`, then undo to `v1`. Verify the deployed image and the workload's response at each completed revision. Demo assertions have deadlines and restore a known starting state. |
| M4-1 | With internet access unavailable after preparation, the documented entry point can create fresh workload Pods from preloaded images and pass the demo. Test failures return a nonzero exit code and usable diagnostics. |
| M4-2 | A fresh verifier can follow the README from approved prerequisites and record a reproducible result with tool and image versions. |

Later briefs can refine timeouts and test fixture names without changing the
promised behavior. Changes to criteria require human approval.

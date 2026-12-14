# M2: Live dashboard

**Approval:** The user approved building and deploying the dashboard and
sample workload into the existing kind lab, including pulling their pinned
Python base and loading the locally built image into kind.

Run the observer in `observatory` and the sample workload in
`observatory-demo`. The observer lists Nodes cluster-wide and four workload
kinds in the demo namespace. Use a single local image with two entry points
and expose the dashboard through loopback port forwarding.

| ID | Verification |
|---|---|
| [M2-1](../spec.md) | Within 120 seconds of deployment, both Deployments are ready. Verify the loopback dashboard renders five resource tables and a timestamp. Compare names and representative status fields and replica counts with explicit-target `kubectl` reads. |
| [M2-2](../spec.md) | Unit tests exercise a failed first read, staleness after success, and refresh recovery. Live authorization checks confirm that the observer identity has the required lists but cannot read Secrets, write workloads, or list workload resources across namespaces. |

Rollout, rollback, scaling, and self-healing demonstration scripts are
reserved for M3. The sample Deployment stays at one replica for this slice.

## Verification evidence

The fresh `verify` child (`openai/gpt-6.2-sol`) reviewed staged tree
`0c7b5645597b26a26a5094a9b36d6f8ec14d849b` against `78b0723`, before this
evidence was added. Browser checks were performed separately in Desktop.

| ID | Result | Observation |
|---|---|---|
| M2-1 | Pass | The verifier reran `tests/Test-Dashboard.ps1`: all five resource lists, representative fields, and the timestamp matched Kubernetes. The sample's desired, updated, ready, and available counts were all `1`. Both Deployments became available within 10 seconds of creation. The browser displayed all five tables, the demo namespace, and a live refresh timestamp at `http://127.0.0.1:18080/`. |
| M2-2 | Pass | The verifier reran four Python unit tests, including first-read failure, retention after a partial refresh failure, and recovery. Live impersonation checks allowed the required lists but rejected cross-namespace workload lists, Secret reads, and Deployment writes. In the browser, simulated failures showed the initial unavailable message without rows and the stale message with the last successful timestamp and all five tables retained. The live view recovered after reload. |

Environment: PowerShell `7.6.11`, test Python `3.15.3`, container Python
`3.14.11`, kubectl client `v1.36.1`, Kubernetes server `v1.36.4`. The deployment
script uses a separate 120-second timeout for each rollout; both observed
rollouts met the brief's timing.

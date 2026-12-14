# M3: Kubernetes demonstrations

**Approval:** The user approved building and loading the `v2` image and
running scaling, Pod replacement, rollout, and rollback against `sample` in
the existing lab.

Run the scenario from one available `v1` replica. Keep the observer running
and check each completed step against the Kubernetes API and its dashboard
snapshot. The sample retains an available old Pod during the rolling update
while the new Pod meets a short minimum readiness duration.

| ID | Verification |
|---|---|
| [M3-1](../spec.md) | Check `1 → 3 → 1` via the Deployment and dashboard. Delete the sole ready sample Pod without changing the Deployment; check the ready replacement has a different UID and appears in both views. |
| [M3-2](../spec.md) | Check image and HTTP version through the sample ClusterIP Service at the `v1`, `v2`, and rolled-back `v1` endpoints. Observe old and new Pods during the update. Each step is bounded and the lab returns to one available `v1` replica. On failure after mutation, attempt the same recovery and surface any recovery error. |

Use the [README](../../README.md#kubernetes-demonstrations-m3) for preparation
and the executable consistency checks. Only the sample workload is changed.

## Verification evidence

A fresh verifier checked staged tree `f9de3fe5fa45effc12be1ed648ffec959565ec25`
against `13dab68` before this evidence was added. It used PowerShell `7.6.11`,
kind `v0.33.0`, kubectl `v1.36.1`, and Kubernetes `v1.36.4`.

| ID | Result | Observation |
|---|---|---|
| M3-1 | Pass | `.\scripts\Invoke-Demo.ps1 -DashboardPort 18080` confirmed `1 → 3 → 1` in Kubernetes and the dashboard. After the sole Ready Pod was deleted, both agreed on the Ready replacement: UID `08694d6a…` → `bb338737…`. Desired replicas remained at one during replacement. |
| M3-2 | Pass | The rerun confirmed deployed images `m2-v1 → demo-v2 → m2-v1` and sample ClusterIP HTTP responses `v1 → v2 → v1`. The dashboard showed the Ready old Pod alongside the new Pod during rollout. Final reads confirmed one Ready and available `v1` replica. |

The initial verifier found that a stalled `kubectl exec` stream could outlive
the Service probe deadline. The corrected probe bounds the local process
within the Service check's 20-second budget, including during recovery. The
fresh verifier confirmed stdout on success, reporting of a nonzero exit, and
timeout of a 30-second sleeper in 1.028 seconds with a one-second budget.
An injected dashboard failure at three desired replicas also confirmed that
the scenario restored the `v1` baseline and surfaced the original error.

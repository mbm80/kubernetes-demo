# M1: Local kind cluster

**Approval:** The user approved downloading kind into `.tools/`, pulling the
pinned kind node image into Docker Desktop, and creating the disposable
single-node cluster with a project-local kubeconfig.

## Brief

Use the running Linux `desktop-linux` Docker context, kind `v0.33.0`, and the
release's Kubernetes `v1.36.4` node image by digest. Reuse Docker Desktop's
`kubectl v1.36.1`. The lab is named `cluster-observatory` and its API is bound to
loopback. Store the generated kubeconfig in `.local/kubeconfig`. Existing labs,
other kubeconfigs, host settings, and teardown are outside this approval.

| ID | Verification |
|---|---|
| [M1-1](../spec.md) | Confirm Docker reports a Linux server, kind matches the approved version, the configured image digest is in that engine, and `kubectl` reports a matching server minor version. After cluster creation, use the lab kubeconfig and context to wait up to 120 seconds for its one control-plane node to be `Ready`. |
| [M1-2](../spec.md) | Run `tests/Test-LabPreflight.ps1` to exercise missing files, wrong contexts, and non-loopback servers. These must fail locally before any API call. The actual lab kubeconfig must pass `scripts/Assert-LabTarget.ps1`. No Kubernetes mutation is needed to verify the check. |

Use the [README](../../README.md#local-lab-m1) for the setup commands and
[ADR 0002](../adr/0002-local-kind-and-image-delivery.md) for the rationale.
Keep the running cluster for the next milestone; teardown needs separate approval.

## Verification evidence

The fresh `verify` child (`openai/gpt-6.2-sol`) checked staged tree
`efe5608d018f769f3ffdce964d79de2883da464f` against base `599250f`
before this evidence was added.

| ID | Result | Observation |
|---|---|---|
| M1-1 | Pass | Docker `29.10.1` reported Linux/amd64. The kind `v0.33.0` executable matched the published SHA-256. Docker inspection matched the running control-plane image to `k8s/kind.yaml` and found its API bound to `127.0.0.1`. Using the explicit lab target, `kubectl version` reported client `v1.36.1` and server `v1.36.4`; `kubectl wait --for=condition=Ready node --all --timeout=120s` succeeded, and `get nodes` showed exactly one Ready node. |
| M1-2 | Pass | `tests/Test-LabPreflight.ps1` rejected a missing file, an unexpected context, and a non-loopback server. `scripts/Assert-LabTarget.ps1` accepted the actual lab kubeconfig using local `kubectl config view`, without an API request. |

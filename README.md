# Cluster Observatory

Cluster Observatory is a Windows PowerShell lab for learning Kubernetes and practicing spec-driven engineering with OpenCode. The roadmap starts with local Git and independent verification, then adds a read-only dashboard in kind and a disposable workload for scaling, self-healing, rolling updates, and rollback.

- [Product spec and acceptance criteria](docs/spec.md)
- [M0 workflow baseline and evidence](docs/milestones/000-workflow-baseline.md)
- [M1 local cluster and evidence](docs/milestones/001-local-cluster.md)
- [M2 live dashboard and evidence](docs/milestones/002-live-dashboard.md)
- [M3 Kubernetes demonstrations and evidence](docs/milestones/003-kubernetes-demonstrations.md)
- [M4 offline rehearsal and evidence](docs/milestones/004-offline-repeatability.md)
- [Architecture decisions](docs/adr/)

## Engineering workflow

Open this directory in **OpenCode Desktop V2**. On the inspected machine Desktop is `2.5.1`, while the bare `opencode` command in PowerShell resolves to CLI `1.19.6`; the project configuration uses V2 syntax.

1. **Plan**: Write a short brief with scope, exclusions, acceptance IDs, relevant decisions, and the operations that need approval. Use the `spec-to-checks` skill. The human approves the brief before Build edits.
2. **Build**: Implement and run the checks for that slice. Send Verify the brief and spec paths, candidate revision or staged diff, test entry points, known gaps, and approved lab operations. A separate transcript is unnecessary.
3. **Verify**: Ask Build to start a **new `verify` child session** for that candidate. The child uses the `verify-milestone` skill, independently inspects the diff and runs applicable checks, then returns pass/fail/blocked evidence to the parent. Approve only the required shell commands; review any script before authorizing it. Tool permissions do not sandbox a shell process.
4. **Correct and checkpoint**: Allow up to two fix-and-reverify rounds, using a fresh child for each candidate. Escalate unresolved findings or spec changes to the human. With approval, checkpoint the milestone and record evidence tied to the inputs tested.

Use a capable reasoning model for architecture, RBAC, and infrastructure review. Local Qwen is a candidate for bounded tasks with explicit checks after confirming it can use the tools the task needs. Leave model selection in the session until exact provider/model IDs and access are verified; the verifier inherits the parent model by default. Hosted model access is a development choice and is separate from application runtime.

Git is the source of truth for specs, decisions, and verification. Obsidian is optional for personal learning notes: record a prediction, the actual result, and a link back to the repo. Vault writes outside this project require approval.

## Local lab (M1)

Run from the repo root in PowerShell 7.2 or newer. From Windows PowerShell
5.1, enter `pwsh -NoProfile` to open a PowerShell 7 prompt. Start Docker Desktop in Linux container
mode and confirm `docker --context desktop-linux version` shows a Linux server.
The lab uses Kubernetes `v1.36.4`. Docker Desktop's `kubectl v1.36.1` was used
here; any supported client should be within one minor version of the server.

### Prepare once (network required)

```powershell
New-Item -ItemType Directory -Force .tools | Out-Null
$download = '.tools/kind-v0.33.0.download'
Invoke-WebRequest 'https://kind.sigs.k8s.io/dl/v0.33.0/kind-windows-amd64' -OutFile $download
$expected = '4b22adaa135368c5a465d56bbd8e520cbea87272a06ca00b6078e7b81515c9fc'
if ((Get-FileHash $download -Algorithm SHA256).Hash -ne $expected) {
    throw 'kind download SHA-256 mismatch.'
}
Move-Item $download '.tools/kind-v0.33.0.exe'

docker --context desktop-linux pull kindest/node:v1.36.4@sha256:099e049362a1526b2db71494e1947aae99bd16290d7c895f2b7ea312e3cbfaed
```

### Start and inspect

```powershell
.\scripts\New-LabCluster.ps1
$lab = .\scripts\Assert-LabTarget.ps1
kubectl --kubeconfig $lab.Kubeconfig --context $lab.Context wait --for=condition=Ready node --all --timeout=120s
kubectl --kubeconfig $lab.Kubeconfig --context $lab.Context get nodes
```

If the lab already exists, skip creation and run the inspection commands. kind
runs the Kubernetes node as a Linux container; the `Ready` status is Kubernetes'
view of the node, which is separate from Docker reporting the container as
running. The preflight checks the local kubeconfig without contacting its API.
Continue to pass both the kubeconfig and context explicitly to lab commands.
Run `.\tests\Test-LabPreflight.ps1` to exercise the rejection cases without a
running cluster.

## Live dashboard (M2)

With the M1 cluster ready, prepare the pinned base image once, build the local
image, and deploy. The lab loads the built image into kind and the Pods use
`imagePullPolicy: Never`.

```powershell
docker --context desktop-linux pull python:3.14-slim@sha256:fdf871d39d588d384e803adde1436664fd3edef1edee65e75385d6336ab6f55b
docker --context desktop-linux build --pull=false --tag cluster-observatory:m2-v1 .
.\scripts\Deploy-Dashboard.ps1
```

In a PowerShell window, forward the dashboard Service:

```powershell
$lab = .\scripts\Assert-LabTarget.ps1
kubectl --kubeconfig $lab.Kubeconfig --context $lab.Context -n observatory port-forward service/observatory 18080:8080 --address 127.0.0.1
```

Open [Cluster Observatory](http://127.0.0.1:18080/) or inspect
[`/api/snapshot`](http://127.0.0.1:18080/api/snapshot). The separate `sample`
workload provides real Deployment, ReplicaSet, Pod, and Service rows in
`observatory-demo`. Readiness of the dashboard process and freshness of
Kubernetes data are separate: an API failure leaves the dashboard available
with a stale snapshot or an explicit unavailable status.

With the port forward running, use another terminal to run:

```powershell
python -m unittest discover -s tests -p 'test_*.py'
.\tests\Test-Dashboard.ps1
```

The first command exercises refresh failures without a cluster. The second
compares the live dashboard with `kubectl` and checks RBAC by impersonating
the observer's ServiceAccount. Stop the forward with Ctrl+C when finished.

## Kubernetes demonstrations (M3)

Keep the dashboard port forward running. Before the first scenario, prepare
the distinct `v2` image and apply the sample's rolling-update configuration:

```powershell
docker --context desktop-linux build --pull=false --build-arg DEMO_VERSION=v2 --tag cluster-observatory:demo-v2 .
pwsh -NoProfile -Command {
    $env:DOCKER_CONTEXT = 'desktop-linux'
    $env:KIND_EXPERIMENTAL_PROVIDER = 'docker'
    .\.tools\kind-v0.33.0.exe load docker-image cluster-observatory:demo-v2 --name cluster-observatory
    exit $LASTEXITCODE
}
$lab = .\scripts\Assert-LabTarget.ps1
kubectl --kubeconfig $lab.Kubeconfig --context $lab.Context apply -f .\k8s\dashboard\demo.yaml
```

Run the scenario from one available `v1` replica:

```powershell
pwsh -NoProfile -File .\scripts\Invoke-Demo.ps1
```

Watch the browser during the run, or read the script's output:

1. **Scale:** one replica becomes three, then returns to one. The script
   waits for both Kubernetes and the dashboard to agree.
2. **Self-heal:** delete the remaining Pod. The Deployment's desired count
   stays at one while Kubernetes creates a replacement with a new UID.
3. **Roll forward and back:** change the Pod template once to the `v2` image.
   The rolling update keeps the old ready Pod while the new one becomes
   available; the 10-second readiness duration makes the overlap easier to
   see. Roll back to the recorded `v1` revision. The script checks real
   response versions through the sample Service from inside the cluster.

The script finishes at one available `v1` replica and attempts to restore
that baseline if a step fails. A Pod UID or Deployment revision number need
not return to its original value. Re-run the scenario without reloading the
image as long as it remains in kind.

## Offline rehearsal (M4)

First complete the M1–M3 preparation so the pinned node image, the local
images `cluster-observatory:m2-v1` and `cluster-observatory:demo-v2`, and the
project's kind executable are already present. The rehearsal builds and pulls
nothing. Run from the repo root with Docker Desktop running:

```powershell
pwsh -NoProfile -File .\scripts\New-LabCluster.ps1 -Offline
pwsh -NoProfile -File .\tests\Test-OfflineLab.ps1
```

The first command creates `cluster-observatory-offline` with its own
`.local/kubeconfig-offline`. Once the separate node has booted, it removes
the default routes and blocks Docker's DNS relay **inside that node's container**.
The Kubernetes API
remains reachable via Docker's local bridge and loopback port mapping;
Windows and the primary lab keep their existing routes. No application Pods
are created until the offline checks run.

The rehearsal checks the routes, loads the cached images, verifies fresh Ready
Pods and failed public TCP and DNS requests from both workloads, and opens a
temporary loopback forward to check the dashboard and rerun M3. It prints
versions and image IDs and returns a nonzero exit code on failure. On an
already prepared offline lab, rerun only `Test-OfflineLab.ps1`; it replaces
the previous Pods so the second run also tests fresh startup. A node restart
can restore its networking, and the rehearsal will refuse to continue if it
detects that. Reapply the scoped isolation after a restart with
`pwsh -NoProfile -File .\scripts\Set-OfflineNodeIsolation.ps1`.

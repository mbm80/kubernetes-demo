# M4: Offline repeatability

**Approval:** The user approved rehearsing M4 in a separate disposable kind
lab. Restrict connectivity only inside that lab's node container. Do not
disconnect Windows, change its networking settings, or modify the primary
cluster.

The offline lab uses the pinned M1 node image and the locally prepared M2
and M3 images. Its name is `cluster-observatory-offline` and its kubeconfig is
`.local/kubeconfig-offline`. Keep the primary context separate. kind could not
bootstrap on a Docker internal bridge in this setup, so the rehearsal boots
the node from its cached image, removes its default routes, and blocks the
Docker DNS relay in that node before creating workload Pods. No downloads or
image builds are part of the rehearsal.

| ID | Verification |
|---|---|
| [M4-1](../spec.md) | Confirm the disposable node lacks default routes. Start fresh workload Pods using only the two preloaded images, confirm external TCP and DNS fail from both workloads, compare live state with Kubernetes, and rerun M3 while the isolation remains in effect. The entry point exits nonzero and explains failures. |
| [M4-2](../spec.md) | Independently follow the README from the preloaded prerequisites. Record the PowerShell, Docker, kind, and Kubernetes versions, image identities, and the acceptance outcome without relying on chat context. |

The rehearsal leaves the disposable lab available for inspection. Removing
that lab is a separate approval.

## Verification evidence

A fresh verifier checked staged tree `872b1cb8a6b5ca50812d4a81be4ee75a700a8908`
against `c256632` before this evidence was added. The documented
`pwsh -NoProfile -File .\tests\Test-OfflineLab.ps1` exited `0` in 184.6 seconds.

| ID | Result | Observation |
|---|---|---|
| M4-1 | Pass | The offline node had no IPv4 or IPv6 default route, and the Docker DNS relay rule was active before and after the run. The two fresh Pods became Ready with `imagePullPolicy: Never`: observer UID `917783ea…` and sample UID `b33b6d36…`. Both Pods failed TCP connections to `1.1.1.1:443` and `8.8.8.8:443` and failed DNS resolution of `www.iana.org.`. Dashboard and RBAC checks passed. The M3 scenario scaled `1 → 3 → 1`, replaced a deleted Pod, showed old/new Pod overlap, and observed ClusterIP HTTP versions `v1 → v2 → v1`. An injected default route caused exit `1` before deployment, and a stalled local probe hit its process timeout. |
| M4-2 | Pass for the prepared-lab rerun | The verifier followed the README using the prepared offline cluster and cached images. It repeated workload startup, without creating another cluster, pulling images, or building them. The primary node retained both default routes, its workload Pod UIDs stayed unchanged, and its dashboard remained current. |

PowerShell `7.6.11`, Docker client and engine `29.10.1`, kind `v0.33.0`,
kubectl `v1.36.1`, Kubernetes `v1.36.4`. Full Docker identities from that run:

- Offline node image: `sha256:099e049362a1526b2db71494e1947aae99bd16290d7c895f2b7ea312e3cbfaed`.
- Local `cluster-observatory:m2-v1`: `sha256:902e48b0f5c4b5dd9c63d20aa4c22be04744fa1c25c54450310042bb94188325`.
- Local `cluster-observatory:demo-v2`: `sha256:2a2b3a6b382eac4439b2fd0bda1ec3c76ee5d5c0737706edaeb67a809ad9d085`.

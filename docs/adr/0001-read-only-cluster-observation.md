# ADR 0001: Keep cluster observation separate from demo operations

**Status:** Accepted with M0 approval.

## Context

We need real cluster state and a way to trigger visible changes without giving
the dashboard a cluster operator's credentials.

## Decision

Use a small Python standard-library backend and serve static assets in the same
process. Read Kubernetes lists over HTTPS using the in-cluster CA and projected
ServiceAccount credentials. Permit Node `list` through a dedicated ClusterRole;
permit Deployment, ReplicaSet, Pod, and Service `list` through a Role in the demo
namespace. Return normalized fields, timestamps, and failure state to the
browser, never credentials. Keep scaling, pod deletion, rollout, and rollback
in the PowerShell lab via `kubectl`, targeting a separate demo workload.

## Alternatives and consequences

An official Kubernetes client would help with broader API features, but adds
dependencies for a bounded set of reads. Shelling out to `kubectl` in the
application would add a runtime binary and complicate error handling. An
interactive dashboard would make experiments convenient but enlarge its
permissions and obscure the commands being learned. The chosen design keeps the
first release small; revisit the client choice if resource watches or wider
cluster support become requirements.

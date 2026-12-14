# ADR 0002: Use kind and load images from the local Docker engine

**Status:** Accepted with M0 approval; exact versions are selected in M1.

## Context

The Windows lab must be reproducible without a remote Git repository, registry
for locally built images, or internet access during the demonstration.

## Decision

Use one kind node on an approved Linux Docker engine, plain Kubernetes
manifests, and an explicit project-local kubeconfig and expected context. Pin
the kind tools and node/base images during preparation. Build separate local
versions of the workload, load the images into kind before deploying, and use
`imagePullPolicy: Never` for locally built workloads. Access the dashboard
through loopback port forwarding.

## Alternatives and consequences

Docker Desktop's bundled Kubernetes could reuse its UI, but kind makes the
disposable cluster and node image explicit. A registry would simplify repeated
image distribution to multiple nodes but adds a service and configuration for
this single-node lab. Loading explicitly teaches that Docker and kind's node
image store are separate. A missing image fails visibly; keep prior versions
loaded for rollback. The single node can show Pod replacement and rollouts but
cannot show node failover.

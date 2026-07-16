# ADR 0001: Deploy via `helm upgrade --install` from CI, not a GitOps controller

**Status**: Accepted

## Context

The dominant pattern for Kubernetes deployment in 2026 is GitOps: a
controller (ArgoCD, Flux) running in-cluster, continuously reconciling
live state against manifests declared in a Git repository, with CI's role
reduced to "build, scan, and update a manifest repo." This platform was
explicitly scoped to *not* do that (a hard requirement, not a preference)
— `helm upgrade --install` invoked directly from GitLab CI/CD jobs is the
only deployment mechanism, for both the application and every cluster
add-on.

## Decision

Every deployment — application or platform (`gitlab/ci/platform-bootstrap.yml`) —
is a `helm upgrade --install` (or, for rollback, `helm rollback` /
a targeted `--set`) executed as a GitLab CI job step, authenticated via
OIDC-derived short-lived AWS credentials, never through an in-cluster
controller watching a Git repository.

## Consequences

**What this costs, relative to GitOps:**
- No automatic drift detection/correction. If someone `kubectl edit`s a
  Deployment directly, nothing notices or reverts it until the next
  pipeline-driven deploy overwrites it.
- No single "current desired state" view across every cluster from one
  Git ref — what's actually running in each environment is only knowable
  by asking that environment's Helm release history directly (`helm
  history`), not by reading a manifest repo.
- Rollback is a pipeline action (see `docs/rollback-strategy.md`), not a
  `git revert` that a controller picks up automatically.

**What this gains:**
- No additional in-cluster controller to operate, secure, or grant
  cluster-wide reconciliation permissions to — the credentials that can
  change a cluster's state exist only for the duration of a CI job
  (`.aws-oidc-auth`), not as a permanently-running Deployment with
  standing write access.
- Every deployment's authorization is exactly GitLab's own — the same
  Protected Environment / approval-gate model that governs everything
  else in this platform, rather than a second authorization model (who
  can merge to the GitOps repo, and how that maps to who can *actually*
  change Production) to keep synchronized with the first.
- The blue-green and canary mechanisms in this platform
  (`docs/deployment-strategies.md`) — multi-step, stateful sequences
  (deploy idle slot → smoke test → cutover; ramp weight → analyze → ramp
  again) — are naturally expressed as a sequence of pipeline stages with
  gates in between. A GitOps controller reconciling toward one declared
  end-state per commit does not naturally express "pause here and wait for
  an automated analysis to pass" without significant additional tooling
  (Argo Rollouts, Flagger) layered on top.

## Alternatives considered

**ArgoCD + Argo Rollouts** would have provided native canary/blue-green
primitives and drift detection, at the cost of introducing exactly the
GitOps model this platform was scoped to avoid, plus a second
authorization surface (ArgoCD's own RBAC/SSO) to keep aligned with
GitLab's.

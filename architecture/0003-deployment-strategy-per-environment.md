# ADR 0003: Rolling for Dev/QA/UAT, canary for Staging, blue-green for Production

**Status**: Accepted

## Context

The platform's Helm chart (`helm/sample-service/`) supports all three
deployment strategies everywhere (see `docs/deployment-strategies.md`) —
this ADR is about the *default* each environment actually uses, not a
technical limitation.

## Decision

- Development, QA, UAT: rolling (native Kubernetes `RollingUpdate`).
- Staging: canary (10% → 50% → 100%, with automated Prometheus-based
  analysis gates).
- Production: blue-green (dual-slot, instant Service-selector cutover).

## Consequences

**Why not canary everywhere, including Production**: canary's rollback
(disable the canary track) is fast, but its *cutover* to 100% is
inherently gradual — by design, since the entire point is limiting a bad
version's blast radius while it's being evaluated. Blue-green's cutover
is a single atomic Service-selector flip, which is the stronger guarantee
for Production specifically: once the idle slot has been smoke-tested,
promoting it to live is not itself a multi-minute exposure window the way
ramping canary weight is.

**Why not blue-green everywhere, including Staging**: blue-green requires
running two full-sized replica sets simultaneously (`idleReplicaCount` in
`values-prod.yaml`) — acceptable as a Production cost for the rollback
guarantee it buys, but wasteful for Staging, whose actual job is
*rehearsing* the canary mechanism itself before Production would ever need
it. Staging using canary means the canary analysis logic
(`scripts/canary-analysis.py`), the weight-ramping pipeline stages, and
the abort path are all exercised on every release — if canary were only
ever used in a break-glass scenario, the first real use of it would be
the least-tested part of the entire platform.

**Why not canary in Production too, as a second layer of safety on top of
blue-green**: considered, but rejected as complexity that doesn't pay for
itself here — Staging's canary rehearsal plus blue-green's instant
rollback already cover both "detect a bad release under partial traffic"
(Staging) and "cut losses instantly if Production still goes wrong despite
that" (blue-green's cutover-back). Running both simultaneously in
Production would mean debugging which of two traffic-splitting mechanisms
is responsible for any given request's behavior — a real operational cost
for a marginal safety gain given what Staging already provides.

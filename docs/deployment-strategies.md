# Deployment Strategies

All three strategies are rendering modes of the **same** Helm chart
(`helm/sample-service/`), selected by the `deployment.strategy` value —
there is no separate chart per strategy, and every strategy is invoked
identically from GitLab CI as `helm upgrade --install` (see
`scripts/README.md`). This document explains the mechanism behind each;
`docs/pipelines/deployment-pipeline.md` explains where each fits in the
pipeline.

## Rolling — Development, QA, UAT

**Template**: `helm/sample-service/templates/deployment.yaml`.
**Script**: `scripts/deploy-rolling.sh`.

A single Deployment, Kubernetes' native `RollingUpdate` strategy
(`maxUnavailable`/`maxSurge`, tunable per environment — UAT sets
`maxUnavailable: 0` since sign-off sessions shouldn't see a capacity dip
mid-demo). `--atomic` on the `helm upgrade` call means Helm itself rolls
back to the prior revision if the new one doesn't reach Ready within the
timeout — this is what "Automatic Rollback" means for these three
environments specifically (see `docs/rollback-strategy.md`).

Chosen for Dev/QA/UAT because: it's the fastest strategy (no ramp, no dual
infrastructure), and none of these environments carry the "instant,
zero-pod-churn rollback" requirement that justifies blue-green's extra
cost, or canary's traffic-splitting complexity that would make "which
version am I testing against" ambiguous for a QA engineer.

## Blue-Green — Production

**Templates**: `templates/deployment-blue-green.yaml`,
`templates/service-blue-green.yaml`, `templates/service.yaml`.
**Scripts**: `scripts/blue-green-deploy.sh`, `scripts/blue-green-cutover.sh`.

Two independent Deployments, `<release>-blue` and `<release>-green`, each
with its **own persisted image tag**
(`blueGreen.blue.imageTag` / `blueGreen.green.imageTag` in
`values-prod.yaml`). A deploy updates only the *idle* slot's tag — the
live slot's Deployment is untouched for the entire deploy, smoke-test, and
cutover sequence. The router Service (`service.yaml`) selects pods by
`slot: {{ blueGreen.activeSlot }}`; cutover and rollback are both nothing
more than flipping that one value and re-running `helm upgrade
--reuse-values --set blueGreen.activeSlot=<slot>` — no pod is ever
created, deleted, or restarted by a cutover. Two always-addressable
per-slot Services (`service-blue-green.yaml`) exist regardless of which
slot is active, so `scripts/blue-green-deploy.sh`'s output can be
smoke-tested (`prod-idle-slot-smoke-test` in
`gitlab/deploy/deploy-prod.yml`) before it ever receives real traffic.

Chosen for Production because it's the strategy with the strongest
guarantee: rollback is provably instant (a Service selector change,
not a rolling restart under live traffic) and provably safe to rehearse
(`scripts/verify-rollback-path.sh` proves the idle slot could receive
traffic without ever actually cutting over to it — Stage 38).

## Canary — Staging

**Templates**: `templates/deployment-canary.yaml`,
`templates/ingress-canary.yaml`, `templates/service-canary.yaml`.
**Scripts**: `scripts/canary-deploy.sh`, `canary-ramp.sh`,
`canary-promote.sh`, `canary-abort.sh`.

A `stable` Deployment (the current, proven image) and, when
`canary.enabled: true`, a second `canary` Deployment running
`canary.imageTag`. A second Ingress, annotated
`nginx.ingress.kubernetes.io/canary-weight: {{ canary.weight }}`, shares
the stable Ingress's host+path — nginx splits live traffic between the two
Deployments by that weight. No service mesh, no Istio/Linkerd, required;
this is the standard mesh-less canary pattern for ingress-nginx.
`helm/sample-service/templates/servicemonitor.yaml` relabels each pod's
`track` label onto every scraped metric, which is what lets
`scripts/canary-analysis.py` query the canary track's error rate/latency
*specifically*, separate from the stable track's.

`gitlab/deploy/deploy-staging.yml` ramps weight in two steps (10% → 50% →
100%), with an automated analysis gate at each step
(`scripts/canary-analysis.py` against Prometheus) before proceeding — see
`docs/pipelines/deployment-pipeline.md` for why two gates, not one.

Chosen for Staging because this is where the canary mechanism itself gets
rehearsed — weight ramping, automated pass/fail analysis, promote/abort —
before Production would ever need it for real. (Production uses
blue-green, not canary — see the ADR in `architecture/` for the tradeoff.)

## Overriding the default per deploy

Every environment's `values-<env>.yaml` sets a default
`deployment.strategy`, but any deploy can override it:
`--set deployment.strategy=canary` on an otherwise-rolling environment, for
instance (see `gitlab/deploy/hotfix-pipeline.yml`, which deliberately
overrides Staging's canary default back to rolling for speed). The chart
supports all three everywhere; only the *default* is environment-specific.

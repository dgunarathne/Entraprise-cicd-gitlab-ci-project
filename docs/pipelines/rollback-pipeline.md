# Rollback Pipeline

Full mechanism and decision guidance: [`../rollback-strategy.md`](../rollback-strategy.md).
This document covers how the pipeline *itself* is structured — the jobs
live in [`gitlab/rollback/`](../../gitlab/rollback/).

## Two triggering patterns

**Automatic** (`automatic-rollback.yml`): every job uses
`rules: - when: on_failure` against a `needs:` on the environment's own
verification job (`smoke-test-dev`, `regression-test-qa`,
`prod-health-validation`, etc.). GitLab runs these automatically — no
"Run pipeline" click, no polling, no separate trigger mechanism — the
moment the job it depends on fails. This is the entire "Automatic
Rollback" implementation; there is no additional automation layer sitting
outside the pipeline watching for failures.

**Manual, via "Run pipeline"** (`manual-rollback.yml`, `image-rollback.yml`,
`helm-rollback.yml`, `emergency-rollback.yml`, `database-rollback.yml`):
every job in these five files is gated on `$CI_PIPELINE_SOURCE == "web"`
plus a match on `$ROLLBACK_ENVIRONMENT` and (except manual-rollback)
`$ROLLBACK_TYPE` — an operator sets these as pipeline variables when
clicking "Run pipeline" in the GitLab UI, and only the one job matching
both variables appears as runnable. This is the same pattern
`gitlab/deploy/dr-pipeline.yml` uses for `DR_SCOPE`/`DR_TARGET_ENVIRONMENT`.

## Why five separate files instead of one parameterized rollback.yml

Each rollback type has a genuinely different blast radius and a different
script it calls (`rollback-helm.sh` vs. `rollback-image.sh` vs.
`blue-green-cutover.sh` vs. a `CONFIRM_DATA_LOSS`-gated Alembic downgrade).
Collapsing them into one job with an internal `if/else` on `$ROLLBACK_TYPE`
would make the single most safety-critical part of this platform harder to
audit at a glance — anyone reviewing "what does triggering an emergency
rollback actually do" should be able to open `emergency-rollback.yml` and
read the entire blast radius in one file, not trace through a branching
script.

## The full list, cross-referenced

| Type | File | Script | Gate |
|---|---|---|---|
| Automatic | `automatic-rollback.yml` | `rollback-helm.sh` (dev/qa/uat), `canary-abort.sh` (staging), `blue-green-cutover.sh` (prod) | None — fires on failure |
| Manual | `manual-rollback.yml` | `rollback-helm.sh` | `ROLLBACK_ENVIRONMENT` |
| Image | `image-rollback.yml` | `rollback-image.sh` | `ROLLBACK_ENVIRONMENT` + `ROLLBACK_TYPE=image` |
| Helm | `helm-rollback.yml` | `rollback-helm.sh` | `ROLLBACK_ENVIRONMENT` + `ROLLBACK_TYPE=helm` |
| Emergency | `emergency-rollback.yml` | `blue-green-cutover.sh` + incident-channel page | `ROLLBACK_ENVIRONMENT=prod` + `ROLLBACK_TYPE=emergency`, 1 approver (reduced from 2) |
| Database | `database-rollback.yml` | Alembic `downgrade -1` via the chart's migration Job | `ROLLBACK_ENVIRONMENT` + `ROLLBACK_TYPE=database` + `CONFIRM_DATA_LOSS=yes` |

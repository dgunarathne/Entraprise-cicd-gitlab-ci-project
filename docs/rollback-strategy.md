# Rollback Strategy

Six distinct rollback types, each solving a different failure mode. The
pipeline mechanics (which GitLab job, which trigger) are in
`docs/pipelines/rollback-pipeline.md`; this document covers *when to use
which one* and what each actually does underneath.

## The six types

### Automatic Rollback

**Trigger**: a post-deploy verification job fails
(`smoke-test-dev`, `regression-test-qa`, `uat-smoke-test`,
`canary-analysis-1`/`canary-analysis-2`, or `prod-health-validation`).
**Mechanism**: `gitlab/rollback/automatic-rollback.yml`'s matching job runs
automatically (`rules: when: on_failure`) — no human intervention.
Dev/QA/UAT call `scripts/rollback-helm.sh` (`helm rollback` to the prior
revision); Staging calls `scripts/canary-abort.sh` (disables the canary
track, 100% of traffic already on stable); Production calls
`scripts/blue-green-cutover.sh` back to the previously-active slot.
**Use when**: you don't need to use it — this is the default, always-on
safety net. It exists specifically so a bad deploy's blast radius is
capped at "however long the verification job takes to fail," not "however
long until someone notices."

### Manual Rollback

**Trigger**: an on-call engineer runs the pipeline manually ("Run
pipeline" with `ROLLBACK_ENVIRONMENT` set).
**Mechanism**: `gitlab/rollback/manual-rollback.yml`, same
`scripts/rollback-helm.sh` as the automatic dev/qa/uat path, optionally
targeting a specific `ROLLBACK_REVISION` rather than just "one revision
back."
**Use when**: something's wrong that automatic verification didn't catch
— a slow-burning issue that only shows up 20 minutes after the health
checks already passed, a business-logic bug the smoke test doesn't cover,
or a decision to revert for a non-technical reason (a stakeholder asked
for it, a licensing issue was discovered).

### Image Rollback

**Trigger**: manual, `ROLLBACK_TYPE=image`.
**Mechanism**: `scripts/rollback-image.sh` — re-deploys a prior immutable
tag while keeping the *current* chart and values.
**Use when**: the infrastructure/chart is healthy and only the
application image is bad. The distinction from Helm Rollback below
matters when a chart or values change has *also* shipped since the last
good image — an Image Rollback keeps that chart/values improvement while
still reverting the bad code.

### Helm Rollback

**Trigger**: manual, `ROLLBACK_TYPE=helm`.
**Mechanism**: `scripts/rollback-helm.sh` — `helm rollback` to a prior
release revision, reverting chart, values, AND image together as one
unit.
**Use when**: a bad *chart or values* change needs undoing, not just a bad
image — e.g. a values file change that misconfigured resource limits or
broke the ExternalSecret mapping.

### Emergency Rollback

**Trigger**: manual, Production only, `ROLLBACK_TYPE=emergency`.
**Mechanism**: `gitlab/rollback/emergency-rollback.yml` — pages the
incident channel immediately (before the rollback even completes, so
responders are engaged regardless of outcome), then
`scripts/blue-green-cutover.sh`. Targets the `production-emergency`
GitLab Protected Environment, configured for **1** required approver
instead of Production's normal 2 — the bypass of the standard gate is a
GitLab Protected Environment configuration difference, not an absence of
approval.
**Use when**: SEV-1, Production, and getting a second approver would cost
more time than the incident is worth. This is the only rollback type
that deliberately trades governance rigor for speed — every other type
keeps the platform's normal approval posture.

### Database Rollback

**Trigger**: manual, `ROLLBACK_TYPE=database`, plus
`CONFIRM_DATA_LOSS=yes` (the job refuses to run without it).
**Mechanism**: `gitlab/rollback/database-rollback.yml` runs
`helm/sample-service/templates/job-migration.yaml` with
`migrationJob.command` overridden to `alembic downgrade -1` — the exact
inverse of `gitlab/deploy/db-migration-pipeline.yml`'s `upgrade head`.
**Use when**: a schema migration itself is the problem, not the
application code. This is deliberately the most-gated rollback type and
is never wired into Automatic Rollback — a schema downgrade can discard
data an up-migration's new columns already captured, which no other
rollback type can do (every other type only ever touches running code,
never persisted state), so it's a judgment call every time, not a
health-check-triggered reflex.

## Decision guide

```
Is it Production and a SEV-1 where every minute matters?
  → Emergency Rollback

Did a database migration ship as part of this change and IT is the problem?
  → Database Rollback (after confirming no other rollback type would suffice)

Is the chart/values healthy and only the image is bad?
  → Image Rollback

Did a chart or values change (not just the image) break something?
  → Helm Rollback

None of the above, just "go back to what was working"?
  → Manual Rollback

Did a verification job already catch it?
  → Automatic Rollback already ran — check the pipeline, not this list
```

Full incident-response procedure, including who's authorized to trigger
each type and the communication expectations during a rollback:
`runbooks/incident-response.md` and `runbooks/rollback-runbook.md`.

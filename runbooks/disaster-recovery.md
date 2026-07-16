# Runbook: Disaster Recovery

For when an entire cluster or environment is gone — not a bad deploy (see
`rollback-runbook.md` for that), but the infrastructure or the
application's presence in it. Mechanism:
`gitlab/deploy/dr-pipeline.yml`; design rationale:
`docs/pipelines/specialty-pipelines.md#disaster-recovery-pipeline`.

## Decision tree: which scope?

```
Can you `aws eks describe-cluster` and get a healthy response?
├─ No  → DR_SCOPE=infra (the cluster itself needs to be rebuilt)
└─ Yes → Can you `kubectl get namespace <env>` and see the app's resources?
         ├─ No  → DR_SCOPE=app (cluster's fine, the app's presence isn't)
         └─ Yes → This isn't a DR scenario — see rollback-runbook.md instead
```

## RTO/RPO expectations

| Scope | Expected time | What's restored |
|---|---|---|
| `app` | 15-30 minutes | Application redeployed at last known-good image tag (read from Prometheus, not local Helm history — see below). Database state is whatever the RDS instance/snapshot already has; this pipeline does not restore database backups. |
| `infra` | 45-90 minutes (EKS cluster creation alone takes ~15-20 min) | Full VPC/EKS/IAM stack from Terraform, followed by `DR_SCOPE=app` to restore the application on top |

**Data loss**: `DR_SCOPE=app` and `DR_SCOPE=infra` both restore
application code and configuration, not data. If the incident also
affected the database, that's a separate RDS restore-from-snapshot
procedure outside this pipeline's scope — coordinate with whoever owns
the database backup policy before considering the DR complete.

## Who's authorized to trigger this

Platform Engineering on-call, or Engineering leadership during a declared
SEV-1 with no Platform Engineering on-call available. This is a "Run
pipeline" action requiring `DR_CONFIRM=yes` — there's no automatic
trigger, deliberately: DR is a judgment call about scope
(`infra` vs. `app`) that shouldn't be automated based on alert state
alone.

## Procedure: DR_SCOPE=infra

1. Confirm the cluster is actually gone/unreachable, not just degraded
   (`aws eks describe-cluster --name ecp-<env>` — if this returns a
   healthy cluster, you want `app` scope instead, or this isn't DR at
   all).
2. GitLab: CI/CD → Pipelines → **Run pipeline**. Variables:
   `DR_SCOPE=infra`, `DR_TARGET_ENVIRONMENT=<env>`, `DR_CONFIRM=yes`.
3. Run the `dr-restore-infra` job. This runs `terraform apply
   -auto-approve` against `terraform/environments/<env>` — **there is no
   plan-review step in this path**, deliberately, since a DR scenario is
   exactly when you don't have time to review a plan line-by-line and the
   target state (whatever `terraform/environments/<env>` already declares)
   hasn't changed since it was last reviewed as a normal MR.
4. Once infra is confirmed healthy (`aws eks describe-cluster` returns
   `ACTIVE`), proceed to the `app` scope procedure below to restore the
   application on top of the rebuilt cluster.
5. If cluster add-ons (monitoring, Vault, OPA Gatekeeper) were also lost,
   re-run `gitlab/ci/platform-bootstrap.yml` for this environment before
   or alongside the app restore.

## Procedure: DR_SCOPE=app

1. GitLab: CI/CD → Pipelines → **Run pipeline**. Variables:
   `DR_SCOPE=app`, `DR_TARGET_ENVIRONMENT=<env>`, `DR_CONFIRM=yes`,
   `DR_TARGET_URL=<environment's URL, for the post-restore health check>`.
2. Run the `dr-restore-app` job. `scripts/dr-restore-app.sh` queries
   Prometheus directly (`max(ecp_deployment_info{environment="<env>",
   status="success"}) by (image_tag)`) for the last successful deployment
   in this environment — deliberately not this environment's own Helm
   release history, since a DR scenario is exactly the case where that
   local history might be exactly what's missing.
3. If the query returns no data (Prometheus itself was also lost, or this
   environment has no recorded successful deployment), the job fails with
   an explicit message. In that case, manually identify the last known-good
   tag from GitLab's Environment deployment history and re-run with
   `DR_FALLBACK_TAG` set (requires a follow-up change to
   `scripts/dr-restore-app.sh` to consume it, or a manual `helm upgrade
   --install` with that tag as a stopgap).
4. The job runs `scripts/health-check.py` against `DR_TARGET_URL` for 120
   seconds as its own completion check — don't consider DR complete until
   that passes.

## After DR completes

Follow `incident-response.md`'s "After resolution" steps — this was an
incident regardless of which scope was needed, and belongs in the MTTR
record the same as any other.

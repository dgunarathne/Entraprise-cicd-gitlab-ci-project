# Deployment Pipeline: Stages 23-38

Development through Production. Every job lives in
[`gitlab/deploy/`](../../gitlab/deploy/); the actual `helm upgrade`
invocations live in [`scripts/`](../../scripts/) (see
[`scripts/README.md`](../../scripts/README.md)) — the GitLab job YAML
authenticates to AWS/EKS and hands off to a script, never calling `helm`
directly inline.

| # | Stage | GitLab stage | Job(s) | File |
|---|---|---|---|---|
| 23 | Deploy Development | `deploy-dev` | `deploy-dev` (rolling) | `deploy-dev.yml` |
| 24 | Smoke Test | `verify-dev` | `smoke-test-dev` | `deploy-dev.yml` |
| 25 | Integration Tests | `verify-dev` | `integration-test-dev` | `deploy-dev.yml` |
| 26 | Performance Smoke Test | `verify-dev` | `performance-smoke-dev` (k6, 5 VUs/1m) | `deploy-dev.yml` |
| 27 | DAST | `dast` | `dast-zap-baseline` (OWASP ZAP, runs after Stage 24 passes) | `gitlab/security/dast.yml` |
| 28 | QA Deployment | `deploy-qa` | `deploy-qa` (rolling) | `deploy-qa.yml` |
| 29 | Regression Tests | `verify-qa` | `regression-test-qa` | `deploy-qa.yml` |
| 30 | UAT Deployment | `deploy-uat` | `deploy-uat` (rolling, auto on `release/*` push) | `deploy-uat.yml` |
| 31 | Approval Gates | `approval-uat` | `uat-approval` (manual, Product Owner) | `deploy-uat.yml` |
| 32 | Staging Deployment | `deploy-staging` | `deploy-staging-canary` (canary, starts at 10%) | `deploy-staging.yml` |
| 33 | Load Testing | `verify-staging` | `load-test-staging` (k6, 50 VUs/5m) | `deploy-staging.yml` |
| 34 | Chaos Engineering | `verify-staging` | `chaos-staging` (LitmusChaos: pod-delete, network-latency) | `deploy-staging.yml` |
| 35 | Production Approval | `approval-prod` | `production-approval` (manual, CAB — 2 approvers) | `deploy-prod.yml` |
| 36 | Production Deployment | `deploy-prod` | `deploy-prod-idle-slot` + `prod-cutover` (blue-green) | `deploy-prod.yml` |
| 37 | Health Validation | `verify-prod` | `prod-health-validation` | `deploy-prod.yml` |
| 38 | Rollback Validation | `verify-prod` | `prod-rollback-validation` | `deploy-prod.yml` |

Stage 39 (Notification) is covered in [`../security.md`](../security.md)'s
sibling document — see [`gitlab/notifications/`](../../gitlab/notifications/)
directly; it fires after every one of the gates above, on both success and
failure.

## Why Staging's canary flow has two analysis gates, not one

`deploy-staging.yml` ramps 10% → (analyze) → 50% → (analyze) → 100%, not a
single deploy-then-check. A canary that looks healthy at 10% of traffic
can still fail at 50% — connection pool exhaustion, a resource leak that
only shows up under sustained load, a downstream dependency's own capacity
limits. Two analysis gates is the minimum that actually tests "does this
scale," not just "does this start."

## Why self-hosted runners for Staging/Production specifically

`terraform/environments/staging` and `terraform/environments/prod` both
set `endpoint_public_access = false` (see `terraform.tfvars` in each) — no
public EKS API endpoint. GitLab.com's shared SaaS runner fleet has no
network path to a private-only endpoint, so `deploy-staging.yml` and
`deploy-prod.yml`'s jobs are assumed to execute on **self-hosted GitLab
Runners deployed inside each environment's own VPC** (a private subnet,
alongside the application's own node groups). Development/QA/UAT keep a
public endpoint specifically so their deploy jobs can use GitLab's shared
runners without any additional runner infrastructure — see
`terraform/README.md`'s "Environment sizing philosophy" section for the
full reasoning. Setting up the self-hosted runner Deployment itself
(a `gitlab-runner` Helm release, IRSA-scoped to nothing beyond what a
runner needs) is a platform-bootstrap-style operation, not part of this
pipeline — it must exist before the first Staging/Production deploy can
run at all.

## Why UAT auto-deploys but Staging requires an approval first

Compare `deploy-uat.yml` (triggers on every `release/*` push, no gate
before it) to `deploy-staging-canary` (`needs: uat-approval` — cannot start
until Stage 31 is manually approved). UAT is where business stakeholders
validate functionality; there's no reason to gate *entry* to that
validation. Staging runs load testing and chaos engineering against real
infrastructure sizing — expensive, disruptive if run against something UAT
hasn't already signed off on, so it only starts once a human has confirmed
the release is worth that cost.

See [`../deployment-strategies.md`](../deployment-strategies.md) for how
rolling/canary/blue-green actually work, and
[`../approval-gates.md`](../approval-gates.md) for exactly how each
approval gate is configured in GitLab.

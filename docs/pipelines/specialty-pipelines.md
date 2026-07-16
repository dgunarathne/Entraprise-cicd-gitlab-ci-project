# Specialty Pipelines

Five pipelines that don't fit the normal "commit flows through Dev → QA →
UAT → Staging → Production" shape, each solving a problem the main
deployment pipeline (`docs/pipelines/deployment-pipeline.md`)
deliberately doesn't try to.

## Terraform Pipeline

`gitlab/ci/terraform-pipeline.yml`. Runs `terraform validate` / `fmt
-check` / `plan` whenever `terraform/**` changes, scoped to only the
root(s) that actually changed (`terraform:detect-changed-roots` computes
this via `git diff`, so a change to `terraform/environments/dev` never
triggers a plan of staging/prod). `terraform apply` is deliberately **not**
in this file — applying is a deploy action, gated the same way a
Production application deploy is (plan output on the MR, human review),
not something that runs from the same job as a read-only plan. See
`terraform/README.md`'s "How this is invoked from CI/CD" section.

## Platform Bootstrap Pipeline

`gitlab/ci/platform-bootstrap.yml`. Installs every cluster add-on
(ingress-nginx, cert-manager, kube-prometheus-stack, Loki/Promtail, Tempo,
the OTel Collector, Vault, External Secrets Operator, OPA Gatekeeper) via
`helm upgrade --install`, using the `ecp-platform-admin` IAM role
(`terraform/global/main.tf`) rather than any per-environment app-deploy
role — installing a CRD or ClusterRole needs broader access than a
namespace-scoped deploy role grants, and widening every deploy role to
cover that would widen the blast radius of a compromised deploy job far
more than isolating bootstrap into its own role does. Manual, triggered
per-environment via "Run pipeline" with `BOOTSTRAP_TARGET` set — run once
when an environment's cluster is first stood up, and again whenever an
add-on's values file changes.

## Hotfix Pipeline

`gitlab/deploy/hotfix-pipeline.yml`. A `hotfix/*` branch already runs the
full build+security chain (those jobs' `rules:` already match
`hotfix/*` — nothing is skipped there). What this pipeline changes is the
*path through environments*: straight to Staging (rolling strategy, not
Staging's usual canary — a hotfix needs to be live everywhere fast, not
gradually ramped, and it's already passed the same gates as any other
change) for a fast smoke test, then Production behind a single
time-boxed approver (the `production-hotfix` Protected Environment,
configured for 1 required approver instead of 2) rather than Dev → QA →
UAT's full sequence. See `docs/branch-strategy.md#hotfix-strategy`.

## Disaster Recovery Pipeline

`gitlab/deploy/dr-pipeline.yml`. Manual, `DR_CONFIRM=yes` required, two
scopes selected by `DR_SCOPE`:

- **`infra`**: re-applies that environment's Terraform from scratch — for
  "the cluster itself is gone" (AZ/region failure, accidental deletion).
- **`app`**: re-deploys the last known-good release into an
  already-healthy cluster — for "the application/namespace is gone but
  the cluster is fine." "Last known-good" is read from Prometheus
  directly (`scripts/dr-restore-app.sh` queries `ecp_deployment_info`),
  not from this environment's own Helm release history — deliberately,
  since a DR scenario is exactly the case where local history might be
  what's missing.

Full runbook (decision tree for which scope to pick, RTO/RPO targets, who's
authorized): `runbooks/disaster-recovery.md`.

## Database Migration Pipeline

`gitlab/deploy/db-migration-pipeline.yml`. A manual job per environment
that runs `helm/sample-service/templates/job-migration.yaml`
(`alembic upgrade head`) as a standalone step — never bundled into the same
`helm upgrade` as the application Deployment, and never triggered
automatically on pod start. See
`application/sample-service/README.md#database-migrations` for why: a
migration failure must never leave a partially-migrated schema behind an
already-rolling Deployment, which is exactly what would happen if the
migration ran as a Helm hook on the same upgrade that rolls the app.

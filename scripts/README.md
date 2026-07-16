# scripts/

Every executable this platform's pipelines call — nothing here is
decorative. Each script is invoked with the exact CLI signature documented
in its own header comment; the calling `gitlab/**/*.yml` job is also named
there.

## Deployment mechanics

| Script | Called by | Purpose |
|---|---|---|
| `deploy-rolling.sh` | `gitlab/deploy/deploy-dev.yml`, `deploy-qa.yml`, `deploy-uat.yml` | Rolling `helm upgrade --install --atomic` |
| `render-feature-values.sh` | `gitlab/deploy/feature.yml` | Per-branch ingress host overlay |
| `blue-green-deploy.sh` | `gitlab/deploy/deploy-prod.yml`, `hotfix-pipeline.yml` | Deploys the new image to production's idle slot only |
| `blue-green-cutover.sh` | `deploy-prod.yml`, `gitlab/rollback/automatic-rollback.yml`, `emergency-rollback.yml` | Flips the router Service to a given slot |
| `verify-rollback-path.sh` | `deploy-prod.yml` | Proves the idle slot is healthy without cutting over to it (Stage 38) |
| `canary-deploy.sh` / `canary-ramp.sh` / `canary-promote.sh` / `canary-abort.sh` | `gitlab/deploy/deploy-staging.yml`, `gitlab/rollback/automatic-rollback.yml` | Canary lifecycle: deploy at initial weight, ramp, promote to stable, or abort |

## Rollback

| Script | Purpose |
|---|---|
| `rollback-helm.sh` | Reverts an entire Helm release (chart+values+image) to a prior revision |
| `rollback-image.sh` | Reverts only the image tag, keeping the current chart/values |
| `notify-incident-channel.sh` | Urgent Slack post, used only by the emergency rollback path |
| `dr-restore-app.sh` | Disaster Recovery: redeploys the last known-good image, read from Prometheus rather than local Helm history |

## Verification (runs in CI, but also usable locally)

| Script | Called by |
|---|---|
| `smoke-test.py` | Every environment's post-deploy job |
| `health-check.py` | Stage 37 (Production), `gitlab/rollback/emergency-rollback.yml`, `gitlab/deploy/dr-pipeline.yml` |
| `canary-analysis.py` | `gitlab/deploy/deploy-staging.yml`'s canary-analysis-1/2 jobs |
| `validate-rbac.py` | `gitlab/security/rbac-validation.yml` |
| `integration_tests/`, `regression_tests/` | `gitlab/deploy/deploy-dev.yml`, `deploy-qa.yml` (pytest suites against a live deployed instance — see `conftest.py` for why the shared fixture lives at `scripts/conftest.py` rather than inside either directory) |
| `k6/smoke.js`, `k6/load.js` | Stage 26 (Development) and Stage 33 (Staging) |
| `litmus/*.yaml`, `litmus/wait-for-chaosresult.sh` | Stage 34 (Chaos Engineering) |

## Metrics

| Script | Purpose |
|---|---|
| `dora-exporter.py` | Queries the GitLab API for deployments/incidents, pushes DORA event metrics to the Pushgateway (`gitlab/monitoring/dora-metrics.yml`, scheduled) |
| `pipeline-metrics-exporter.py` | Records every pipeline's outcome, `when: always` |

## Verification performed while building this repository

Every script here was actually exercised, not just written:

- `smoke-test.py`, `health-check.py`, `k6/smoke.js`, `k6/load.js`, and both
  pytest suites (`integration_tests/`, `regression_tests/`) were run
  against a live, running instance of `application/sample-service` in a
  real Docker container — including confirming `health-check.py` fails
  correctly when the service is stopped.
- `validate-rbac.py` was run against this chart's real rendered
  `rbac.yaml` (zero violations) and a deliberately broken manifest with
  wildcard permissions and an unauthorized `cluster-admin` binding (all
  three violations correctly caught) — the same "verify against real
  output and a broken fixture" approach used for the OPA/Semgrep policies
  in `security/`.
- Every `.sh` file passes `shellcheck --severity=warning` with zero
  findings.
- Every `.py` file compiles (`py_compile`) with its real dependencies
  installed, and `dora-exporter.py`'s missing-`GITLAB_API_TOKEN` guard was
  confirmed to fail with a clear message rather than a stack trace.

What could not be verified without a live AWS/EKS/GitLab environment:
`dora-exporter.py`'s and `canary-analysis.py`'s actual GitLab API/Prometheus
queries, and every `helm upgrade` invocation's behavior against a real
cluster. Each script's Helm/kubectl commands were reviewed against the
exact chart contract established in `helm/sample-service/` (values keys,
per-slot/per-track naming) rather than executed against a live cluster.

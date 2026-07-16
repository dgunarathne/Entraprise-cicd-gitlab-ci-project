# Enterprise CI/CD Platform for Amazon EKS

Production-grade GitLab CI/CD platform for deploying containerized services to
Amazon EKS. Terraform provisions the platform (VPC, EKS, ECR, IAM), Helm
deploys the application (rolling, blue-green, and canary strategies), and a
39-stage GitLab pipeline enforces quality, security, and compliance gates at
every promotion from `feature/*` through `main` → Production.

There is **no GitOps controller** (no ArgoCD/Flux). Every deployment —
application or cluster add-on — is performed with `helm upgrade --install`
invoked directly from GitLab CI/CD jobs, against credentials scoped by
environment via OIDC/IRSA.

## Reference application

The pipeline is wired end-to-end against a real service:
[`application/sample-service`](application/sample-service/README.md), a
Python/FastAPI microservice. Swap it for your own service by pointing the
same Helm chart and pipeline templates at a different image and repo — the
platform does not assume any particular application beyond "produces an OCI
image and a `/healthz` + `/readyz` endpoint."

## Folder map

| Folder | Purpose |
|---|---|
| [`application/`](application/) | Source code for the reference microservice(s) deployed by this platform. |
| [`helm/`](helm/) | Helm chart(s) used to deploy applications to EKS — one chart, six environment value files (including ephemeral Feature), rolling/blue-green/canary template variants. |
| [`terraform/`](terraform/) | All AWS infrastructure as code: VPC, EKS, ECR, IAM/IRSA, Secrets Manager, remote state backend. Reusable modules + one root per environment. |
| [`gitlab/`](gitlab/) | Every GitLab CI/CD pipeline and reusable job template, organized by concern (`ci`, `deploy`, `security`, `rollback`, `release`, `monitoring`, `notifications`). Included from the root [`.gitlab-ci.yml`](.gitlab-ci.yml). |
| [`scripts/`](scripts/) | Shell/Python helpers invoked by pipeline jobs: smoke tests, health checks, blue-green cutover, canary ramp, rollback, DORA metrics export. |
| [`monitoring/`](monitoring/) | Prometheus, Grafana, AlertManager, Loki, Tempo, OpenTelemetry Collector configuration and dashboards (including the DORA metrics dashboard). |
| [`security/`](security/) | OPA Gatekeeper policies, Checkov/Kubesec/Kubescape configs, custom Semgrep rules, OWASP ZAP scan policies. |
| [`docs/`](docs/) | Deep-dive documentation: every pipeline, every stage, every strategy, explained. |
| [`diagrams/`](diagrams/) | Mermaid architecture and flow diagrams. |
| [`runbooks/`](runbooks/) | Operational runbooks: incident response, rollback, disaster recovery. |
| [`architecture/`](architecture/) | Architecture Decision Records (ADRs) — the *why* behind platform choices. |

## Environments

| Environment | Namespace | Branch source | Approval | Purpose |
|---|---|---|---|---|
| Feature | `feature-<slug>` (ephemeral) | `feature/*` | none | Per-branch preview environment, auto torn down. |
| Development | `development` | `develop` | none (auto-deploy) | Continuous integration target, latest `develop`. |
| QA | `qa` | `develop` (post smoke test) | QA lead | Functional/regression testing. |
| UAT | `uat` | `release/*` | Product owner | Business sign-off before staging. |
| Staging | `staging` | `release/*` | Release manager | Production-like load/chaos testing. |
| Production | `production` | `main` (tagged) | Change Advisory Board (2 approvers) | Live customer traffic. |

Every environment has its own namespace, `values-<env>.yaml`, External Secret
references, Ingress host, ServiceMonitor, and resource requests/limits — see
[`helm/sample-service/`](helm/sample-service/) once that folder lands.

## Branching, pipelines, and everything else

Start with [`docs/branch-strategy.md`](docs/branch-strategy.md) and
[`diagrams/branch-strategy.md`](diagrams/branch-strategy.md) for the
developer workflow, then [`docs/`](docs/) for the rest — this README is
intentionally a map, not the destination.

## Verification

There is no live AWS account, EKS cluster, or GitLab instance connected to
this build — every piece was still verified as thoroughly as a local
Docker daemon and CLI tooling allow, not just written and assumed correct:

- **Terraform**: every module and every root (`bootstrap`, `global`, all 5
  environments) passes `terraform fmt -check` and `terraform validate`.
- **Helm**: every environment's chart render passes `helm lint --strict`
  and schema-validates with `kubeconform` against the real Kubernetes 1.31
  API — rolling, blue-green, and canary all rendered and inspected
  directly.
- **Application**: the FastAPI service runs for real in Docker — full test
  suite, lint, type-check, and dependency scan all green, plus the actual
  container built, run, migrated, and exercised via live HTTP requests.
- **Pipelines**: 143 GitLab CI job/template definitions across 42 files,
  cross-checked programmatically for dangling `extends:`/`needs:`/`include:`
  references and undeclared `stage:` values — zero found. Every YAML file
  passes `yamllint`.
- **Scripts**: every script was exercised against a live container, a real
  policy engine (OPA, Semgrep), or a compiler/linter — not just written.
  Several genuine bugs were found and fixed this way (see
  `scripts/README.md` and `security/README.md` for specifics).
- **Documentation**: every internal Markdown link across the repository
  resolves; every Mermaid diagram is structurally balanced.

See each folder's own `README.md` for the specific commands used.

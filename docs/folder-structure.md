# Folder Structure

```
enterprise-cicd-platform/
├── .gitlab-ci.yml            # Root pipeline: stages, workflow rules, the full include: list
├── .gitignore
├── README.md
├── application/
│   └── sample-service/        # The reference microservice (Python/FastAPI) every pipeline stage operates on
├── helm/
│   └── sample-service/         # One chart, six values-<env>.yaml files, three deployment strategies
├── terraform/
│   ├── modules/                 # vpc, eks, ecr, iam-irsa, secrets-manager, state-backend
│   ├── bootstrap/                 # Applied once, manually — creates the remote state backend
│   ├── global/                     # Applied once — GitLab OIDC federation, per-env CI roles, shared ECR
│   └── environments/                # dev, qa, uat, staging, prod — independent roots
├── gitlab/
│   ├── templates/                    # Reusable job templates (extends: base, never run directly)
│   ├── ci/                            # Stages 1-22: checkout through Helm Package, plus Terraform/platform-bootstrap pipelines
│   ├── security/                       # Every security scan (Stages 10-13, 18-20, plus IaC/K8s-manifest/OPA/RBAC/DAST)
│   ├── deploy/                          # Stages 23-38: Dev through Production, all 3 strategies, hotfix/DR/DB-migration pipelines
│   ├── rollback/                         # All 6 rollback types
│   ├── release/                           # Semantic versioning, tag creation, release notes
│   ├── monitoring/                         # DORA + pipeline metrics export jobs
│   └── notifications/                      # Slack/Teams/Email, wired to every environment gate
├── scripts/                    # Every executable the pipelines call — see scripts/README.md
├── monitoring/                  # Prometheus, Grafana, AlertManager, Loki, Tempo, OTel Collector — as Helm values + PrometheusRules
├── security/                     # Policy-as-code: Semgrep rules, OPA Gatekeeper, Checkov config, ZAP config, Vault values
├── docs/                           # You are here
├── diagrams/                        # Mermaid: architecture, CI/CD flow, promotion, rollback, branching, release, monitoring, security, DORA
├── runbooks/                          # Incident response, rollback, disaster recovery — operational procedures
└── architecture/                       # ADRs — the *why* behind platform-level decisions
```

## Why this shape

**One application, one chart, one pipeline definition — six environments.**
There is no per-environment copy of the application, the chart, or the
pipeline. Everything that differs between `dev` and `production` is
expressed as data: a `values-<env>.yaml`, a `terraform.tfvars`, a set of
`rules:` conditions in the pipeline YAML. This is what makes "what was
tested is what ships" (see
[`branch-strategy.md#tag-strategy`](branch-strategy.md#tag-strategy))
actually true rather than aspirational — there's no second copy of
anything for drift to creep into.

**`gitlab/` is organized by pipeline concern, not by environment.** A file
like `gitlab/deploy/deploy-staging.yml` contains everything staging-specific;
there's no `gitlab/staging/` folder scattering staging's deploy job,
its rollback job, and its notification job across three unrelated
directories. Finding "everything that runs when someone pushes to
`release/*`" means reading `deploy-uat.yml` and `deploy-staging.yml`, not
grep-ing the whole tree.

**`terraform/`, `helm/`, `monitoring/`, and `security/` each own their own
`README.md`.** Those folders are dense with configuration that needs
file-by-file explanation (which Terraform module does what, which Helm
template renders under which strategy). That level of detail lives next
to the code it describes so it can't drift out of sync as easily as a
central document would. `docs/` is for the narrative that spans multiple
folders — how a deploy actually flows from `gitlab/deploy/` through
`scripts/` into `helm/`, for instance — which no single folder's README
could tell on its own.

**No `gitops/` folder, no ArgoCD Application manifests, anywhere.** This is
deliberate and repeated in several places in this repository (see
`terraform/README.md`'s "What Terraform does not manage" and
`helm/sample-service/README.md`'s header) because it's easy to assume a
platform like this defaults to GitOps. It doesn't: every deployment,
application or cluster add-on, is a `helm upgrade --install` invoked
directly from a GitLab CI/CD job.

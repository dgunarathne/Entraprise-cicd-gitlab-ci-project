# Security

Every scanner wired into the pipeline, what it examines, and what happens
on a finding. Policy files themselves live in
[`../security/`](../security/) (see that folder's own
[`README.md`](../security/README.md) for the file-by-file breakdown and
the verification performed while building each policy).

| Scan | Stage | Engine | Job | What it checks | On finding |
|---|---|---|---|---|---|
| Secret Detection | 10 | GitLeaks | `secret-detection` | Full commit-range diff for credential-shaped strings | Pipeline fails |
| SAST | 11 | Semgrep (custom rules) | `semgrep-sast` | FastAPI/SQLAlchemy/pydantic-settings-specific patterns + OWASP Top 10 | Pipeline fails |
| SAST | 11 | GitLab SAST | `sast` | GitLab-managed, independently-updated ruleset | Findings surface in the MR security widget |
| SAST | 11 | SonarQube | `sonarqube-scan` | Cross-file/data-flow analysis + Quality Gate (coverage + code smells) | Quality Gate failure blocks the pipeline (`sonar.qualitygate.wait=true`) |
| Dependency Scan | 12 | pip-audit | `pip-audit` | Python dependency tree against PyPI Advisory DB + OSV | Pipeline fails |
| Dependency Scan | 12 | GitLab Dependency Scanning | (managed template) | Second, independently-maintained advisory source | Findings surface in the MR security widget |
| License Scan | 13 | pip-licenses + custom policy | `license-scan` | Every dependency's license against an explicit allow-list; copyleft (GPL/AGPL/SSPL family) blocked | Pipeline fails |
| Container Scan | 18 | Trivy | `trivy-container-scan` | CVEs in the pushed image, by digest | Pipeline fails on CRITICAL/HIGH (waivers: `security/policies/.trivyignore`, each dated and justified) |
| Container Scan | 18 | Docker Scout | `docker-scout-scan` | Second, independent CVE database | Pipeline fails on CRITICAL/HIGH |
| SBOM Generation | 19 | CycloneDX (deps) + Syft (image) | `sbom-generate`, `sbom-container` | Full dependency and image manifest | Attached as pipeline artifacts; attested to the image (Stage 20) |
| Image Signing | 20 | Cosign (keyless) | `image-sign` | N/A — signs, doesn't scan | Signature + SBOM attestation required before Stage 36 will deploy |
| IaC Scan | — | Checkov | `checkov-terraform`, `checkov-helm-rendered` | Every Terraform root + the chart's rendered Kubernetes output | Pipeline fails (skips documented in `security/policies/checkov.yml`) |
| K8s Manifest Scan | — | Kubesec + Kubescape | `kubesec-scan`, `kubescape-scan` | Rendered manifests against NSA/MITRE-aligned frameworks | Pipeline fails below score/pass thresholds |
| OPA Policy Validation | — | conftest | `opa-policy-validation` | Rendered manifests against the *same* Rego the live Gatekeeper admission webhook enforces | Pipeline fails — catches what the webhook would reject, before it's applied |
| RBAC Validation | — | `scripts/validate-rbac.py` | `rbac-validation` | Wildcard verbs/resources, cluster-scoped `secrets` access, unauthorized `cluster-admin` bindings | Pipeline fails |
| DAST | 27 | OWASP ZAP | `dast-zap-baseline` | Live Development deployment, post-smoke-test | Pipeline fails on any `FAIL`-tier rule (`security/zap/baseline.conf`) |

## Why conftest and Gatekeeper run the same policies twice

`security/opa-gatekeeper/conftest-policies/*.rego` (checked in CI, pre-deploy)
and `security/opa-gatekeeper/constrainttemplates/*.yaml` (enforced live, at
admission) encode the same four rules. This is defense in depth, not
redundancy: conftest catches a violation on the merge request, before
anything is applied; Gatekeeper catches the same violation if a manifest
ever reaches the cluster outside the normal pipeline (a `kubectl apply`
during an incident, for instance). Losing either weakens a different part
of the story. See `security/README.md` for how both were verified against
this platform's real rendered chart output and a deliberately broken
manifest.

## Why SAST runs three engines instead of one

Semgrep's custom rules (`security/semgrep/`) target this codebase's actual
patterns specifically — a hardcoded FastAPI `debug=True`, a pydantic-settings
field with a secret-shaped default, SQL built with string formatting
instead of bound parameters. GitLab's managed SAST template and SonarQube
both bring independently-maintained, broader rulesets plus (for SonarQube)
cross-file data-flow analysis Semgrep's pattern-matching doesn't attempt.
None of the three subsumes the others.

## AWS authentication: OIDC, not access keys

Every job that touches AWS (deploy jobs, `terraform plan`/`apply`,
platform-bootstrap) authenticates via `gitlab/templates/base.yml`'s
`.aws-oidc-auth` template — a GitLab-issued ID token exchanged by the AWS
SDK/CLI for short-lived credentials scoped to a role
`terraform/global/main.tf` created specifically for that
`$CI_ENVIRONMENT_NAME`. No long-lived AWS access key exists anywhere in
this platform's CI/CD variables.

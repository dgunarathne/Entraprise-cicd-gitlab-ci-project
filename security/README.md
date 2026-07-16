# security/

Policy-as-code for every security scanner and admission control wired into
`gitlab/security/` and `gitlab/ci/platform-bootstrap.yml`.

| Folder/file | Used by | Purpose |
|---|---|---|
| `policies/gitleaks.toml` | `gitlab/security/secret-detection.yml` | GitLeaks ruleset + allowlist |
| `policies/.trivyignore` | `gitlab/security/container-scan.yml` | Trivy CVE waivers (empty by default — every entry needs a dated justification) |
| `policies/checkov.yml` | `gitlab/security/iac-scan.yml` | Checkov config + skip-list, each skip justified |
| `semgrep/python-fastapi.yml` | `gitlab/security/sast.yml` | Custom SAST rules for this codebase's actual patterns (FastAPI routes, SQLAlchemy, pydantic-settings) |
| `semgrep/secrets-and-crypto.yml` | `gitlab/security/sast.yml` | Generic secret/weak-crypto/reliability rules |
| `opa-gatekeeper/gatekeeper-values.yaml` | `gitlab/ci/platform-bootstrap.yml` | Helm values for the in-cluster admission controller |
| `opa-gatekeeper/constrainttemplates/`, `constraints/` | `gitlab/ci/platform-bootstrap.yml` | Live admission-time policy enforcement |
| `opa-gatekeeper/conftest-policies/` | `gitlab/security/opa-validation.yml` | The *same* policy logic, run pre-deploy via `conftest` in CI — so a violation is caught on the merge request, not just rejected at apply time |
| `zap/baseline.conf` | `gitlab/security/dast.yml` | OWASP ZAP rule thresholds |
| `vault/vault-values.yaml` | `gitlab/ci/platform-bootstrap.yml` | HashiCorp Vault Helm values |

## Why conftest and Gatekeeper duplicate policy logic

`opa-gatekeeper/conftest-policies/*.rego` and
`opa-gatekeeper/constrainttemplates/*.yaml` encode the same four rules
(required probes, no privileged containers, no `:latest` tag, required
resource requests/limits) twice, once for each tool. This is deliberate,
not copy-paste drift: conftest runs in CI against every merge request's
rendered Helm output, so a violation is visible and blocking *before*
anything is applied; Gatekeeper enforces the identical rule at the
admission webhook, so a manifest applied outside the normal pipeline
(`kubectl apply` during an incident, a Helm chart that bypassed CI somehow)
is still caught. Losing either one weakens a different part of the
defense-in-depth story. Both rule sets were verified against this
platform's actual rendered chart output (zero false positives) and against
a deliberately broken manifest (all four rules correctly fire) while
building this repository — see the comments at the top of each `.rego`
file's sibling ConstraintTemplate for the specific check each one performs.

## Verification

Every `.rego` file was checked with `opa check` (syntax) and `opa eval`
against both this repository's real rendered Helm output (expected: zero
violations) and a deliberately non-compliant manifest (expected: every
rule fires) — not just written and assumed correct. Every Semgrep rule
file was run with real `semgrep scan` against `application/sample-service`
(zero false positives on the real, well-typed code) and against a
deliberately vulnerable scratch file (every rule fired on its intended
violation, including catching two genuine rule-syntax bugs along the way —
`pattern-not-either` isn't valid in this Semgrep version, and an early
"missing return type" rule matched regardless of whether a type was
present). Every YAML file passes `yamllint`.

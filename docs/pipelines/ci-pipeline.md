# CI Pipeline: Stages 1-22

Checkout through Helm Package. Every job here lives in
[`gitlab/ci/`](../../gitlab/ci/), [`gitlab/security/`](../../gitlab/security/),
or [`gitlab/templates/`](../../gitlab/templates/), and runs on every merge
request plus every push to `develop`, `main`, `release/*`, and `hotfix/*`
(see the root [`.gitlab-ci.yml`](../../.gitlab-ci.yml)'s `workflow:` block).

GitLab pipeline `stages:` group several of these numbered stages under one
named stage when they run in parallel — e.g. Stages 10-13 and 18-20 all run
in GitLab's `scan` stage, side by side, rather than one after another. The
table below maps every numbered spec stage to the real job(s) implementing
it and the GitLab stage it runs in.

| # | Stage | GitLab stage | Job(s) | File |
|---|---|---|---|---|
| 1 | Repository Checkout | `validate` | `repository-info` (implicit git clone + explicit commit/branch logging) | `validate.yml` |
| 2 | Branch Validation | `validate` | `branch-name-validation` | `validate.yml` |
| 3 | Commit Message Validation | `validate` | `commit-message-validation` (commitlint, Conventional Commits) | `validate.yml` |
| 4 | YAML Validation | `validate` | `yaml-validation` (yamllint over `gitlab/`, `helm/`, `monitoring/`, `security/`) | `validate.yml` |
| 5 | Dockerfile Lint | `validate` | `dockerfile-lint` (hadolint) | `validate.yml` |
| 6 | Helm Lint | `validate` | `helm-lint` (`helm lint --strict`, all 6 `values-<env>.yaml`) | `validate.yml` |
| 7 | Terraform Validate | `validate` | `terraform:validate` | `terraform-pipeline.yml` |
| 8 | Terraform Format | `validate` | `terraform:fmt-check` | `terraform-pipeline.yml` |
| 9 | Terraform Plan | `validate` | `terraform:plan` (MR-only, artifact attached for review) | `terraform-pipeline.yml` |
| 10 | Secret Detection | `scan` | `secret-detection` (GitLeaks, full commit-range history) | `gitlab/security/secret-detection.yml` |
| 11 | SAST | `scan` / `test` | `semgrep-sast`, `sast` (GitLab-managed template), `sonarqube-scan` | `gitlab/security/sast.yml` |
| 12 | Dependency Scan | `scan` / `test` | `pip-audit`, `gemnasium-python-dependency_scanning` (GitLab-managed) | `gitlab/security/dependency-scan.yml` |
| 13 | License Scan | `scan` | `license-scan` (pip-licenses + custom allow-list policy) | `gitlab/security/license-scan.yml` |
| 14 | Unit Tests | `test` | `unit-tests` (pytest, `application/sample-service/tests/`) | `test.yml` |
| 15 | Code Coverage | `test` | Same job — `--cov-report`, Cobertura report, MR coverage annotations | `test.yml` |
| 16 | Build Application | `build` | `resolve-build-metadata` (computes the immutable `IMAGE_TAG`) | `build.yml` |
| 17 | Docker Build | `build` | `docker-build-push` | `docker-build.yml` |
| 18 | Container Scan | `scan` | `trivy-container-scan`, `docker-scout-scan` | `gitlab/security/container-scan.yml` |
| 19 | SBOM Generation | `scan` | `sbom-generate` (deps), `sbom-container` (image) — both CycloneDX | `sbom.yml` |
| 20 | Image Signing | `scan` | `image-sign` (Cosign, keyless via GitLab OIDC + Sigstore) | `sign.yml` |
| 21 | Push Image | `build` | Same job as Stage 17 — build and push happen together, one immutable artifact | `docker-build.yml` |
| 22 | Helm Package | `build` | `helm-package-push` (packaged, pushed as an OCI artifact to the same ECR registry) | `helm-package.yml` |

Also in this phase but not separately numbered in the original spec:
**IaC Scan** (Checkov, `gitlab/security/iac-scan.yml`), **Kubernetes
Manifest Scan** (Kubesec + Kubescape, `gitlab/security/k8s-manifest-scan.yml`),
**OPA Policy Validation** (`conftest`, `gitlab/security/opa-validation.yml`),
and **RBAC Validation** (`gitlab/security/rbac-validation.yml`) — all part
of the platform's security posture (see [`security.md`](../security.md))
and all run in the `scan` stage alongside Stages 10-13/18-20.

## Why build and push happen in one job

Stage 17 and Stage 21 are the same job
(`docker-build-push` in `docker-build.yml`) rather than two — the image
that Stage 18's scanners examine must be byte-identical to the one every
environment eventually deploys. Splitting build and push into separate
jobs would mean either rebuilding (risking a different image than what was
scanned) or passing the built image as a job artifact between them (Docker
images don't serialize well as GitLab job artifacts at any real size) —
pushing immediately after build and referencing the image by its
registry digest for every subsequent stage avoids both problems.

## Why the image tag is computed once, early

`resolve-build-metadata` (Stage 16) computes `IMAGE_TAG` before Docker
Build even starts, and every later job inherits it via a `dotenv` artifact
rather than recomputing it. A branch push gets `<branch-slug>-<short-sha>`;
a tag push gets the tag itself. Every job downstream — the scanners, the
SBOM, the signature, the Helm package version, every deploy job — refers to
this one value, so there's exactly one place that decides "what does this
build's identity look like," not N places that could disagree.

See [`../security.md`](../security.md) for what each scanner actually
checks and what a finding does to the pipeline, and
[`../../gitlab/ci/`](../../gitlab/ci/) / [`../../gitlab/security/`](../../gitlab/security/)
for the job definitions themselves.

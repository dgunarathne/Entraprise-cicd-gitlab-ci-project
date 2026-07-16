# Branch Strategy

This platform uses a **trunk-adjacent GitFlow variant**: long-lived `main`
and `develop`, short-lived `feature/*`/`bugfix/*` branches, `release/*`
stabilization branches, and `hotfix/*` for emergency production fixes. It is
chosen over pure trunk-based development because the required environment
chain (Dev → QA → UAT → Staging → Prod, each with a human approval gate)
needs branches that map cleanly to "what is currently sitting in each
environment," which a single trunk cannot express on its own.

## Branches

| Branch pattern | Long-lived? | Deploys to | Created from | Merges into |
|---|---|---|---|---|
| `main` | Yes | Production (on tag) | — | — |
| `develop` | Yes | Development, then QA | — | — |
| `feature/<ticket>-<slug>` | No | Feature (ephemeral) | `develop` | `develop` |
| `bugfix/<ticket>-<slug>` | No | Feature (ephemeral) | `develop` | `develop` |
| `release/<major.minor>` | No (weeks) | UAT, then Staging | `develop` | `main` and back into `develop` |
| `hotfix/<ticket>-<slug>` | No (hours) | Staging (fast-tracked), then Production | `main` | `main` and back into `develop` |

## Developer workflow

1. Branch from `develop`: `git checkout -b feature/JIRA-1234-add-refund-api develop`.
2. Commit using [Conventional Commits](https://www.conventionalcommits.org/)
   (`feat:`, `fix:`, `chore:`, `refactor:`, `test:`, `docs:`, `perf:`,
   `ci:`) — enforced by Stage 3 (Commit Message Validation) via commitlint.
   The pipeline also validates the branch name itself against
   `^(feature|bugfix|hotfix|release)/[A-Z]+-[0-9]+-[a-z0-9-]+$` (or
   `release/\d+\.\d+`) in Stage 2 (Branch Validation) — non-conforming
   branch names fail fast before any build work happens.
3. Push. GitLab CI spins up an **ephemeral feature environment**
   (`feature-jira-1234`) via `helm upgrade --install` into a
   short-TTL namespace, auto-destroyed 48h after the branch's last commit or
   immediately on merge/close (see `gitlab/deploy/feature.yml`, delivered in
   a later step).
4. Open a Merge Request into `develop`. Required: green pipeline (stages
   1-21), 1 code owner approval, no unresolved SAST/secret-detection
   findings above Medium severity.
5. Squash-merge into `develop`. The feature branch is deleted automatically
   (GitLab "delete source branch" setting, enforced project-wide).

## Merge strategy

- **Feature/bugfix → develop**: squash merge. Keeps `develop` history to one
  commit per logical change; the MR retains the full discussion/commit
  history for audit.
- **release/\* → main**: merge commit (no squash, no fast-forward). Full
  commit history from the release branch must be visible on `main` for audit
  and DORA lead-time calculation (Stage-3-commit-timestamp to
  production-deploy-timestamp requires per-commit granularity).
- **release/\* → develop** (back-merge): merge commit, immediately after the
  `release/*` → `main` merge, so fixes made during UAT/Staging
  stabilization aren't lost on the next `develop` cut.
- **hotfix/\* → main** and **hotfix/\* → develop**: merge commit, both
  targets, both required before the hotfix MR is considered closed.

## Release strategy

1. When `develop` is feature-complete for a release, cut
   `release/1.4` from `develop`.
2. The `release/*` branch auto-deploys to **UAT** on every push (Stage 30).
   Only `fix:`/`chore:`/`docs:` commits are permitted on `release/*` — Stage
   2 rejects `feat:` commits on release branches to prevent scope creep
   during stabilization.
3. UAT sign-off (Stage 31, Approval Gate: Product Owner) promotes the same
   immutable image to **Staging** (Stage 32), where load testing (Stage 33,
   k6) and chaos engineering (Stage 34, Litmus) run.
4. Staging sign-off (Stage 35, Approval Gate: Change Advisory Board, 2
   approvers) triggers the merge of `release/1.4` into `main`.
5. Merging into `main` triggers the [tag strategy](#tag-strategy) below,
   which triggers Production deployment (Stage 36).

## Hotfix strategy

1. Branch `hotfix/JIRA-5678-fix-auth-bypass` from `main` (not `develop` —
   the fix must apply to what's actually running in Production).
2. The hotfix pipeline (`gitlab/ci/hotfix-pipeline.yml`, delivered later)
   runs the full security stage set (Stages 10-13, 18-20) but **skips**
   UAT/QA and deploys straight to **Staging** for a fast smoke+regression
   pass, then requires a single CAB approver (reduced from 2, time-boxed to
   1 hour) before Production.
3. On merge to `main`, tag as a patch release (see below). Immediately
   back-merge `main` into `develop` (and into any active `release/*`
   branch) so the fix isn't lost on the next regular release.

## Rollback strategy

Rollback strategy is documented in full in
[`docs/rollback-strategy.md`](rollback-strategy.md) (delivered with the
`gitlab/rollback/` folder). Summary of triggers:

| Rollback type | Trigger | Mechanism |
|---|---|---|
| Automatic | Post-deploy health check (Stage 37) fails within 5 minutes | Pipeline auto-runs `helm rollback` to prior release revision |
| Manual | On-call engineer decision | Manual pipeline job, any environment, `helm rollback <release> <revision>` |
| Image rollback | Bad image, infra healthy | Re-deploy prior immutable tag via `helm upgrade --set image.tag=<prior-sha>` |
| Helm rollback | Bad chart/values change | `helm rollback` to prior release revision (Helm retains history) |
| Database rollback | Migration incompatible with rolled-back app version | Down-migration job from `gitlab/deploy/db-migration-pipeline.yml`, gated separately since it's rarely safely automatic |
| Emergency rollback | SEV-1, Production only | Single-click pipeline job, bypasses the standard 2-approver gate, requires only 1 on-call approver, auto-pages the incident channel |

## Branch protection

Configured in GitLab (Settings → Repository → Protected branches):

| Branch | Push access | Merge access | Force push | Required approvals | Required pipeline |
|---|---|---|---|---|---|
| `main` | No one (MR only) | Maintainers | Never | 2 (Code Owners + CAB) | Must pass |
| `develop` | No one (MR only) | Developers+ | Never | 1 (Code Owners) | Must pass |
| `release/*` | No one (MR only) | Maintainers | Never | 1 (Release Manager) | Must pass |
| `hotfix/*` | Developers | Maintainers | Never | 1 (Code Owners) | Must pass |
| `feature/*`, `bugfix/*` | Author | Author | Allowed (own branch only) | 1 (Code Owners) | Must pass |

Additional project settings: "Delete source branch by default" on;
"Pipelines must succeed" on for all protected branches; force-push disabled
platform-wide via protected branch rules rather than per-user permissions.

## Tag strategy

[Semantic Versioning 2.0.0](https://semver.org/): `vMAJOR.MINOR.PATCH`,
e.g. `v1.4.0`, `v1.4.1`.

- Tags are created **only** on `main`, only by the release pipeline
  (`gitlab/release/release-pipeline.yml`) immediately after a `release/*` or
  `hotfix/*` merge — never manually, to guarantee the tag always points at a
  commit that passed the full gate chain.
- `MAJOR` bumps on breaking API changes (manual override in the release MR
  description: `BREAKING CHANGE:` footer, per Conventional Commits).
- `MINOR` bumps on every `release/*` merge (new functionality).
- `PATCH` bumps on every `hotfix/*` merge.
- The tag is protected (Settings → Repository → Protected tags,
  `v*` pattern, "Maintainers" only) and is the value used for
  `image.tag` in the Production Helm release — Production **only** ever
  deploys a tagged, signed (Cosign, Stage 20), SBOM-attested (Stage 19)
  image. Every other environment may deploy an untagged `<branch>-<short-sha>`
  image.
- The Git tag and the container image tag are always identical strings,
  enforced by `gitlab/release/release-pipeline.yml` re-tagging the
  already-scanned/signed ECR image rather than rebuilding it — this is what
  guarantees "what was tested is what ships."

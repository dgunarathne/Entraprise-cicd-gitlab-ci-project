# Approval Gates

Every human approval point in the pipeline. GitLab enforces required
approvers via **Protected Environments** (Settings → CI/CD → Protected
Environments) — a project-level configuration, not something expressible
purely in `.gitlab-ci.yml`. Each gate below is a `when: manual` job
targeting a specific GitLab `environment:` name; the *number of required
approvers* for that environment name is what must be configured in the
GitLab UI (noted per gate).

| Gate | Job | GitLab environment | Required approvers | Configured for |
|---|---|---|---|---|
| UAT sign-off | `uat-approval` (`gitlab/deploy/deploy-uat.yml`) | `uat` | 1 | Product Owner |
| Production deploy | `production-approval` (`gitlab/deploy/deploy-prod.yml`) | `production` | 2 | Change Advisory Board |
| Hotfix production deploy | `hotfix-approval` (`gitlab/deploy/hotfix-pipeline.yml`) | `production-hotfix` | 1 (reduced, time-boxed to 1h) | Any CAB member |
| Emergency rollback | `emergency-rollback-prod` (`gitlab/rollback/emergency-rollback.yml`) | `production-emergency` | 1 | Any on-call engineer |
| Feature environment teardown | `stop-feature` (`gitlab/deploy/feature.yml`) | `feature/<slug>` | none (author-triggered) | — |
| Database migration (per env) | `migrate-<env>` (`gitlab/deploy/db-migration-pipeline.yml`) | matches deploy target | none beyond `when: manual` | Whoever runs it |
| Database rollback (per env) | `database-rollback-<env>` (`gitlab/rollback/database-rollback.yml`) | matches deploy target | none beyond `when: manual` + `CONFIRM_DATA_LOSS=yes` | Whoever runs it |
| Platform bootstrap (per env) | `bootstrap-*` (`gitlab/ci/platform-bootstrap.yml`) | `platform-<env>` | none beyond `when: manual` | Platform team |

Rollback types beyond Automatic/Emergency (Manual, Image, Helm) are
`when: manual` jobs but deliberately have **no** GitLab Protected
Environment approver requirement beyond the trigger itself — see
`docs/rollback-strategy.md`: these exist precisely so an on-call engineer
can act without waiting on a second approver, the same way Emergency
Rollback's reduced gate does, just without the additional incident-channel
paging.

## Why UAT gets 1 approver and Production gets 2

UAT sign-off is a single stakeholder confirming functionality meets
requirements — there's one person whose judgment matters (the Product
Owner). Production is a Change Advisory Board decision specifically
*because* a bad Production deploy has a blast radius no single approver
should carry alone; requiring 2 approvers is what makes "Production
Approval" a real control rather than a formality one person rubber-stamps.

## Why the reduced hotfix/emergency gates aren't "no gate"

Both `production-hotfix` and `production-emergency` still require **1**
approver, never zero. The distinction from the standard 2-approver
Production gate is entirely about *speed under time pressure*, not about
removing oversight — an unreviewed, unapproved path directly to Production
is not something this platform implements under any circumstance,
including SEV-1.

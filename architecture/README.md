# architecture/

Architecture Decision Records — the *why* behind platform-level choices
that are easy to second-guess later without the original context. Each
follows the same short format: Status, Context, Decision, Consequences.

| ADR | Decision |
|---|---|
| [0001](0001-no-gitops-controller.md) | Deploy via `helm upgrade --install` from CI, not a GitOps controller |
| [0002](0002-trunk-adjacent-gitflow.md) | Trunk-adjacent GitFlow variant, not pure trunk-based development |
| [0003](0003-deployment-strategy-per-environment.md) | Rolling for Dev/QA/UAT, canary for Staging, blue-green for Production |
| [0004](0004-single-aws-account-multi-vpc.md) | One AWS account, five VPCs — not an account per environment |
| [0005](0005-terraform-scope-boundary.md) | Terraform stops at "empty cluster + IAM plumbing"; Helm owns everything running inside it |

An ADR here is never edited to reflect a reversed decision — if a later
decision supersedes an earlier one, the earlier ADR's Status changes to
`Superseded by ADR-000N` and a new ADR is added. The record of what was
decided *and reconsidered* is part of the value.

# ADR 0004: One AWS account, five VPCs — not an account per environment

**Status**: Accepted

## Context

A common Fortune 100 pattern is one AWS account per environment (or per
environment tier), giving hard IAM/billing/blast-radius isolation between,
say, Production and everything else. This platform instead provisions all
five environments (`terraform/environments/{dev,qa,uat,staging,prod}`) into
a single AWS account, isolated from each other by VPC and IAM role scope
rather than account boundary.

## Decision

Single AWS account. Isolation between environments comes from: separate
VPCs with non-overlapping CIDRs (`10.0.0.0/16` through `10.4.0.0/16`),
separate EKS clusters, separate IAM roles per environment
(`ecp-ci-deploy-<env>`, each trusted only by GitLab ID tokens whose
`environment` claim matches), and separate AWS Secrets Manager namespacing
(`enterprise-cicd-platform/<env>/...`).

## Consequences

**Cost accepted**: a compromised or misconfigured IAM role in this account
has a *theoretical* path to affect another environment in the same
account that a hard account boundary would foreclose entirely — mitigated,
but not eliminated, by every `ecp-ci-deploy-<env>` role's trust condition
being scoped to a specific GitLab environment name
(`terraform/global/main.tf`) and every EKS access entry being
namespace-scoped (`access_scope: "namespace"` in
`terraform/environments/<env>/main.tf`) rather than cluster-wide.

**What this simplifies**: `terraform/global` (the GitLab OIDC provider,
the shared ECR registry, the per-environment CI roles) exists exactly
once, in one account, rather than needing cross-account trust
relationships or a repeated bootstrap per account. The "one image,
promoted by re-tagging, never rebuilt per environment"
guarantee (`docs/branch-strategy.md#tag-strategy`) is also simpler to
reason about with one shared registry than with per-account registries
requiring cross-account replication.

**Why this is still defensible for a reference platform, and where a real
Fortune 100 deployment would likely diverge**: this repository optimizes
for "one AWS account a reader can stand up and understand end-to-end."
A production deployment at real scale, particularly one where Production's
compliance/audit boundary needs to be provably separate from every
lower environment's, would reasonably split at minimum Production into
its own account — the IAM-role-scoping approach here still applies
*within* that split, it just also gets the account boundary on top. The
per-environment Terraform roots in this repository are already structured
so that split is additive (point `terraform/environments/prod`'s provider
block at a different account, without changing the module itself) rather
than a restructure.

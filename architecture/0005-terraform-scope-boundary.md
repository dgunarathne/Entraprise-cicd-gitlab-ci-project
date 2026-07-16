# ADR 0005: Terraform stops at "empty cluster + IAM plumbing"; Helm owns everything running inside it

**Status**: Accepted

## Context

Terraform *could* manage Kubernetes resources directly (via its
`kubernetes` and `helm` providers) — including installing cluster
add-ons and even the application itself. This platform draws a hard line
instead: Terraform provisions AWS resources only (VPC, EKS control plane
and node groups, IAM/IRSA, ECR, Secrets Manager, the OIDC trust). Every
Kubernetes-native resource — cluster add-ons and the application both —
is installed via `helm upgrade --install` from GitLab CI (see ADR 0001).

## Decision

`terraform/` never contains a `kubernetes_*` or `helm_release` resource.
`terraform apply`'s output is "a working, empty EKS cluster with the IAM
roles/OIDC trust relationships that Helm-deployed workloads will need" and
nothing more.

## Consequences

**What this buys**: `terraform apply` never needs `kubectl`/cluster
credentials at all — its AWS OIDC role (`ecp-ci-deploy-<env>` for app
infra changes, or a human's own credentials for `terraform/bootstrap`)
never needs `eks:AccessKubernetesApi`. Conversely, every `helm upgrade`
invocation needs only Kubernetes RBAC (granted via EKS access entries) and
never needs AWS IAM permissions beyond what IRSA already grants the
specific pod being deployed. Two credential surfaces, cleanly separated by
which layer they operate on, rather than one identity needing "can change
AWS infrastructure" and "can change what's running in the cluster"
simultaneously.

**What this costs**: no single `terraform plan` shows the full effect of
a change that touches both a Terraform-managed AWS resource and a
Helm-managed Kubernetes resource in the same logical change (e.g., a new
IRSA role for a new cluster add-on, plus that add-on's Helm installation)
— these are necessarily two separate steps,
`terraform apply` then `helm upgrade --install`
(`gitlab/ci/platform-bootstrap.yml`'s jobs consistently follow this
two-step pattern: Terraform first if IAM changed, then the Helm install).

**Where the line actually falls, precisely**: EKS *access entries*
(`aws_eks_access_entry` / `aws_eks_access_policy_association` in
`terraform/modules/eks`) are the one place Terraform reaches toward
Kubernetes RBAC — because they're an AWS API (`eks:` actions), not a
Kubernetes API call, provisioning them doesn't violate the boundary this
ADR draws. They're what makes a CI role's *later* `helm upgrade` (using
Kubernetes RBAC, not Terraform) actually authorized.

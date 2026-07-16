# Terraform Modules

Module-by-module reference for `terraform/modules/`. See
`terraform/README.md` for the folder layout, apply order, and environment
sizing philosophy — this document is the inputs/outputs/responsibility
breakdown for each reusable module.

## `modules/vpc`

**Creates**: VPC, public + private subnets (one pair per AZ), Internet
Gateway, NAT Gateway(s) (`single_nat_gateway` toggles one-shared vs.
one-per-AZ), route tables, an S3 gateway endpoint, and interface endpoints
for ECR (api + dkr), STS, CloudWatch Logs, and Secrets Manager — keeping
that traffic off the public internet entirely. Optional VPC Flow Logs to
CloudWatch.

**Key inputs**: `cidr_block`, `azs`, `public_subnet_cidrs`,
`private_subnet_cidrs`, `single_nat_gateway`, `cluster_name` (for the
`kubernetes.io/cluster/<name>` discovery tags the AWS Load Balancer
Controller and Cluster Autoscaler require).

**Key outputs**: `vpc_id`, `public_subnet_ids`, `private_subnet_ids`.

## `modules/eks`

**Creates**: the EKS control plane (with envelope encryption via a
dedicated KMS key), the IAM OIDC provider (the foundation of IRSA — every
`modules/iam-irsa` binding trusts this), managed node groups (one
`aws_eks_node_group` per entry in `var.node_groups`), the core add-ons
(`vpc-cni`, `kube-proxy`, `coredns`, `aws-ebs-csi-driver` — the last with
its own inline IRSA role, built directly in this module rather than via
`modules/iam-irsa` to avoid a circular dependency on the OIDC provider this
same module creates), and EKS Access Entries for any
`additional_access_entries` passed in (this is how the per-environment
Terraform roots grant the CI deploy role and the platform-admin role
cluster access, rather than the legacy `aws-auth` ConfigMap).

**Key inputs**: `cluster_name`, `cluster_version`, `vpc_id`, `subnet_ids`,
`endpoint_public_access`, `node_groups` (a map of instance
types/capacity/scaling per group), `additional_access_entries`.

**Key outputs**: `cluster_endpoint`, `oidc_provider_arn`,
`oidc_provider_url` (both consumed directly by `modules/iam-irsa`),
`node_role_arn`, `kms_key_arn`.

## `modules/ecr`

**Creates**: one repository per entry in `repository_names`
(`IMAGE_TAG_MUTABILITY=IMMUTABLE` — see
`docs/branch-strategy.md#tag-strategy` for why this matters), a lifecycle
policy (expire untagged images quickly; bound the count of
`develop-`/`feature-`/`bugfix-`-tagged images; never expire `v*` release
tags), and a repository policy granting push to specific principal ARNs
and pull to a broader set (in practice, gated by IAM identity-based
policy rather than this resource policy — see `terraform/global/main.tf`'s
comment on why).

**Key inputs**: `repository_names`, `push_principal_arns`,
`pull_principal_arns`, `untagged_image_expiry_days`,
`tagged_image_keep_count`.

**Key outputs**: `repository_urls`, `repository_arns` (both maps, keyed by
repository name).

## `modules/iam-irsa`

**Creates**: exactly one IAM role, trusted via
`sts:AssumeRoleWithWebIdentity` federated to a specific EKS cluster's OIDC
provider, with a trust condition matching **one exact**
`system:serviceaccount:<namespace>:<name>` pair — no wildcards. This is
the single reusable building block behind every "a specific Kubernetes
ServiceAccount can call specific AWS APIs" relationship in the platform
(the External Secrets Operator role in each environment being the
concrete example — see `terraform/environments/<env>/main.tf`'s
`module.external_secrets_irsa`).

**Key inputs**: `role_name`, `oidc_provider_arn`, `oidc_provider_url`,
`namespace`, `service_account_name`, `policy_arns` (managed policies to
attach) and/or `inline_policy_json`.

**Key outputs**: `role_arn` — set as the target ServiceAccount's
`eks.amazonaws.com/role-arn` annotation.

## `modules/secrets-manager`

**Creates**: one AWS Secrets Manager secret per entry in `var.secrets`,
each prefixed `enterprise-cicd-platform/<environment>/<key>` so
environments never collide in the same account, optionally seeded with a
`random_password` (only on first creation — `ignore_changes` on
`secret_string` means re-applying this module never clobbers a value a
rotation process has since updated), and a resource policy granting read
access to specific principal ARNs (in practice, the environment's External
Secrets IRSA role).

**Key inputs**: `environment`, `secrets` (map of key →
`{description, generate_random_password, recovery_window_days}`),
`reader_principal_arns`.

**Key outputs**: `secret_arns`, `secret_names` (both maps).

## `modules/state-backend`

**Creates**: the S3 bucket (versioned, KMS-encrypted, public access
blocked) and DynamoDB table (`PAY_PER_REQUEST`, point-in-time recovery)
every other root's `backend.tf` points at. Applied exactly once, by
`terraform/bootstrap` — see that folder's own `README.md` for why it can't
use the remote backend it creates, and can't be automated the way every
other Terraform apply is.

**Key inputs**: `bucket_name`, `dynamodb_table_name`.

**Key outputs**: `bucket_name`, `dynamodb_table_name`, `kms_key_arn`.

## How the roots compose these

`terraform/global` composes `modules/ecr` plus its own inline IAM
(the GitLab OIDC provider and per-environment CI deploy roles — not a
reusable module, since there's exactly one of each in the whole platform).
Each `terraform/environments/<env>` composes `modules/vpc` →
`modules/eks` → `modules/iam-irsa` (for External Secrets) →
`modules/secrets-manager`, in that dependency order, and reads (never
writes) `terraform/global`'s state via `terraform_remote_state` to learn
its CI deploy role's ARN. `terraform/bootstrap` composes only
`modules/state-backend`, standing alone with a local backend.

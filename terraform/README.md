# terraform/

All AWS infrastructure for the platform, as code. Nothing in this repository
is ever created by clicking in the AWS console — if a resource exists, a
`.tf` file in this folder is why.

## Layout

```
terraform/
├── modules/           # Reusable building blocks. No module here is ever applied directly.
│   ├── vpc/            # VPC, public/private subnets, NAT, route tables, VPC endpoints, flow logs
│   ├── eks/             # EKS control plane, OIDC provider, managed node groups, core add-ons
│   ├── ecr/              # Container repositories, lifecycle policy, repository policy
│   ├── iam-irsa/          # Generic "namespace/serviceaccount -> IAM role" IRSA binding
│   ├── secrets-manager/    # AWS Secrets Manager secrets + read-access policy
│   └── state-backend/       # The S3 bucket + DynamoDB table every root's backend.tf points at
├── bootstrap/          # Applied once, manually. Creates the remote state backend itself.
├── global/             # Applied once per platform. Shared ECR repos + GitLab OIDC + per-env CI deploy roles.
└── environments/
    ├── dev/       # Each is a complete, independent root module: its own
    ├── qa/        # VPC, its own EKS cluster, its own secrets. Apply order
    ├── uat/       # between environments doesn't matter — they don't
    ├── staging/   # reference each other, only terraform/global (read-only,
    └── prod/      # via terraform_remote_state).
```

## Apply order

1. **`terraform/bootstrap`** — once, manually, by a human. See its own
   README for why it can't be automated. Creates the S3/DynamoDB state
   backend every other root uses.
2. **`terraform/global`** — once, then on any change to the environment
   list, the shared ECR repos, or the GitLab OIDC trust. Creates the IAM OIDC
   provider trusting GitLab.com, one CI/CD deploy IAM role per environment,
   and the ECR repositories shared across every environment (one image,
   promoted by re-tagging — see [`docs/branch-strategy.md`](../docs/branch-strategy.md#tag-strategy)
   — never rebuilt per environment).
3. **`terraform/environments/<env>`** — any order, independently. Each
   creates that environment's VPC, EKS cluster, and Secrets Manager secrets,
   and reads (never writes) `terraform/global`'s state to learn its CI
   deploy role's ARN and the shared ECR registry URL.

Deliberately, `terraform/global` never reads `terraform/environments/*`
state. If it did, applying `global` would require every environment to
already exist, and applying an environment would require `global` to already
know that environment's cluster ARN — a circular bootstrap order. Instead,
`global`'s per-environment IAM policies reference a *predictable* cluster
ARN built from the `<cluster_name_prefix>-<environment>` naming convention
(`terraform/global/main.tf`), which is valid whether or not the cluster
exists yet.

## How this is invoked from CI/CD

`gitlab/ci/terraform-pipeline.yml` (delivered with the `gitlab/` folder) runs
`terraform fmt -check`, `terraform validate`, and `terraform plan` on every
merge request that touches `terraform/**`, scoped to whichever root(s)
changed. `terraform apply` for `terraform/global` and each
`terraform/environments/<env>` runs only on `main`, gated the same way an
application Production deploy is: plan output attached to the MR for human
review, apply requires the matching environment's approval gate. `checkov`
(Stage 7's IaC scan — see [`security/policies/`](../security/)) runs against
every root before plan.

## Environment sizing philosophy

- **dev/qa**: single NAT Gateway, public API endpoint, 2 AZs, small
  instances, SPOT capacity where possible. Optimized for cost and iteration
  speed; losing a NAT Gateway or a spot node for a few minutes is a
  non-event.
- **uat**: like dev/qa but ON_DEMAND app nodes — UAT sign-off sessions are
  business-facing and shouldn't be interrupted by a spot reclaim mid-demo.
- **staging/production**: 3 AZs, one NAT Gateway per AZ (no single point of
  failure), **no public EKS API endpoint**. Deploy jobs against these two
  environments run on self-hosted GitLab Runners deployed inside the same
  VPC (documented in `docs/pipelines/deployment-pipeline.md`, delivered with
  `gitlab/`) rather than GitLab.com's shared SaaS runners, since the shared
  runner fleet has no route to a private-only endpoint. Lower environments
  keep the public endpoint for developer convenience and because a shared
  SaaS runner is sufficient for their weaker blast-radius requirements.
- Every environment's Secrets Manager secrets, VPC CIDR, and EKS cluster are
  fully independent — there is no shared "environment" resource anywhere in
  this folder, matching the "separate everything per environment"
  requirement in the platform spec.

## Local verification

Every module and every root in this folder has been run through:

```bash
terraform fmt -check
terraform init -backend=false   # or a real backend, once bootstrap has run
terraform validate
```

as part of building this repository — not just written and assumed
correct. `terraform plan` requires real AWS credentials and the bootstrap
stack to have been applied first (for the remote state backend), so it
cannot be verified without an AWS account; `validate` is the ceiling of what
can be checked without one.

## What Terraform does *not* manage

Cluster add-ons (ingress-nginx, cert-manager, kube-prometheus-stack, Loki,
Tempo, the OpenTelemetry Collector, Vault, External Secrets Operator, OPA
Gatekeeper) and the application itself are deployed with
`helm upgrade --install` from GitLab CI/CD, not Terraform — see
[`gitlab/ci/platform-bootstrap.yml`](../gitlab/) and
[`helm/`](../helm/). Terraform's job stops at "a working, empty EKS
cluster with the IAM plumbing Helm-deployed workloads need to authenticate
to AWS." This split keeps a `terraform apply` from ever needing cluster
credentials, and keeps a `helm upgrade` from ever needing AWS IAM
permissions beyond what IRSA already grants the pod it's rendering.

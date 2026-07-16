# terraform/bootstrap

Creates the S3 bucket + DynamoDB table that every other Terraform root
(`terraform/global`, `terraform/environments/*`) uses as its remote state
backend. This is the one piece of platform infrastructure that cannot
itself live in remote state, for the obvious chicken-and-egg reason — so it
uses a local backend and is applied exactly once by a human (or a
one-time, manually-triggered pipeline job — never on every push).

## First-time setup

```bash
cd terraform/bootstrap
terraform init
terraform apply
```

This creates `terraform.tfstate` locally. **Store that file somewhere
durable and access-controlled outside of Git** (e.g. an encrypted S3
location known only to platform admins, or your organization's break-glass
secrets store) — it is the only record of how to re-import or destroy the
state backend itself.

## Optional: migrate this state into the bucket it just created

Once the bucket exists, you can move this stack's own state into it for
durability (recommended once your team is larger than "the one person who
ran bootstrap"):

```bash
cat > backend_override.tf <<'EOF'
terraform {
  backend "s3" {
    bucket         = "enterprise-cicd-platform-tfstate"
    key            = "bootstrap/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "enterprise-cicd-platform-tflocks"
    encrypt        = true
  }
}
EOF
terraform init -migrate-state
```

(`backend_override.tf` is intentionally in `.gitignore` — every team
migrates on their own schedule, and a committed override would fight the
local-backend default other operators expect on first clone.)

## Why this isn't in `gitlab/`

Every other Terraform stack in this repository is planned/applied by a
GitLab CI/CD pipeline (`gitlab/ci/terraform-pipeline.yml`, delivered with
the `gitlab/` folder). This one deliberately is not: it runs before any
pipeline can exist to run it, and re-running it is a near-zero-frequency,
high-blast-radius operation (it holds the lock table every other pipeline
depends on) that belongs behind a human running `terraform apply` at a
keyboard, not behind a green checkmark.

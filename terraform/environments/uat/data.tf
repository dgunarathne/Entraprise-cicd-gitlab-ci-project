# Reads terraform/global's outputs (ECR registry, GitLab CI deploy role
# ARNs). This is intentionally one-directional: environments/* read
# global's state; global never reads environments/* state (see
# terraform/global/main.tf for why — it would create a circular apply
# order between the two stacks).
data "terraform_remote_state" "global" {
  backend = "s3"

  config = {
    bucket = "enterprise-cicd-platform-tfstate"
    key    = "global/terraform.tfstate"
    region = "us-east-1"
  }
}

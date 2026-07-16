provider "aws" {
  region = var.region

  default_tags {
    tags = {
      Platform      = "enterprise-cicd-platform"
      ManagedBy     = "terraform"
      TerraformRoot = "environments/${var.environment}"
      Environment   = var.environment
    }
  }
}

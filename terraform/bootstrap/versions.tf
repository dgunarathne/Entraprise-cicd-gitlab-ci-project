terraform {
  required_version = ">= 1.9.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.70"
    }
  }

  # Deliberately local: this stack creates the S3 bucket + DynamoDB table
  # that every other stack's backend.tf points at. It cannot depend on
  # infrastructure it hasn't created yet. See README.md in this folder for
  # the one-time bootstrap procedure, including the optional migration of
  # this state file itself into the bucket it creates.
  backend "local" {
    path = "terraform.tfstate"
  }
}

terraform {
  backend "s3" {
    bucket         = "enterprise-cicd-platform-tfstate"
    key            = "environments/prod/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "enterprise-cicd-platform-tflocks"
    encrypt        = true
  }
}

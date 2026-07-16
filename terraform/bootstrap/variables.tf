variable "region" {
  description = "AWS region hosting the Terraform state backend."
  type        = string
  default     = "us-east-1"
}

variable "state_bucket_name" {
  description = "Globally-unique S3 bucket name for Terraform remote state. Must match the bucket referenced in every environment's backend.tf."
  type        = string
  default     = "enterprise-cicd-platform-tfstate"
}

variable "state_lock_table_name" {
  description = "DynamoDB table name for Terraform state locking. Must match every environment's backend.tf."
  type        = string
  default     = "enterprise-cicd-platform-tflocks"
}

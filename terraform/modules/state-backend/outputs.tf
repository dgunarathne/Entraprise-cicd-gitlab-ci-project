output "bucket_name" {
  description = "S3 bucket name holding Terraform state — reference this in every environment's backend.tf."
  value       = aws_s3_bucket.state.id
}

output "dynamodb_table_name" {
  description = "DynamoDB table name used for state locking — reference this in every environment's backend.tf."
  value       = aws_dynamodb_table.locks.name
}

output "kms_key_arn" {
  description = "KMS key ARN used to encrypt state."
  value       = aws_kms_key.state.arn
}

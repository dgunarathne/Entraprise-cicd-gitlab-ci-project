output "state_bucket_name" {
  value = module.state_backend.bucket_name
}

output "state_lock_table_name" {
  value = module.state_backend.dynamodb_table_name
}

output "state_kms_key_arn" {
  value = module.state_backend.kms_key_arn
}

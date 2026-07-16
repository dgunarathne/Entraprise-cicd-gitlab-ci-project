module "state_backend" {
  source = "../modules/state-backend"

  bucket_name         = var.state_bucket_name
  dynamodb_table_name = var.state_lock_table_name

  tags = {
    Platform = "enterprise-cicd-platform"
  }
}

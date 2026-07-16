output "secret_arns" {
  description = "Map of secret key to ARN — used by the ExternalSecret manifest's secretRef and by IAM policies scoping IRSA read access."
  value       = { for k, s in aws_secretsmanager_secret.this : k => s.arn }
}

output "secret_names" {
  description = "Map of secret key to fully-qualified Secrets Manager name."
  value       = { for k, s in aws_secretsmanager_secret.this : k => s.name }
}

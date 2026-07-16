output "cluster_name" {
  value = module.eks.cluster_name
}

output "cluster_endpoint" {
  value = module.eks.cluster_endpoint
}

output "vpc_id" {
  value = module.vpc.vpc_id
}

output "ecr_repository_urls" {
  description = "Passthrough of terraform/global's shared ECR registry, so `terraform output` from this environment is enough to build a deploy command without also querying the global stack."
  value       = data.terraform_remote_state.global.outputs.ecr_repository_urls
}

output "external_secrets_irsa_role_arn" {
  description = "Set as the eks.amazonaws.com/role-arn annotation on the \"external-secrets\" ServiceAccount via this environment's helm values file."
  value       = module.external_secrets_irsa.role_arn
}

output "secret_arns" {
  value = module.secrets_manager.secret_arns
}

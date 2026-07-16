output "gitlab_oidc_provider_arn" {
  description = "ARN of the GitLab OIDC provider."
  value       = aws_iam_openid_connect_provider.gitlab.arn
}

output "ci_deploy_role_arns" {
  description = "Map of environment to its CI/CD deploy role ARN. Fed into each environment's additional_access_entries so the matching environment's EKS cluster grants that role kubectl access."
  value       = { for env, role in aws_iam_role.ci_deploy : env => role.arn }
}

output "platform_admin_role_arn" {
  description = "ARN of the shared platform-bootstrap role. Fed into every environment's additional_access_entries with cluster-admin scope — see gitlab/ci/platform-bootstrap.yml."
  value       = aws_iam_role.platform_admin.arn
}

output "ecr_repository_urls" {
  description = "Map of repository name to registry URL — used as the IMAGE_REGISTRY / CI variable in gitlab/ci/docker-build.yml."
  value       = module.ecr.repository_urls
}

output "ecr_repository_arns" {
  value = module.ecr.repository_arns
}

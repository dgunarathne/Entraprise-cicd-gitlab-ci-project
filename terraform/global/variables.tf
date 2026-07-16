variable "region" {
  description = "AWS region hosting the platform."
  type        = string
  default     = "us-east-1"
}

variable "environments" {
  description = "Every environment the platform deploys to. Must exactly match the directory names under terraform/environments/ and the cluster_name_prefix-<env> convention every environment's EKS cluster uses."
  type        = list(string)
  default     = ["dev", "qa", "uat", "staging", "prod"]
}

variable "cluster_name_prefix" {
  description = "Prefix used to build the predictable EKS cluster ARN each per-environment CI deploy role is scoped to (arn:aws:eks:<region>:<account>:cluster/<prefix>-<env>). Must match what terraform/environments/<env>/terraform.tfvars names its cluster."
  type        = string
  default     = "ecp"
}

variable "repository_names" {
  description = "ECR repositories shared across every environment — one image, promoted by re-tagging, never rebuilt per environment."
  type        = list(string)
  default     = ["sample-service"]
}

variable "gitlab_project_path" {
  description = "Full GitLab project path (group/subgroup/project) this OIDC trust is scoped to, e.g. \"enterprise/enterprise-cicd-platform\". Prevents any other GitLab project from assuming these roles."
  type        = string
}

variable "gitlab_oidc_audience" {
  description = "Audience (aud claim) GitLab CI/CD ID tokens are issued with. Must match the `aud` value configured in gitlab/templates/*.yml's `id_tokens: AWS_ID_TOKEN: aud:` block. https://gitlab.com is correct for GitLab.com SaaS."
  type        = string
  default     = "https://gitlab.com"
}

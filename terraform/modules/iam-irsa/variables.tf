variable "role_name" {
  description = "Name of the IAM role."
  type        = string
}

variable "oidc_provider_arn" {
  description = "ARN of the EKS cluster's IAM OIDC provider (from module.eks.oidc_provider_arn)."
  type        = string
}

variable "oidc_provider_url" {
  description = "URL of the EKS cluster's IAM OIDC provider, without the leading https:// (from module.eks.oidc_provider_url)."
  type        = string
}

variable "namespace" {
  description = "Kubernetes namespace the service account lives in."
  type        = string
}

variable "service_account_name" {
  description = "Kubernetes ServiceAccount name this role is scoped to (IRSA trust condition matches exactly this namespace/name pair — no other pod can assume it)."
  type        = string
}

variable "policy_arns" {
  description = "List of existing AWS-managed or customer-managed IAM policy ARNs to attach."
  type        = list(string)
  default     = []
}

variable "inline_policy_json" {
  description = "Optional inline policy document (as JSON string, e.g. from data.aws_iam_policy_document.*.json) to attach directly to the role."
  type        = string
  default     = null
}

variable "tags" {
  description = "Common tags applied to the role."
  type        = map(string)
  default     = {}
}

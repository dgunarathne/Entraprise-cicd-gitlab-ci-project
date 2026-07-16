variable "environment" {
  description = "Environment name (dev, qa, uat, staging, prod) — prefixed onto every secret name so environments never collide in the same account."
  type        = string
}

variable "secrets" {
  description = "Map of secret key (e.g. \"database-credentials\") to its configuration."
  type = map(object({
    description              = string
    generate_random_password = bool
    recovery_window_days     = number
  }))
}

variable "kms_key_arn" {
  description = "KMS key ARN for secret encryption. If null, uses the account default aws/secretsmanager key."
  type        = string
  default     = null
}

variable "reader_principal_arns" {
  description = "IAM principal ARNs (typically an IRSA role used by External Secrets Operator) allowed to read these secrets."
  type        = list(string)
}

variable "tags" {
  description = "Common tags applied to every secret."
  type        = map(string)
  default     = {}
}

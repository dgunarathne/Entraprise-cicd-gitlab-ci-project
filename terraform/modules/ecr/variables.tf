variable "repository_names" {
  description = "ECR repository names to create, e.g. [\"sample-service\"]. One repository serves every environment — images are promoted by re-tagging, never rebuilt per environment."
  type        = list(string)
}

variable "image_tag_mutability" {
  description = "IMMUTABLE prevents a tag from ever being overwritten once pushed — required so a Git tag (see docs/branch-strategy.md tag strategy) always resolves to exactly one image."
  type        = string
  default     = "IMMUTABLE"
}

variable "scan_on_push" {
  description = "Enable ECR basic image scanning on every push (in addition to the Trivy/Docker Scout scan in Stage 18 — defense in depth)."
  type        = bool
  default     = true
}

variable "kms_key_arn" {
  description = "KMS key ARN for repository encryption. If null, a dedicated key is created."
  type        = string
  default     = null
}

variable "untagged_image_expiry_days" {
  description = "Days after which untagged images are expired by the lifecycle policy."
  type        = number
  default     = 7
}

variable "tagged_image_keep_count" {
  description = "Number of most-recent tagged images to retain per environment tag prefix (dev-, qa-, uat-, staging-, v — see lifecycle policy)."
  type        = number
  default     = 30
}

variable "push_principal_arns" {
  description = "IAM principal ARNs (e.g. the GitLab CI deploy roles) allowed to push images."
  type        = list(string)
}

variable "pull_principal_arns" {
  description = "IAM principal ARNs (e.g. EKS node roles) allowed to pull images."
  type        = list(string)
}

variable "tags" {
  description = "Common tags applied to every resource."
  type        = map(string)
  default     = {}
}

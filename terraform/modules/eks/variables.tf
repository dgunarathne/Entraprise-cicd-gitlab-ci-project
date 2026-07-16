variable "cluster_name" {
  description = "Name of the EKS cluster."
  type        = string
}

variable "cluster_version" {
  description = "Kubernetes version for the EKS control plane, e.g. \"1.31\"."
  type        = string
}

variable "vpc_id" {
  description = "VPC ID the cluster and nodes are deployed into (module.vpc.vpc_id)."
  type        = string
}

variable "subnet_ids" {
  description = "Private subnet IDs for the control plane ENIs and worker nodes (module.vpc.private_subnet_ids)."
  type        = list(string)
}

variable "endpoint_public_access" {
  description = "Whether the EKS API server endpoint is reachable from the public internet. Restricted further by endpoint_public_access_cidrs. Production should keep this false and rely on the private endpoint + a bastion/VPN, or a tightly scoped CIDR allowlist for the GitLab runner egress range."
  type        = bool
  default     = true
}

variable "endpoint_public_access_cidrs" {
  description = "CIDR blocks allowed to reach the public API server endpoint, when enabled."
  type        = list(string)
  default     = ["0.0.0.0/0"]
}

variable "node_groups" {
  description = "Map of managed node group configurations, keyed by node group name."
  type = map(object({
    instance_types = list(string)
    capacity_type  = string # ON_DEMAND | SPOT
    min_size       = number
    max_size       = number
    desired_size   = number
    disk_size_gb   = number
    labels         = map(string)
    taints = list(object({
      key    = string
      value  = string
      effect = string # NO_SCHEDULE | NO_EXECUTE | PREFER_NO_SCHEDULE
    }))
  }))
}

variable "enabled_cluster_log_types" {
  description = "EKS control plane log types shipped to CloudWatch Logs."
  type        = list(string)
  default     = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
}

variable "cluster_log_retention_days" {
  description = "CloudWatch Logs retention for EKS control plane logs."
  type        = number
  default     = 90
}

variable "additional_access_entries" {
  description = "Extra IAM principal ARNs to grant cluster access, e.g. the CI/CD deploy roles from terraform/global. Keyed by an arbitrary identifier, value is the object below."
  type = map(object({
    principal_arn = string
    policy_arn    = string # e.g. arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy
    access_scope  = string # "cluster" or "namespace"
    namespaces    = list(string)
  }))
  default = {}
}

variable "tags" {
  description = "Common tags applied to every resource."
  type        = map(string)
  default     = {}
}

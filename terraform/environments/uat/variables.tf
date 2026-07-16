variable "environment" {
  description = "Environment name — must match a key in terraform/global's var.environments and this cluster's aws_eks_cluster name suffix."
  type        = string
}

variable "region" {
  description = "AWS region for this environment."
  type        = string
  default     = "us-east-1"
}

variable "cluster_name_prefix" {
  description = "Must match terraform/global's var.cluster_name_prefix — together with var.environment this forms the EKS cluster name (\"<prefix>-<environment>\") that global's CI deploy role IAM policy already grants eks:DescribeCluster on."
  type        = string
  default     = "ecp"
}

variable "cluster_version" {
  description = "Kubernetes version for the EKS control plane."
  type        = string
}

variable "vpc_cidr" {
  description = "CIDR block for this environment's VPC."
  type        = string
}

variable "azs" {
  description = "Availability zones for this environment."
  type        = list(string)
}

variable "public_subnet_cidrs" {
  type = list(string)
}

variable "private_subnet_cidrs" {
  type = list(string)
}

variable "single_nat_gateway" {
  description = "true = one shared NAT Gateway (cheaper, lower-tier environments). false = one NAT Gateway per AZ (HA, staging/production)."
  type        = bool
}

variable "endpoint_public_access" {
  description = "Whether the EKS API server has a public endpoint. Lower environments (dev/qa/uat) keep this on for developer convenience; staging/production keep it off — deploy jobs there run on self-hosted GitLab Runners inside the VPC (see docs/pipelines/deployment-pipeline.md, delivered with gitlab/)."
  type        = bool
}

variable "node_groups" {
  description = "Managed node group configuration for this environment."
  type = map(object({
    instance_types = list(string)
    capacity_type  = string
    min_size       = number
    max_size       = number
    desired_size   = number
    disk_size_gb   = number
    labels         = map(string)
    taints = list(object({
      key    = string
      value  = string
      effect = string
    }))
  }))
}

variable "ci_deploy_access_policy_arn" {
  description = "EKS access policy ARN granted to this environment's GitLab CI deploy role. AmazonEKSEditPolicy allows managing workloads/config without granting RBAC or node-level admin."
  type        = string
  default     = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSEditPolicy"
}

variable "secrets" {
  description = "AWS Secrets Manager secrets to provision for this environment."
  type = map(object({
    description              = string
    generate_random_password = bool
    recovery_window_days     = number
  }))
}

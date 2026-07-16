variable "name" {
  description = "Name prefix applied to every resource created by this module (e.g. \"ecp-dev\")."
  type        = string
}

variable "cidr_block" {
  description = "CIDR block for the VPC."
  type        = string
}

variable "azs" {
  description = "Availability zones to spread subnets across. Length determines subnet count."
  type        = list(string)

  validation {
    condition     = length(var.azs) >= 2
    error_message = "At least two availability zones are required for EKS control plane HA."
  }
}

variable "public_subnet_cidrs" {
  description = "CIDR blocks for public subnets, one per AZ, same order as var.azs."
  type        = list(string)
}

variable "private_subnet_cidrs" {
  description = "CIDR blocks for private subnets (EKS nodes/pods live here), one per AZ, same order as var.azs."
  type        = list(string)
}

variable "single_nat_gateway" {
  description = "If true, all private subnets route through one NAT Gateway (cheaper, single AZ blast radius on NAT failure). If false, one NAT Gateway per AZ (HA, recommended for staging/production)."
  type        = bool
  default     = false
}

variable "cluster_name" {
  description = "EKS cluster name this VPC will host. Used for the kubernetes.io/cluster/<name> discovery tag required by the AWS Load Balancer Controller and Cluster Autoscaler."
  type        = string
}

variable "enable_flow_logs" {
  description = "Whether to enable VPC Flow Logs to CloudWatch Logs (recommended for staging/production for network forensics)."
  type        = bool
  default     = true
}

variable "flow_log_retention_days" {
  description = "CloudWatch Logs retention for VPC Flow Logs."
  type        = number
  default     = 30
}

variable "tags" {
  description = "Common tags applied to every resource."
  type        = map(string)
  default     = {}
}

environment         = "prod"
region              = "us-east-1"
cluster_name_prefix = "ecp"
cluster_version     = "1.31"

vpc_cidr             = "10.4.0.0/16"
azs                  = ["us-east-1a", "us-east-1b", "us-east-1c"]
public_subnet_cidrs  = ["10.4.0.0/20", "10.4.16.0/20", "10.4.32.0/20"]
private_subnet_cidrs = ["10.4.128.0/20", "10.4.144.0/20", "10.4.160.0/20"]
single_nat_gateway   = false # one NAT Gateway per AZ — a single NAT is a single point of failure production cannot accept

# No public API endpoint. Deploy jobs run on self-hosted GitLab Runners
# inside this VPC (see docs/pipelines/deployment-pipeline.md). Break-glass
# operator access goes through a bastion / SSM Session Manager, never the
# public internet.
endpoint_public_access = false

node_groups = {
  system = {
    instance_types = ["m5.large"]
    capacity_type  = "ON_DEMAND"
    min_size       = 3
    max_size       = 5
    desired_size   = 3
    disk_size_gb   = 100
    labels         = { role = "system" }
    taints         = []
  }
  app-ondemand = {
    instance_types = ["m5.xlarge"]
    capacity_type  = "ON_DEMAND"
    min_size       = 3
    max_size       = 6
    desired_size   = 3
    disk_size_gb   = 100
    labels         = { role = "app", lifecycle = "on-demand" }
    taints         = []
  }
  app-spot = {
    instance_types = ["m5.xlarge", "m5a.xlarge", "m5n.xlarge"]
    capacity_type  = "SPOT"
    min_size       = 0
    max_size       = 10
    desired_size   = 2
    disk_size_gb   = 100
    labels         = { role = "app", lifecycle = "spot" }
    taints = [{
      key    = "lifecycle"
      value  = "spot"
      effect = "PREFER_NO_SCHEDULE"
    }]
  }
}

secrets = {
  database-credentials = {
    description              = "sample-service Postgres connection string (production)"
    generate_random_password = true
    recovery_window_days     = 30
  }
  third-party-api-key = {
    description              = "Production credential for the external payments API"
    generate_random_password = false
    recovery_window_days     = 30
  }
}

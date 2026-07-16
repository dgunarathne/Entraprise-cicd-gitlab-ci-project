environment         = "dev"
region              = "us-east-1"
cluster_name_prefix = "ecp"
cluster_version     = "1.31"

vpc_cidr               = "10.0.0.0/16"
azs                    = ["us-east-1a", "us-east-1b"]
public_subnet_cidrs    = ["10.0.0.0/20", "10.0.16.0/20"]
private_subnet_cidrs   = ["10.0.128.0/20", "10.0.144.0/20"]
single_nat_gateway     = true
endpoint_public_access = true

node_groups = {
  system = {
    instance_types = ["t3.medium"]
    capacity_type  = "ON_DEMAND"
    min_size       = 1
    max_size       = 2
    desired_size   = 1
    disk_size_gb   = 50
    labels         = { role = "system" }
    taints         = []
  }
  app = {
    instance_types = ["t3.large"]
    capacity_type  = "SPOT"
    min_size       = 1
    max_size       = 3
    desired_size   = 1
    disk_size_gb   = 50
    labels         = { role = "app" }
    taints         = []
  }
}

secrets = {
  database-credentials = {
    description              = "sample-service Postgres connection string (dev)"
    generate_random_password = true
    recovery_window_days     = 0
  }
}

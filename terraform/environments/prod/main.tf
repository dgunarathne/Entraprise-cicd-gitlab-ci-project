locals {
  cluster_name  = "${var.cluster_name_prefix}-${var.environment}"
  ci_deploy_arn = data.terraform_remote_state.global.outputs.ci_deploy_role_arns[var.environment]
}

module "vpc" {
  source = "../../modules/vpc"

  name                 = "ecp-${var.environment}"
  cidr_block           = var.vpc_cidr
  azs                  = var.azs
  public_subnet_cidrs  = var.public_subnet_cidrs
  private_subnet_cidrs = var.private_subnet_cidrs
  single_nat_gateway   = var.single_nat_gateway
  cluster_name         = local.cluster_name
  enable_flow_logs     = true

  tags = {
    Environment = var.environment
  }
}

module "eks" {
  source = "../../modules/eks"

  cluster_name           = local.cluster_name
  cluster_version        = var.cluster_version
  vpc_id                 = module.vpc.vpc_id
  subnet_ids             = module.vpc.private_subnet_ids
  endpoint_public_access = var.endpoint_public_access
  node_groups            = var.node_groups

  # Grants this environment's GitLab CI deploy role (created once, in
  # terraform/global) permission to call the Kubernetes API of exactly this
  # cluster, scoped to this environment's own namespace.
  additional_access_entries = {
    ci_deploy = {
      principal_arn = local.ci_deploy_arn
      policy_arn    = var.ci_deploy_access_policy_arn
      access_scope  = "namespace"
      namespaces    = [var.environment]
    }
    # gitlab/ci/platform-bootstrap.yml's role — installs cluster add-ons
    # (monitoring/, security/opa-gatekeeper/) via helm upgrade --install.
    # Cluster-admin scope is why this is a separate role from ci_deploy
    # above rather than widening that one's namespace-scoped policy.
    platform_admin = {
      principal_arn = data.terraform_remote_state.global.outputs.platform_admin_role_arn
      policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
      access_scope  = "cluster"
      namespaces    = []
    }
  }

  tags = {
    Environment = var.environment
  }
}

module "external_secrets_irsa" {
  source = "../../modules/iam-irsa"

  role_name            = "ecp-${var.environment}-external-secrets"
  oidc_provider_arn    = module.eks.oidc_provider_arn
  oidc_provider_url    = module.eks.oidc_provider_url
  namespace            = var.environment
  service_account_name = "external-secrets"
  inline_policy_json   = data.aws_iam_policy_document.external_secrets_read.json

  tags = {
    Environment = var.environment
  }
}

data "aws_iam_policy_document" "external_secrets_read" {
  statement {
    sid    = "ReadEnvironmentSecrets"
    effect = "Allow"
    actions = [
      "secretsmanager:GetSecretValue",
      "secretsmanager:DescribeSecret",
    ]
    resources = [for k, arn in module.secrets_manager.secret_arns : arn]
  }
}

module "secrets_manager" {
  source = "../../modules/secrets-manager"

  environment           = var.environment
  secrets               = var.secrets
  reader_principal_arns = [module.external_secrets_irsa.role_arn]

  tags = {
    Environment = var.environment
  }
}

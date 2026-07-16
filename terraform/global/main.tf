data "aws_caller_identity" "current" {}

# ------------------------------------------------------------------------------
# GitLab OIDC federation — lets GitLab CI/CD jobs assume AWS IAM roles using a
# short-lived ID token instead of long-lived AWS access keys. Each job
# requests a token via:
#
#   id_tokens:
#     AWS_ID_TOKEN:
#       aud: https://gitlab.com
#
# and then exchanges it with `aws sts assume-role-with-web-identity`. See
# gitlab/templates/deploy-base.yml (delivered with the gitlab/ folder) for
# the reusable job template that does this.
# ------------------------------------------------------------------------------

data "tls_certificate" "gitlab" {
  url = "https://gitlab.com"
}

resource "aws_iam_openid_connect_provider" "gitlab" {
  url             = "https://gitlab.com"
  client_id_list  = [var.gitlab_oidc_audience]
  thumbprint_list = [data.tls_certificate.gitlab.certificates[0].sha1_fingerprint]

  tags = {
    Platform = "enterprise-cicd-platform"
  }
}

# ------------------------------------------------------------------------------
# Per-environment CI/CD deploy roles. Each is trusted only by jobs whose
# GitLab-issued ID token both (a) comes from this exact project and (b) is
# running against this exact GitLab environment — so a job deploying to
# "qa" can never assume the "production" role, independent of any pipeline
# YAML rule mistakes.
# ------------------------------------------------------------------------------

data "aws_iam_policy_document" "ci_deploy_trust" {
  for_each = toset(var.environments)

  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.gitlab.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "gitlab.com:aud"
      values   = [var.gitlab_oidc_audience]
    }

    condition {
      test     = "StringLike"
      variable = "gitlab.com:sub"
      values   = ["project_path:${var.gitlab_project_path}:*"]
    }

    condition {
      test     = "StringEquals"
      variable = "gitlab.com:environment"
      values   = [each.value]
    }
  }
}

resource "aws_iam_role" "ci_deploy" {
  for_each = toset(var.environments)

  name                 = "ecp-ci-deploy-${each.value}"
  assume_role_policy   = data.aws_iam_policy_document.ci_deploy_trust[each.value].json
  max_session_duration = 3600

  tags = {
    Platform    = "enterprise-cicd-platform"
    Environment = each.value
  }
}

# eks:DescribeCluster/ListClusters against a *predictable* cluster ARN built
# from the naming convention environments/<env> uses — this stack is applied
# before any environment exists, so it cannot read a real cluster ARN from
# environment state (and deliberately doesn't try to; see terraform/README.md
# for why global never depends on environments/*).
data "aws_iam_policy_document" "ci_deploy_permissions" {
  for_each = toset(var.environments)

  statement {
    sid    = "DescribeAndAuthenticateToCluster"
    effect = "Allow"
    actions = [
      "eks:DescribeCluster",
      "eks:ListClusters",
    ]
    resources = [
      "arn:aws:eks:${var.region}:${data.aws_caller_identity.current.account_id}:cluster/${var.cluster_name_prefix}-${each.value}"
    ]
  }

  statement {
    sid       = "EcrAuth"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"] # GetAuthorizationToken is not resource-scopable; push/pull itself is restricted per-repository below and by modules/ecr's repository policy.
  }
}

resource "aws_iam_role_policy" "ci_deploy_permissions" {
  for_each = toset(var.environments)

  name   = "ecp-ci-deploy-${each.value}-permissions"
  role   = aws_iam_role.ci_deploy[each.value].id
  policy = data.aws_iam_policy_document.ci_deploy_permissions[each.value].json
}

# ------------------------------------------------------------------------------
# Platform-admin CI role — used only by gitlab/ci/platform-bootstrap.yml to
# install cluster add-ons (ingress-nginx, cert-manager, kube-prometheus-stack,
# Loki/Promtail, Tempo, the OTel Collector, Vault, External Secrets
# Operator, OPA Gatekeeper) via `helm upgrade --install`. Deliberately a
# single role distinct from every per-environment ecp-ci-deploy-<env> role
# above: those are namespace-scoped (AmazonEKSEditPolicy on one namespace)
# and cannot create CRDs, ClusterRoles, or other cluster-admin operators —
# installing an add-on genuinely needs broader access, so it's isolated to
# its own role rather than widening every deploy role's scope.
# ------------------------------------------------------------------------------

data "aws_iam_policy_document" "platform_admin_trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRoleWithWebIdentity"]

    principals {
      type        = "Federated"
      identifiers = [aws_iam_openid_connect_provider.gitlab.arn]
    }

    condition {
      test     = "StringEquals"
      variable = "gitlab.com:aud"
      values   = [var.gitlab_oidc_audience]
    }

    condition {
      test     = "StringLike"
      variable = "gitlab.com:sub"
      values   = ["project_path:${var.gitlab_project_path}:*"]
    }

    condition {
      test     = "StringEquals"
      variable = "gitlab.com:environment"
      values   = [for env in var.environments : "platform-${env}"]
    }
  }
}

resource "aws_iam_role" "platform_admin" {
  name                 = "ecp-platform-admin"
  assume_role_policy   = data.aws_iam_policy_document.platform_admin_trust.json
  max_session_duration = 3600

  tags = {
    Platform = "enterprise-cicd-platform"
  }
}

data "aws_iam_policy_document" "platform_admin_permissions" {
  statement {
    sid    = "DescribeAnyCluster"
    effect = "Allow"
    actions = [
      "eks:DescribeCluster",
      "eks:ListClusters",
    ]
    resources = [
      for env in var.environments :
      "arn:aws:eks:${var.region}:${data.aws_caller_identity.current.account_id}:cluster/${var.cluster_name_prefix}-${env}"
    ]
  }

  statement {
    sid       = "EcrAuth"
    effect    = "Allow"
    actions   = ["ecr:GetAuthorizationToken"]
    resources = ["*"]
  }
}

resource "aws_iam_role_policy" "platform_admin_permissions" {
  name   = "ecp-platform-admin-permissions"
  role   = aws_iam_role.platform_admin.id
  policy = data.aws_iam_policy_document.platform_admin_permissions.json
}

# ------------------------------------------------------------------------------
# Shared ECR repositories
# ------------------------------------------------------------------------------

module "ecr" {
  source = "../modules/ecr"

  repository_names = var.repository_names

  # Push is restricted to the CI deploy roles this stack just created.
  push_principal_arns = [for env in var.environments : aws_iam_role.ci_deploy[env].arn]

  # Pull is IAM-gated rather than resource-gated: EKS node roles (created per
  # environment, in a stack this one never reads from — see above) already
  # carry AmazonEC2ContainerRegistryReadOnly. Trusting the account root here
  # and relying on that identity-based policy avoids a circular dependency
  # between terraform/global and terraform/environments/*.
  pull_principal_arns = ["arn:aws:iam::${data.aws_caller_identity.current.account_id}:root"]

  tags = {
    Platform = "enterprise-cicd-platform"
  }
}

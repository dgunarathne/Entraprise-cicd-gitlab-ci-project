locals {
  base_tags = merge(var.tags, { "Module" = "secrets-manager", Environment = var.environment })
}

resource "aws_secretsmanager_secret" "this" {
  for_each = var.secrets

  name                    = "enterprise-cicd-platform/${var.environment}/${each.key}"
  description             = each.value.description
  kms_key_id              = var.kms_key_arn
  recovery_window_in_days = each.value.recovery_window_days

  tags = merge(local.base_tags, { Name = each.key })
}

# Terraform provisions the secret container and, where requested, an initial
# random value. The *real* value (e.g. an RDS-issued password after a
# rotation) is written by the owning system, not by Terraform — re-applying
# this module never clobbers a rotated secret because ignore_changes covers
# secret_string.
resource "random_password" "this" {
  for_each = { for k, v in var.secrets : k => v if v.generate_random_password }

  length           = 32
  special          = true
  override_special = "!#$%&*()-_=+[]{}<>:?"
}

resource "aws_secretsmanager_secret_version" "generated" {
  for_each = { for k, v in var.secrets : k => v if v.generate_random_password }

  secret_id     = aws_secretsmanager_secret.this[each.key].id
  secret_string = random_password.this[each.key].result

  lifecycle {
    ignore_changes = [secret_string]
  }
}

data "aws_iam_policy_document" "read_access" {
  statement {
    sid    = "AllowReadEnvironmentSecrets"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = var.reader_principal_arns
    }

    actions = [
      "secretsmanager:GetSecretValue",
      "secretsmanager:DescribeSecret",
    ]

    resources = [for s in aws_secretsmanager_secret.this : s.arn]
  }
}

resource "aws_secretsmanager_secret_policy" "this" {
  for_each = aws_secretsmanager_secret.this

  secret_arn = each.value.arn
  policy     = data.aws_iam_policy_document.read_access.json
}

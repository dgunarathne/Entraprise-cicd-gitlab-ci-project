locals {
  base_tags = merge(var.tags, { "Module" = "ecr" })
}

resource "aws_kms_key" "ecr" {
  count = var.kms_key_arn == null ? 1 : 0

  description             = "ECR image layer encryption"
  deletion_window_in_days = 30
  enable_key_rotation     = true

  tags = local.base_tags
}

locals {
  kms_key_arn = var.kms_key_arn != null ? var.kms_key_arn : aws_kms_key.ecr[0].arn
}

resource "aws_ecr_repository" "this" {
  for_each = toset(var.repository_names)

  name                 = each.value
  image_tag_mutability = var.image_tag_mutability

  image_scanning_configuration {
    scan_on_push = var.scan_on_push
  }

  encryption_configuration {
    encryption_type = "KMS"
    kms_key         = local.kms_key_arn
  }

  tags = merge(local.base_tags, { Name = each.value })
}

# Lifecycle policy: expire untagged images quickly (they're build failures or
# superseded intermediate layers); keep a bounded number of tagged images per
# environment prefix so the registry doesn't grow unbounded, while never
# expiring `v*` release tags (those are the audit trail for what shipped to
# Production).
resource "aws_ecr_lifecycle_policy" "this" {
  for_each = aws_ecr_repository.this

  repository = each.value.name

  policy = jsonencode({
    rules = [
      {
        rulePriority = 1
        description  = "Expire untagged images"
        selection = {
          tagStatus   = "untagged"
          countType   = "sinceImagePushed"
          countUnit   = "days"
          countNumber = var.untagged_image_expiry_days
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 2
        description  = "Keep last N dev-tagged images"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["develop-"]
          countType     = "imageCountMoreThan"
          countNumber   = var.tagged_image_keep_count
        }
        action = { type = "expire" }
      },
      {
        rulePriority = 3
        description  = "Keep last N feature/bugfix-tagged images"
        selection = {
          tagStatus     = "tagged"
          tagPrefixList = ["feature-", "bugfix-"]
          countType     = "imageCountMoreThan"
          countNumber   = 10
        }
        action = { type = "expire" }
      },
    ]
  })
}

data "aws_iam_policy_document" "repo_policy" {
  statement {
    sid    = "AllowPush"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = var.push_principal_arns
    }

    actions = [
      "ecr:PutImage",
      "ecr:InitiateLayerUpload",
      "ecr:UploadLayerPart",
      "ecr:CompleteLayerUpload",
      "ecr:BatchCheckLayerAvailability",
      "ecr:GetDownloadUrlForLayer",
      "ecr:BatchGetImage",
    ]
  }

  statement {
    sid    = "AllowPull"
    effect = "Allow"

    principals {
      type        = "AWS"
      identifiers = distinct(concat(var.pull_principal_arns, var.push_principal_arns))
    }

    actions = [
      "ecr:GetDownloadUrlForLayer",
      "ecr:BatchGetImage",
      "ecr:BatchCheckLayerAvailability",
    ]
  }
}

resource "aws_ecr_repository_policy" "this" {
  for_each = aws_ecr_repository.this

  repository = each.value.name
  policy     = data.aws_iam_policy_document.repo_policy.json
}

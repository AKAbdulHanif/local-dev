# ================================================================
# AWS Secrets Manager Secrets
# ================================================================

# PostgreSQL password
resource "random_password" "postgresql" {
  length  = 32
  special = true
}

resource "aws_secretsmanager_secret" "postgresql" {
  name = "${local.name}-postgresql-password"
  recovery_window_in_days = 0  # Immediate deletion
  force_overwrite_replica_secret = true
  
  tags = merge(
    local.common_tags,
    {
      Name = "${local.name}-postgresql-password"
    }
  )
}

resource "aws_secretsmanager_secret_version" "postgresql" {
  secret_id     = aws_secretsmanager_secret.postgresql.id
  secret_string = random_password.postgresql.result
}

# CCF Application secrets
resource "aws_secretsmanager_secret" "ccf_jwt_secret" {
  name = "${local.name}-jwt-secret"
  recovery_window_in_days = 0  # Immediate deletion
  force_overwrite_replica_secret = true
  
  tags = merge(
    local.common_tags,
    {
      Name = "${local.name}-jwt-secret"
    }
  )
}

resource "aws_secretsmanager_secret_version" "ccf_jwt_secret" {
  secret_id = aws_secretsmanager_secret.ccf_jwt_secret.id
  secret_string = jsonencode({
    JWT_SECRET = random_password.jwt_secret.result
  })
}

resource "random_password" "jwt_secret" {
  length  = 64
  special = false # JWT secrets typically don't need special chars
}

# API Keys and other sensitive config
resource "aws_secretsmanager_secret" "ccf_api_config" {
  name = "${local.name}-api-config"
  recovery_window_in_days = 0  # Immediate deletion
  force_overwrite_replica_secret = true
  
  tags = merge(
    local.common_tags,
    {
      Name = "${local.name}-api-config"
    }
  )
}

resource "aws_secretsmanager_secret_version" "ccf_api_config" {
  secret_id = aws_secretsmanager_secret.ccf_api_config.id
  secret_string = jsonencode({
    ENCRYPTION_KEY = random_password.encryption_key.result
    API_KEY        = random_password.api_key.result
    WEBHOOK_SECRET = random_password.webhook_secret.result
  })
}

resource "random_password" "encryption_key" {
  length  = 32
  special = true
}

resource "random_password" "api_key" {
  length  = 48
  special = false
}

resource "random_password" "webhook_secret" {
  length  = 32
  special = false
}

# ================================================================
# IAM Role for External Secrets Operator
# ================================================================

module "external_secrets_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.0"

  role_name = "${local.name}-external-secrets"

  role_policy_arns = {
    policy = aws_iam_policy.external_secrets.arn
  }

  oidc_providers = {
    eks = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["external-secrets:external-secrets", "ccf:external-secrets-sa"]
    }
  }
  
  tags = local.common_tags
}

resource "aws_iam_policy" "external_secrets" {
  name        = "${local.name}-external-secrets"
  description = "IAM policy for External Secrets Operator"
  
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "secretsmanager:GetResourcePolicy",
          "secretsmanager:GetSecretValue",
          "secretsmanager:DescribeSecret",
          "secretsmanager:ListSecretVersionIds"
        ]
        Resource = [
          aws_secretsmanager_secret.postgresql.arn,
          aws_secretsmanager_secret.ccf_jwt_secret.arn,
          aws_secretsmanager_secret.ccf_api_config.arn
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "kms:Decrypt",
          "kms:DescribeKey"
        ]
        Resource = "*"
      }
    ]
  })
}

# ================================================================
# External Secrets Operator Installation
# ================================================================

resource "helm_release" "external_secrets" {
  name       = "external-secrets"
  repository = "https://charts.external-secrets.io"
  chart      = "external-secrets"
  version    = "0.9.11"
  namespace  = "external-secrets"
  
  create_namespace = true
  
  set {
    name  = "serviceAccount.create"
    value = "true"
  }
  
  set {
    name  = "serviceAccount.name"
    value = "external-secrets"
  }
  
  set {
    name  = "serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn"
    value = module.external_secrets_irsa.iam_role_arn
  }
  
  depends_on = [
    module.eks
  ]
}

# ================================================================
# Outputs for Reference
# ================================================================

output "secrets_manager_arns" {
  description = "ARNs of created secrets in AWS Secrets Manager"
  value = {
    postgresql = aws_secretsmanager_secret.postgresql.arn
    jwt_secret = aws_secretsmanager_secret.ccf_jwt_secret.arn
    api_config = aws_secretsmanager_secret.ccf_api_config.arn
  }
  sensitive = true
}
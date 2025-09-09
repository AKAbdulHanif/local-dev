# External DNS for automatic Route53 DNS management
# This will automatically create/update DNS records based on Ingress annotations

module "external_dns_irsa" {
  source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
  version = "~> 5.0"

  role_name = "${local.name}-external-dns"

  attach_external_dns_policy    = true
  external_dns_hosted_zone_arns = ["arn:aws:route53:::hostedzone/${data.aws_route53_zone.main.zone_id}"]

  oidc_providers = {
    eks = {
      provider_arn               = module.eks.oidc_provider_arn
      namespace_service_accounts = ["kube-system:external-dns"]
    }
  }
}

resource "helm_release" "external_dns" {
  name       = "external-dns"
  namespace  = "kube-system"
  repository = "https://kubernetes-sigs.github.io/external-dns"
  chart      = "external-dns"
  version    = "1.14.3"

  set {
    name  = "serviceAccount.create"
    value = "true"
  }

  set {
    name  = "serviceAccount.name"
    value = "external-dns"
  }

  set {
    name  = "serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn"
    value = module.external_dns_irsa.iam_role_arn
  }

  set {
    name  = "provider"
    value = "aws"
  }

  set {
    name  = "sources[0]"
    value = "ingress"
  }

  set {
    name  = "sources[1]"
    value = "service"
  }

  set {
    name  = "domainFilters[0]"
    value = var.domain_name
  }

  set {
    name  = "policy"
    value = "sync" # sync will create and delete records as needed
  }

  set {
    name  = "txtOwnerId"
    value = local.name
  }

  set {
    name  = "interval"
    value = "30s"
  }

  set {
    name  = "logLevel"
    value = "info"
  }

  depends_on = [
    module.eks,
    module.external_dns_irsa
  ]
}

output "external_dns_role_arn" {
  value = module.external_dns_irsa.iam_role_arn
}

output "external_dns_status" {
  value = "External DNS will automatically manage Route53 records for ingresses with external-dns annotations"
}
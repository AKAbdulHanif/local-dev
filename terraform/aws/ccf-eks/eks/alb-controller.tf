# AWS Load Balancer Controller configuration
# NOTE: Requires IAM permissions to create policies and attach roles
# Currently commented out due to IAM permission limitations
# To enable:
# 1. Ensure AWS profile has iam:CreatePolicy and iam:AttachRolePolicy permissions
# 2. Uncomment the module and resource below
# 3. Run terraform apply

# module "lb_controller_irsa" {
#   source  = "terraform-aws-modules/iam/aws//modules/iam-role-for-service-accounts-eks"
#   version = "~> 5.0"
#
#   role_name = "${local.name}-alb-controller"
#   attach_load_balancer_controller_policy = true
#
#   oidc_providers = {
#     main = {
#       provider_arn               = aws_iam_openid_connect_provider.eks.arn
#       namespace_service_accounts = ["kube-system:aws-load-balancer-controller"]
#     }
#   }
#
#   tags = local.common_tags
# }

# resource "helm_release" "aws_load_balancer_controller" {
#   name       = "aws-load-balancer-controller"
#   repository = "https://aws.github.io/eks-charts"
#   chart      = "aws-load-balancer-controller"
#   namespace  = "kube-system"
#   version    = "1.8.1"
#
#   set {
#     name  = "clusterName"
#     value = aws_eks_cluster.main.name
#   }
#
#   set {
#     name  = "serviceAccount.create"
#     value = "true"
#   }
#
#   set {
#     name  = "serviceAccount.name"
#     value = "aws-load-balancer-controller"
#   }
#
#   set {
#     name  = "serviceAccount.annotations.eks\\.amazonaws\\.com/role-arn"
#     value = module.lb_controller_irsa.iam_role_arn
#   }
#
#   set {
#     name  = "region"
#     value = var.region
#   }
#
#   set {
#     name  = "vpcId"
#     value = var.vpc_id
#   }
#
#   depends_on = [
#     aws_eks_cluster.main,
#     aws_eks_node_group.main,
#     aws_eks_addon.vpc_cni,
#     aws_eks_addon.core_dns,
#     aws_eks_addon.kube_proxy
#   ]
# }
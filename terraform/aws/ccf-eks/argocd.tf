# ArgoCD namespace
resource "kubernetes_namespace" "argocd" {
  metadata {
    name = "argocd"
  }

  depends_on = [module.eks]
}

# ArgoCD Helm release
resource "helm_release" "argocd" {
  name       = "argocd"
  repository = "https://argoproj.github.io/argo-helm"
  chart      = "argo-cd"
  namespace  = kubernetes_namespace.argocd.metadata[0].name
  version    = "7.3.3"

  values = [
    <<EOF
server:
  service:
    type: LoadBalancer
    annotations:
      service.beta.kubernetes.io/aws-load-balancer-type: "nlb"
      service.beta.kubernetes.io/aws-load-balancer-backend-protocol: tcp
      service.beta.kubernetes.io/aws-load-balancer-cross-zone-load-balancing-enabled: "true"
  
  ingress:
    enabled: true
    controller: aws
    ingressClassName: alb
    annotations:
      alb.ingress.kubernetes.io/scheme: internet-facing
      alb.ingress.kubernetes.io/target-type: ip
      alb.ingress.kubernetes.io/backend-protocol: HTTPS
      alb.ingress.kubernetes.io/healthcheck-protocol: HTTPS
      alb.ingress.kubernetes.io/listen-ports: '[{"HTTP": 80}, {"HTTPS": 443}]'
      alb.ingress.kubernetes.io/ssl-redirect: '443'
      alb.ingress.kubernetes.io/certificate-arn: "${aws_acm_certificate_validation.main.certificate_arn}"
    hosts:
      - argocd.${var.domain_name}
    paths:
      - /
    pathType: Prefix
    extraPaths: []
    tls:
      - hosts:
        - argocd.${var.domain_name}

configs:
  params:
    server.insecure: true
  
  cm:
    url: "https://argocd.${var.domain_name}"
    admin.enabled: "true"
    application.instanceLabelKey: argocd.argoproj.io/instance
    
  secret:
    createSecret: true

redis:
  enabled: true

notifications:
  enabled: false

applicationSet:
  enabled: true

dex:
  enabled: false

global:
  logging:
    level: info
EOF
  ]

  depends_on = [
    module.eks
  ]
}

# ArgoCD IngressClass
# NOTE: The ALB ingress class is auto-created by the AWS Load Balancer Controller
# We don't need to create it in Terraform
# resource "kubernetes_ingress_class_v1" "alb" {
#   metadata {
#     name = "alb"
#   }
#   spec {
#     controller = "ingress.k8s.aws/alb"  # Correct controller for AWS ALB
#   }
#
#   depends_on = [
#     module.eks
#   ]
# }
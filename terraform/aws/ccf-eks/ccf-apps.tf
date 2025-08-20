# CCF namespace
resource "kubernetes_namespace" "ccf" {
  metadata {
    name = "ccf"
  }

  depends_on = [module.eks]
}

# PostgreSQL Helm release (in-cluster)
resource "helm_release" "postgresql" {
  name       = "ccf-postgresql"
  repository = "https://charts.bitnami.com/bitnami"
  chart      = "postgresql"
  namespace  = kubernetes_namespace.ccf.metadata[0].name
  version    = "15.5.20"

  values = [
    <<EOF
auth:
  database: ccf
  username: ccf
  password: ${var.postgres_password}
  postgresPassword: ${var.postgres_admin_password}

primary:
  persistence:
    enabled: true
    size: 10Gi
    storageClass: gp3
  
  resources:
    requests:
      memory: 256Mi
      cpu: 250m
    limits:
      memory: 512Mi
      cpu: 500m

metrics:
  enabled: true
  serviceMonitor:
    enabled: false
EOF
  ]

  depends_on = [
    module.eks,
    kubernetes_storage_class.gp3
  ]
}

# CCF API Helm release
resource "helm_release" "ccf_api" {
  name       = "ccf-api"
  repository = "https://raw.githubusercontent.com/your-org/ccf-charts/main"
  chart      = "ccf-api"
  namespace  = kubernetes_namespace.ccf.metadata[0].name
  version    = "1.0.0"
  
  values = [
    <<EOF
replicaCount: 2

image:
  repository: your-registry/ccf-api
  tag: latest
  pullPolicy: Always

service:
  type: ClusterIP
  port: 8080

ingress:
  enabled: true
  className: alb
  annotations:
    alb.ingress.kubernetes.io/scheme: internet-facing
    alb.ingress.kubernetes.io/target-type: ip
    alb.ingress.kubernetes.io/healthcheck-path: /health
    alb.ingress.kubernetes.io/listen-ports: '[{"HTTP": 80}, {"HTTPS": 443}]'
    alb.ingress.kubernetes.io/ssl-redirect: '443'
    alb.ingress.kubernetes.io/certificate-arn: "${aws_acm_certificate_validation.main.certificate_arn}"
  hosts:
    - host: api.${var.domain_name}
      paths:
        - path: /
          pathType: Prefix

env:
  - name: DATABASE_HOST
    value: ccf-postgresql
  - name: DATABASE_PORT
    value: "5432"
  - name: DATABASE_NAME
    value: ccf
  - name: DATABASE_USER
    value: ccf
  - name: DATABASE_PASSWORD
    valueFrom:
      secretKeyRef:
        name: ccf-postgresql
        key: password

resources:
  requests:
    memory: 256Mi
    cpu: 100m
  limits:
    memory: 512Mi
    cpu: 500m

autoscaling:
  enabled: true
  minReplicas: 2
  maxReplicas: 10
  targetCPUUtilizationPercentage: 70
EOF
  ]

  depends_on = [
    helm_release.postgresql,
    module.eks
  ]
}

# CCF UI Helm release
resource "helm_release" "ccf_ui" {
  name       = "ccf-ui"
  repository = "https://raw.githubusercontent.com/your-org/ccf-charts/main"
  chart      = "ccf-ui"
  namespace  = kubernetes_namespace.ccf.metadata[0].name
  version    = "1.0.0"
  
  values = [
    <<EOF
replicaCount: 2

image:
  repository: your-registry/ccf-ui
  tag: latest
  pullPolicy: Always

service:
  type: ClusterIP
  port: 80

ingress:
  enabled: true
  className: alb
  annotations:
    alb.ingress.kubernetes.io/scheme: internet-facing
    alb.ingress.kubernetes.io/target-type: ip
    alb.ingress.kubernetes.io/healthcheck-path: /
    alb.ingress.kubernetes.io/listen-ports: '[{"HTTP": 80}, {"HTTPS": 443}]'
    alb.ingress.kubernetes.io/ssl-redirect: '443'
    alb.ingress.kubernetes.io/certificate-arn: "${aws_acm_certificate_validation.main.certificate_arn}"
  hosts:
    - host: ${var.domain_name}
      paths:
        - path: /
          pathType: Prefix

env:
  - name: API_URL
    value: "https://api.${var.domain_name}"

resources:
  requests:
    memory: 128Mi
    cpu: 50m
  limits:
    memory: 256Mi
    cpu: 200m

autoscaling:
  enabled: true
  minReplicas: 2
  maxReplicas: 5
  targetCPUUtilizationPercentage: 70
EOF
  ]

  depends_on = [
    helm_release.ccf_api
  ]
}
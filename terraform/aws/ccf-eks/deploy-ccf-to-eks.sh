#!/bin/bash
set -e

echo "🚀 CCF EKS Deployment Script"
echo "============================"
echo ""

# Set AWS Region (can be overridden by environment variable)
AWS_REGION=${AWS_REGION:-eu-west-1}
export AWS_REGION

# Check AWS credentials
if [ -z "$AWS_PROFILE" ]; then
    echo "Using default AWS profile"
else
    echo "Using AWS profile: $AWS_PROFILE"
fi

echo "AWS Region: $AWS_REGION"
echo ""

# Step 1: Deploy infrastructure with Terraform (phased approach)
echo "Step 1: Deploying EKS infrastructure with Terraform..."
echo "------------------------------------------------------"

# Check for secrets that might be scheduled for deletion
echo "Checking for existing secrets scheduled for deletion..."
for secret in ccf-dev-postgresql-password ccf-dev-jwt-secret ccf-dev-api-config; do
    if aws secretsmanager describe-secret --secret-id "$secret" --region "$AWS_REGION" 2>/dev/null | grep -q "DeletionDate"; then
        echo "⚠️  Warning: Secret '$secret' is scheduled for deletion."
        echo "   Please run: aws secretsmanager delete-secret --secret-id $secret --force-delete-without-recovery --region $AWS_REGION"
    fi
done
echo ""

terraform init

# Phase 1: Deploy core infrastructure (VPC, EKS, Secrets, ACM)
echo ""
echo "Phase 1: Deploying core infrastructure (VPC, EKS cluster, Secrets)..."
echo "This will take about 15-20 minutes..."
terraform apply -target=module.networking \
                -target=module.eks \
                -target=random_password.postgresql \
                -target=random_password.jwt_secret \
                -target=random_password.api_key \
                -target=random_password.encryption_key \
                -target=random_password.webhook_secret \
                -target=aws_secretsmanager_secret.postgresql \
                -target=aws_secretsmanager_secret.ccf_jwt_secret \
                -target=aws_secretsmanager_secret.ccf_api_config \
                -target=aws_secretsmanager_secret_version.postgresql \
                -target=aws_secretsmanager_secret_version.ccf_jwt_secret \
                -target=aws_secretsmanager_secret_version.ccf_api_config \
                -target=aws_iam_policy.external_secrets \
                -target=module.external_secrets_irsa \
                -target=module.external_dns_irsa \
                -target=aws_acm_certificate.main \
                -target=aws_route53_record.cert_validation \
                -target=aws_acm_certificate_validation.main \
                -auto-approve

# Wait for cluster to be ready
echo ""
echo "Waiting for EKS cluster to be ready..."
sleep 10

# Phase 2: Deploy Kubernetes namespaces, storage, and base resources
echo ""
echo "Phase 2: Deploying Kubernetes base resources..."
terraform apply -target=kubernetes_namespace.argocd \
                -target=kubernetes_namespace.ccf \
                -target=kubernetes_storage_class.gp3 \
                -auto-approve

# Phase 3: Deploy Helm charts (ArgoCD, External Secrets, External DNS)
echo ""
echo "Phase 3: Installing ArgoCD and supporting services..."
terraform apply -target=helm_release.argocd \
                -target=helm_release.external_secrets \
                -target=helm_release.external_dns \
                -auto-approve

# Wait for ArgoCD to be ready
echo ""
echo "Waiting for ArgoCD to be ready..."
kubectl wait --for=condition=ready pod -l app.kubernetes.io/name=argocd-server -n argocd --timeout=300s || true

# Phase 4: Deploy ArgoCD Applications and remaining resources
echo ""
echo "Phase 4: Deploying ArgoCD applications..."
terraform apply -auto-approve

# Step 2: Configure kubectl
echo ""
echo "Step 2: Configuring kubectl..."
echo "-------------------------------"
aws eks update-kubeconfig --region $AWS_REGION --name ccf-dev

# Verify connection
kubectl get nodes

# Step 3: Create storage class for EBS volumes
echo ""
echo "Step 3: Creating GP3 storage class..."
echo "-------------------------------------"
cat <<EOF | kubectl apply -f -
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: gp3
  annotations:
    storageclass.kubernetes.io/is-default-class: "true"
provisioner: ebs.csi.aws.com
parameters:
  type: gp3
  fsType: ext4
volumeBindingMode: WaitForFirstConsumer
EOF

# Step 4: Install AWS Load Balancer Controller
echo ""
echo "Step 4: Installing AWS Load Balancer Controller..."
echo "---------------------------------------------------"
bash alb/install-alb-controller.sh

# Step 5: Deploy ArgoCD Applications
echo ""
echo "Step 5: Deploying ArgoCD Applications..."
echo "----------------------------------------"
chmod +x argocd/deploy-argocd-apps.sh
bash argocd/deploy-argocd-apps.sh

# Step 6: Create namespaces for applications
echo ""
echo "Step 6: Creating application namespaces..."
echo "------------------------------------------"
kubectl create namespace ccf --dry-run=client -o yaml | kubectl apply -f -

# Step 7: Deploy CCF applications
echo ""
echo "Step 7: Deploying CCF applications..."
echo "--------------------------------------"
echo "Note: Update the image repositories in helm-values files first!"
echo ""

# Check if helm charts exist locally
if [ -d "../../../ccf-api/charts" ]; then
    echo "Deploying CCF API..."
    helm upgrade --install ccf-api ../../../ccf-api/charts/ccf-api \
        -f helm-values/ccf-api-values-eks.yaml \
        -n ccf --create-namespace
fi

if [ -d "../../../ccf-ui/charts" ]; then
    echo "Deploying CCF UI..."
    helm upgrade --install ccf-ui ../../../ccf-ui/charts/ccf-ui \
        -f helm-values/ccf-ui-values-eks.yaml \
        -n ccf --create-namespace
fi

# Step 8: Display deployment information
echo ""
echo "========================================"
echo "✅ CCF EKS Deployment Complete!"
echo "========================================"
echo ""
echo "Cluster Information:"
echo "-------------------"
kubectl cluster-info

echo ""
echo "Node Information:"
echo "-----------------"
kubectl get nodes

echo ""
echo "Deployed Applications:"
echo "---------------------"
kubectl get all -n ccf

echo ""
echo "Load Balancers:"
echo "---------------"
kubectl get ingress -A

echo ""
echo "ArgoCD Access Information:"
echo "--------------------------"
echo "To get ArgoCD URL:"
echo "kubectl get svc -n argocd argocd-server -o jsonpath='https://{.status.loadBalancer.ingress[0].hostname}'"
echo ""
echo "To get ArgoCD password:"
echo "kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath=\"{.data.password}\" | base64 -d"

echo ""
echo "🎉 Deployment complete! Don't forget to:"
echo "1. Update Route53 DNS records to point to the ALB"
echo "2. Configure ACM certificates for HTTPS"
echo "3. Update the Helm values with your container registry"
echo "4. Configure secrets properly (use AWS Secrets Manager)"
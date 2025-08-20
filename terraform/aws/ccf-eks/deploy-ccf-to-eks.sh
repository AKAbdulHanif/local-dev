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

# Step 1: Deploy infrastructure with Terraform
echo "Step 1: Deploying EKS infrastructure with Terraform..."
echo "------------------------------------------------------"
terraform init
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

# Step 5: Install ArgoCD
echo ""
echo "Step 5: Installing ArgoCD..."
echo "----------------------------"
bash argocd/install-argocd.sh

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
echo "To get ArgoCD password:"
echo "kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath=\"{.data.password}\" | base64 -d"

echo ""
echo "🎉 Deployment complete! Don't forget to:"
echo "1. Update Route53 DNS records to point to the ALB"
echo "2. Configure ACM certificates for HTTPS"
echo "3. Update the Helm values with your container registry"
echo "4. Configure secrets properly (use AWS Secrets Manager)"
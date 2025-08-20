#!/bin/bash
set -e

echo "📦 Installing AWS Load Balancer Controller"
echo "=========================================="

CLUSTER_NAME="ccf-dev"
REGION="eu-west-1"
ACCOUNT_ID="448923944987"

# Install cert-manager (required for ALB controller)
echo "Installing cert-manager..."
kubectl apply \
    --validate=false \
    -f https://github.com/jetstack/cert-manager/releases/download/v1.13.1/cert-manager.yaml

# Wait for cert-manager to be ready
echo "Waiting for cert-manager..."
kubectl wait --for=condition=Ready pods --all -n cert-manager --timeout=300s

# Download IAM policy
echo "Downloading IAM policy..."
curl -o iam_policy.json https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/v2.6.2/docs/install/iam_policy.json

# Note: IAM role for service account should already be created by Terraform
# If not, you'll need to create it manually or with AWS CLI

# Install AWS Load Balancer Controller
echo "Installing AWS Load Balancer Controller..."
helm repo add eks https://aws.github.io/eks-charts
helm repo update

# Install the controller
helm install aws-load-balancer-controller eks/aws-load-balancer-controller \
  -n kube-system \
  --set clusterName=$CLUSTER_NAME \
  --set serviceAccount.create=true \
  --set serviceAccount.name=aws-load-balancer-controller \
  --set region=$REGION \
  --set vpcId=$(aws ec2 describe-vpcs --filters "Name=tag:Name,Values=ccf-dev-vpc" --query "Vpcs[0].VpcId" --output text --region $REGION)

# Wait for controller to be ready
echo "Waiting for AWS Load Balancer Controller..."
kubectl wait --for=condition=Ready pods -l app.kubernetes.io/name=aws-load-balancer-controller -n kube-system --timeout=300s

echo ""
echo "✅ AWS Load Balancer Controller installed successfully!"
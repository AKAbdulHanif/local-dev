#!/bin/bash
set -e

echo "📦 Installing AWS Load Balancer Controller"
echo "=========================================="

CLUSTER_NAME="ccf-dev"
REGION="eu-west-1"
ACCOUNT_ID="448923944987"

# Check if cert-manager is already installed
if kubectl get namespace cert-manager &>/dev/null; then
    echo "✓ cert-manager namespace already exists, checking if it's running..."
    if kubectl get deployment -n cert-manager cert-manager &>/dev/null; then
        echo "✓ cert-manager is already installed and running"
    else
        echo "cert-manager namespace exists but deployment not found, reinstalling..."
        kubectl apply \
            --validate=false \
            -f https://github.com/jetstack/cert-manager/releases/download/v1.13.1/cert-manager.yaml
        echo "Waiting for cert-manager..."
        kubectl wait --for=condition=Ready pods --all -n cert-manager --timeout=300s
    fi
else
    # Install cert-manager (required for ALB controller)
    echo "Installing cert-manager..."
    kubectl apply \
        --validate=false \
        -f https://github.com/jetstack/cert-manager/releases/download/v1.13.1/cert-manager.yaml
    
    # Wait for cert-manager to be ready
    echo "Waiting for cert-manager..."
    kubectl wait --for=condition=Ready pods --all -n cert-manager --timeout=300s
fi

# Download IAM policy
echo "Downloading IAM policy..."
curl -o iam_policy.json https://raw.githubusercontent.com/kubernetes-sigs/aws-load-balancer-controller/v2.6.2/docs/install/iam_policy.json

# Note: IAM role for service account should already be created by Terraform
# If not, you'll need to create it manually or with AWS CLI

# Check if AWS Load Balancer Controller is already installed
echo "Checking AWS Load Balancer Controller..."
helm repo add eks https://aws.github.io/eks-charts &>/dev/null || true
helm repo update &>/dev/null

if helm list -n kube-system | grep -q aws-load-balancer-controller; then
    echo "✓ AWS Load Balancer Controller is already installed"
    # Check if it's running
    if kubectl get deployment -n kube-system aws-load-balancer-controller &>/dev/null; then
        READY=$(kubectl get deployment -n kube-system aws-load-balancer-controller -o jsonpath='{.status.readyReplicas}')
        DESIRED=$(kubectl get deployment -n kube-system aws-load-balancer-controller -o jsonpath='{.spec.replicas}')
        if [ "$READY" == "$DESIRED" ]; then
            echo "✓ AWS Load Balancer Controller is running ($READY/$DESIRED replicas ready)"
        else
            echo "⚠ AWS Load Balancer Controller is installed but not fully ready ($READY/$DESIRED replicas)"
            echo "Waiting for controller to be ready..."
            kubectl wait --for=condition=Ready pods -l app.kubernetes.io/name=aws-load-balancer-controller -n kube-system --timeout=300s
        fi
    else
        echo "⚠ AWS Load Balancer Controller is installed but deployment not found"
    fi
else
    # Install the controller
    echo "Installing AWS Load Balancer Controller..."
    VPC_ID=$(aws ec2 describe-vpcs --filters "Name=tag:Name,Values=ccf-dev-vpc" --query "Vpcs[0].VpcId" --output text --region $REGION)
    
    if [ -z "$VPC_ID" ] || [ "$VPC_ID" == "None" ]; then
        echo "Error: Could not find VPC with tag Name=ccf-dev-vpc"
        exit 1
    fi
    
    helm install aws-load-balancer-controller eks/aws-load-balancer-controller \
      -n kube-system \
      --set clusterName=$CLUSTER_NAME \
      --set serviceAccount.create=true \
      --set serviceAccount.name=aws-load-balancer-controller \
      --set region=$REGION \
      --set vpcId=$VPC_ID
    
    # Wait for controller to be ready
    echo "Waiting for AWS Load Balancer Controller..."
    kubectl wait --for=condition=Ready pods -l app.kubernetes.io/name=aws-load-balancer-controller -n kube-system --timeout=300s
fi

echo ""
echo "✅ AWS Load Balancer Controller installed successfully!"
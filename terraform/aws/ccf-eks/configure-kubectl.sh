#!/bin/bash
set -e

echo "🔧 Configuring kubectl for EKS cluster"
echo "======================================"

# Use AWS_PROFILE if set, otherwise use default
if [ -z "$AWS_PROFILE" ]; then
    echo "Using default AWS profile"
else
    echo "Using AWS profile: $AWS_PROFILE"
fi

# Update kubeconfig
aws eks update-kubeconfig --region eu-west-1 --name ccf-dev

# Test connection
echo ""
echo "Testing connection to cluster..."
kubectl get nodes

echo ""
echo "✅ kubectl configured successfully!"
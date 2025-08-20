#!/bin/bash

# Script to configure ArgoCD repository credentials for private GitHub repos

echo "🔐 Setting up ArgoCD Repository Credentials"
echo "=========================================="
echo ""
echo "This script will help you configure ArgoCD to access the private local-dev repository."
echo ""
echo "You need a GitHub Personal Access Token (PAT) with 'repo' scope."
echo "To create one:"
echo "1. Go to https://github.com/settings/tokens"
echo "2. Click 'Generate new token (classic)'"
echo "3. Give it a name (e.g., 'ArgoCD EKS')"
echo "4. Select 'repo' scope (full control of private repositories)"
echo "5. Click 'Generate token'"
echo ""

# Check if GITHUB_TOKEN is already set
if [ -n "$GITHUB_TOKEN" ]; then
    echo "✅ Using existing GITHUB_TOKEN from environment"
else
    read -p "Enter your GitHub Personal Access Token: " -s GITHUB_TOKEN
    echo ""
    
    if [ -z "$GITHUB_TOKEN" ]; then
        echo "❌ Error: GitHub token cannot be empty"
        exit 1
    fi
fi

echo "📝 Creating repository secret..."

# Create the secret directly using kubectl
kubectl create secret generic local-dev-repo \
  --namespace=argocd \
  --from-literal=type=git \
  --from-literal=url=https://github.com/compliance-framework/local-dev.git \
  --from-literal=username=not-used \
  --from-literal=password="$GITHUB_TOKEN" \
  --dry-run=client -o yaml | \
  kubectl label -f - --local -o yaml \
  argocd.argoproj.io/secret-type=repository | \
  kubectl apply -f -

if [ $? -eq 0 ]; then
    echo "✅ Repository credentials configured successfully!"
    echo ""
    echo "🔄 Refreshing ArgoCD applications..."
    
    # Refresh the applications to use the new credentials
    kubectl patch application ccf-api -n argocd --type merge -p '{"metadata":{"annotations":{"argocd.argoproj.io/refresh":"hard"}}}'
    kubectl patch application ccf-ui -n argocd --type merge -p '{"metadata":{"annotations":{"argocd.argoproj.io/refresh":"hard"}}}'
    
    echo ""
    echo "✅ ArgoCD applications refreshed!"
    echo ""
    echo "You can check the sync status with:"
    echo "  kubectl get applications -n argocd"
else
    echo "❌ Failed to create repository secret"
    exit 1
fi
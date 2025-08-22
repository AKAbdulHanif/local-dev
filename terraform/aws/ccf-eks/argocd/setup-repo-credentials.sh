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
    # Try to get token from gh CLI first
    if command -v gh &> /dev/null && gh auth status &>/dev/null; then
        echo "🔑 Getting token from GitHub CLI..."
        GITHUB_TOKEN=$(gh auth token)
        if [ -n "$GITHUB_TOKEN" ]; then
            echo "✅ Token obtained from GitHub CLI"
        fi
    fi
    
    # If still no token, ask for it
    if [ -z "$GITHUB_TOKEN" ]; then
        read -p "Enter your GitHub Personal Access Token: " -s GITHUB_TOKEN
        echo ""
        
        if [ -z "$GITHUB_TOKEN" ]; then
            echo "❌ Error: GitHub token cannot be empty"
            exit 1
        fi
    fi
fi

echo "📝 Creating repository secrets..."

# Create the secret for URL without .git (used by ArgoCD applications)
echo "Creating secret for https://github.com/compliance-framework/local-dev ..."
kubectl create secret generic repo-local-dev \
  --namespace=argocd \
  --from-literal=type=git \
  --from-literal=url=https://github.com/compliance-framework/local-dev \
  --from-literal=username=not-used \
  --from-literal=password="$GITHUB_TOKEN" \
  --dry-run=client -o yaml | \
  kubectl label -f - --local -o yaml \
  argocd.argoproj.io/secret-type=repository | \
  kubectl apply -f -

# Also create for URL with .git (for compatibility)
echo "Creating secret for https://github.com/compliance-framework/local-dev.git ..."
kubectl create secret generic repo-local-dev-git \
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
    
    # Refresh ALL applications to use the new credentials
    for app in ccf-api ccf-ui ccf-apps; do
        echo "Refreshing $app..."
        kubectl patch application $app -n argocd --type merge -p '{"metadata":{"annotations":{"argocd.argoproj.io/refresh":"hard"}}}' 2>/dev/null || true
    done
    
    echo ""
    echo "✅ ArgoCD applications refreshed!"
    echo ""
    echo "You can check the sync status with:"
    echo "  kubectl get applications -n argocd"
else
    echo "❌ Failed to create repository secret"
    exit 1
fi
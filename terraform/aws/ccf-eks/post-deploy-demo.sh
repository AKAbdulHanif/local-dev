#!/bin/bash
set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

echo -e "${GREEN}🔧 Post-Deployment Configuration Script${NC}"
echo "=========================================="
echo ""
echo "This script configures ArgoCD with GitHub authentication and syncs applications."
echo ""

# Check prerequisites
echo "Checking prerequisites..."

# Check if gh is installed
if ! command -v gh &> /dev/null; then
    echo -e "${RED}✗ GitHub CLI (gh) not found. Please install it first:${NC}"
    echo "  brew install gh  # macOS"
    echo "  Or visit: https://cli.github.com/"
    exit 1
fi

# Check if argocd CLI is installed
if ! command -v argocd &> /dev/null; then
    echo -e "${RED}✗ ArgoCD CLI not found. Please install it first:${NC}"
    echo "  brew install argocd  # macOS"
    echo "  Or visit: https://argoproj.github.io/argo-cd/cli_installation/"
    exit 1
fi

# Check if kubectl is configured
if ! kubectl cluster-info &>/dev/null; then
    echo -e "${RED}✗ kubectl not configured or cluster not accessible${NC}"
    echo "Run: aws eks update-kubeconfig --region eu-west-1 --name ccf-dev"
    exit 1
fi

echo -e "${GREEN}✓ All prerequisites met${NC}"
echo ""

# Get domain name from terraform.tfvars
DOMAIN_NAME=$(grep "domain_name" terraform.tfvars 2>/dev/null | cut -d'"' -f2)
if [ -z "$DOMAIN_NAME" ]; then
    DOMAIN_NAME="ccfdemo.com"  # fallback default
fi
echo -e "${GREEN}✓ Using domain: $DOMAIN_NAME${NC}"

# Step 1: Check GitHub authentication
echo -e "${BLUE}Step 1: Checking GitHub Authentication${NC}"
echo "---------------------------------------"

# Check if gh is authenticated
if gh auth status &>/dev/null; then
    echo -e "${GREEN}✓ GitHub CLI authenticated${NC}"
    GH_USER=$(gh api user --jq .login)
    echo "  Logged in as: $GH_USER"
else
    echo -e "${YELLOW}⚠ GitHub CLI not authenticated${NC}"
    echo "Running: gh auth login"
    gh auth login
fi

# Get GitHub token from gh CLI
echo ""
echo "Retrieving GitHub token from gh CLI..."
GH_TOKEN=$(gh auth token)
if [ -z "$GH_TOKEN" ]; then
    echo -e "${RED}✗ Failed to get GitHub token${NC}"
    echo "Please ensure gh is authenticated: gh auth login"
    exit 1
fi
echo -e "${GREEN}✓ GitHub token retrieved${NC}"

# Step 2: Configure ArgoCD
echo ""
echo -e "${BLUE}Step 2: Configuring ArgoCD${NC}"
echo "---------------------------"

# Get ArgoCD URL and credentials
ARGOCD_URL=$(kubectl get ingress argocd-server -n argocd -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null)
ARGOCD_PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" 2>/dev/null | base64 -d)

if [ -z "$ARGOCD_URL" ] || [ -z "$ARGOCD_PASSWORD" ]; then
    echo -e "${RED}✗ ArgoCD not found or not ready${NC}"
    echo "Please run deploy-demo.sh first"
    exit 1
fi

echo "ArgoCD URL: https://$ARGOCD_URL/"
echo "Logging into ArgoCD..."

# Login to ArgoCD
argocd login "$ARGOCD_URL" \
    --insecure \
    --grpc-web \
    --username admin \
    --password "$ARGOCD_PASSWORD" || {
    echo -e "${RED}✗ Failed to login to ArgoCD${NC}"
    exit 1
}
echo -e "${GREEN}✓ Logged into ArgoCD${NC}"

# Step 3: Add GitHub repository with authentication
echo ""
echo -e "${BLUE}Step 3: Adding GitHub Repository${NC}"
echo "---------------------------------"

REPO_URL="https://github.com/compliance-framework/local-dev"

# Check if repo already exists
if argocd repo list --output name | grep -q "$REPO_URL"; then
    echo "Repository already exists. Removing old entry..."
    argocd repo rm "$REPO_URL" || true
fi

echo "Adding repository with GitHub authentication..."
argocd repo add "$REPO_URL" \
    --username git \
    --password "$GH_TOKEN" \
    --insecure-skip-server-verification || {
    echo -e "${RED}✗ Failed to add repository${NC}"
    echo "Attempting to create secret directly..."
    
    # Alternative: Create secret directly
    kubectl create secret generic repo-compliance-framework -n argocd \
        --from-literal=type=git \
        --from-literal=url="$REPO_URL" \
        --from-literal=username=git \
        --from-literal=password="$GH_TOKEN" \
        --dry-run=client -o yaml | kubectl apply -f -
    
    kubectl label secret repo-compliance-framework -n argocd \
        argocd.argoproj.io/secret-type=repository --overwrite
}

echo -e "${GREEN}✓ Repository configured${NC}"

# Verify repository was added
echo ""
echo "Verifying repository configuration..."
if argocd repo list | grep -q "compliance-framework"; then
    echo -e "${GREEN}✓ Repository verified${NC}"
else
    echo -e "${YELLOW}⚠ Repository not showing in list, but may still work${NC}"
fi

# Step 4: Sync ArgoCD applications
echo ""
echo -e "${BLUE}Step 4: Syncing Applications${NC}"
echo "-----------------------------"

# Get list of applications
APPS=$(kubectl get applications -n argocd -o name 2>/dev/null | cut -d'/' -f2)

if [ -z "$APPS" ]; then
    echo -e "${YELLOW}⚠ No applications found${NC}"
    echo "You may need to create them manually or check your ArgoCD setup"
else
    echo "Found applications: $APPS"
    echo ""
    
    for app in $APPS; do
        echo "Syncing $app..."
        argocd app sync "$app" --prune --timeout 300 || {
            echo -e "${YELLOW}⚠ Failed to sync $app, continuing...${NC}"
        }
    done
fi

# Step 5: Deploy CCF applications if not already deployed
echo ""
echo -e "${BLUE}Step 5: Checking CCF Applications${NC}"
echo "----------------------------------"

# Check if CCF apps are deployed
CCF_PODS=$(kubectl get pods -n ccf --no-headers 2>/dev/null | wc -l)

if [ "$CCF_PODS" -eq "0" ]; then
    echo -e "${YELLOW}⚠ No CCF applications deployed. Deploying with Helm...${NC}"
    
    # Create namespace
    kubectl create namespace ccf --dry-run=client -o yaml | kubectl apply -f -
    
    # Get certificate ARN
    CERT_ARN=$(aws acm list-certificates --region eu-west-1 --query "CertificateSummaryList[?DomainName=='$DOMAIN_NAME'].CertificateArn" --output text 2>/dev/null)
    
    # Deploy CCF API if chart exists
    if [ -d "../../../ccf-deployments/charts/ccf-api" ]; then
        echo "Deploying CCF API..."
        
        # Create secrets
        kubectl create secret generic ccf-api-secrets -n ccf \
            --from-literal=jwt-secret="$(openssl rand -base64 32)" \
            --from-literal=postgresql-password="$(openssl rand -base64 16)" \
            --from-literal=api-key="$(openssl rand -base64 32)" \
            --dry-run=client -o yaml | kubectl apply -f -
        
        helm upgrade --install ccf-api ../../../ccf-deployments/charts/ccf-api \
            --set service.type=ClusterIP \
            --set ingress.enabled=true \
            --set ingress.className=alb \
            --set "ingress.annotations.alb\.ingress\.kubernetes\.io/scheme=internet-facing" \
            --set "ingress.hosts[0].host=api.$DOMAIN_NAME" \
            --set postgresql.enabled=true \
            -n ccf --wait --timeout 5m || true
    fi
    
    # Deploy CCF UI if chart exists
    if [ -d "../../../ccf-deployments/charts/ccf-ui" ]; then
        echo "Deploying CCF UI..."
        helm upgrade --install ccf-ui ../../../ccf-deployments/charts/ccf-ui \
            --set service.type=ClusterIP \
            --set ingress.enabled=true \
            --set ingress.className=alb \
            --set "ingress.annotations.alb\.ingress\.kubernetes\.io/scheme=internet-facing" \
            --set "ingress.hosts[0].host=$DOMAIN_NAME" \
            --set "config.apiUrl=https://api.$DOMAIN_NAME" \
            -n ccf --wait --timeout 5m || true
    fi
else
    echo -e "${GREEN}✓ CCF applications already deployed ($CCF_PODS pods running)${NC}"
fi

# Step 6: Display status
echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}✅ Post-Deployment Configuration Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""

# Show ArgoCD applications status
echo -e "${BLUE}ArgoCD Applications Status:${NC}"
argocd app list

echo ""
echo -e "${BLUE}CCF Applications Status:${NC}"
kubectl get pods -n ccf

echo ""
echo -e "${BLUE}Access URLs:${NC}"
echo -e "  ArgoCD: ${GREEN}https://$ARGOCD_URL/${NC}"
echo -e "    Username: admin"
echo -e "    Password: $ARGOCD_PASSWORD"
echo ""
echo -e "  CCF UI: ${GREEN}https://$DOMAIN_NAME${NC}"
echo -e "  CCF API: ${GREEN}https://api.$DOMAIN_NAME${NC}"
echo ""

# Check ingress status
echo -e "${BLUE}Ingress Status:${NC}"
kubectl get ingress -A --field-selector metadata.namespace!=kube-system

echo ""
echo -e "${YELLOW}Note: DNS propagation may take 2-5 minutes.${NC}"
echo ""
echo -e "${BLUE}Troubleshooting Commands:${NC}"
echo "  argocd app get <app-name>           # Check specific app details"
echo "  argocd app logs <app-name>          # View app logs"
echo "  kubectl describe ingress -n ccf     # Check ingress details"
echo "  kubectl logs -n ccf <pod-name>      # Check pod logs"
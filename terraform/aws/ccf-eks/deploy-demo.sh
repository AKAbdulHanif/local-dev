#!/bin/bash
set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

echo -e "${GREEN}🚀 CCF EKS Demo Deployment Script${NC}"
echo "===================================="
echo ""
echo "This script will deploy the complete CCF infrastructure to AWS EKS."
echo "It includes secrets management using AWS Secrets Manager and External Secrets Operator."
echo ""

# Check if AWS credentials are provided as arguments or environment variables
if [ -n "$1" ] && [ -n "$2" ]; then
    export AWS_ACCESS_KEY_ID="$1"
    export AWS_SECRET_ACCESS_KEY="$2"
    if [ -n "$3" ]; then
        export AWS_SESSION_TOKEN="$3"
    fi
    echo -e "${GREEN}✓ Using provided AWS credentials${NC}"
elif [ -n "$AWS_ACCESS_KEY_ID" ] && [ -n "$AWS_SECRET_ACCESS_KEY" ]; then
    echo -e "${GREEN}✓ Using AWS credentials from environment${NC}"
else
    echo -e "${YELLOW}AWS credentials not found. Please provide them:${NC}"
    echo ""
    echo "Usage:"
    echo "  Option 1: ./deploy-demo.sh <ACCESS_KEY_ID> <SECRET_ACCESS_KEY> [SESSION_TOKEN]"
    echo "  Option 2: Set environment variables AWS_ACCESS_KEY_ID, AWS_SECRET_ACCESS_KEY, AWS_SESSION_TOKEN"
    echo "  Option 3: Configure AWS CLI profile and set AWS_PROFILE environment variable"
    echo ""
    
    # Check if AWS CLI is configured
    if aws sts get-caller-identity &>/dev/null; then
        echo -e "${GREEN}✓ AWS CLI is configured and working${NC}"
    else
        echo -e "${RED}✗ AWS credentials are not configured${NC}"
        exit 1
    fi
fi

# Set region
export AWS_REGION=${AWS_REGION:-eu-west-1}
echo -e "${GREEN}✓ AWS Region: $AWS_REGION${NC}"

# Verify AWS access
echo ""
echo "Verifying AWS access..."
if aws sts get-caller-identity &>/dev/null; then
    ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
    echo -e "${GREEN}✓ Connected to AWS Account: $ACCOUNT_ID${NC}"
else
    echo -e "${RED}✗ Failed to connect to AWS. Please check your credentials.${NC}"
    exit 1
fi

# Check prerequisites
echo ""
echo "Checking prerequisites..."

# Check Terraform
if command -v terraform &> /dev/null; then
    TERRAFORM_VERSION=$(terraform version | head -n1 | cut -d' ' -f2)
    echo -e "${GREEN}✓ Terraform installed: $TERRAFORM_VERSION${NC}"
else
    echo -e "${RED}✗ Terraform not found. Please install Terraform.${NC}"
    exit 1
fi

# Check kubectl
if command -v kubectl &> /dev/null; then
    echo -e "${GREEN}✓ kubectl installed${NC}"
else
    echo -e "${RED}✗ kubectl not found. Please install kubectl.${NC}"
    exit 1
fi

# Check helm
if command -v helm &> /dev/null; then
    HELM_VERSION=$(helm version --short 2>/dev/null | cut -d: -f2 | cut -d+ -f1)
    echo -e "${GREEN}✓ Helm installed: $HELM_VERSION${NC}"
else
    echo -e "${RED}✗ Helm not found. Please install Helm.${NC}"
    exit 1
fi

# Run the main deployment script
echo ""
echo -e "${YELLOW}Starting deployment...${NC}"
echo "This process will take approximately 20-30 minutes."
echo ""

# Get the directory of this script
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

# Change to script directory and execute deployment
cd "$SCRIPT_DIR"
./deploy-ccf-to-eks.sh

# Post-deployment: Fix ArgoCD access and setup GitHub authentication
echo ""
echo -e "${YELLOW}Configuring ArgoCD access and GitHub authentication...${NC}"
echo ""

# Update kubeconfig to ensure we can connect
echo "Updating kubeconfig..."
aws eks update-kubeconfig --region $AWS_REGION --name ccf-dev

# Fix ArgoCD Ingress to allow direct ALB access
echo "Configuring ArgoCD for direct access..."
kubectl patch ingress argocd-server -n argocd --type='json' -p='[{"op": "remove", "path": "/spec/rules/0/host"}]' 2>/dev/null || true

# Get ArgoCD credentials
ARGOCD_ALB_URL=$(kubectl get ingress argocd-server -n argocd -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo "pending")
ARGOCD_PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" 2>/dev/null | base64 -d)

# Setup GitHub authentication for ArgoCD if GH_TOKEN is available
if [ -n "$GH_TOKEN" ] || [ -n "$GITHUB_TOKEN" ]; then
    GH_TOKEN=${GH_TOKEN:-$GITHUB_TOKEN}
    echo "Setting up GitHub authentication for ArgoCD repositories..."
    
    # Login to ArgoCD
    if [ -n "$ARGOCD_ALB_URL" ] && [ "$ARGOCD_ALB_URL" != "pending" ]; then
        argocd login $ARGOCD_ALB_URL --insecure --grpc-web --username admin --password $ARGOCD_PASSWORD 2>/dev/null || true
        
        # Add GitHub repository with authentication
        argocd repo add https://github.com/compliance-framework/local-dev \
            --username git \
            --password $GH_TOKEN \
            --insecure-skip-server-verification \
            2>/dev/null || true
    fi
else
    echo -e "${YELLOW}⚠ GitHub token not found. Set GH_TOKEN or GITHUB_TOKEN for private repo access.${NC}"
fi

# Deploy CCF applications using Helm directly (as fallback)
echo ""
echo "Deploying CCF applications..."

# Create CCF namespace
kubectl create namespace ccf --dry-run=client -o yaml | kubectl apply -f -

# Get domain name from terraform.tfvars
DOMAIN_NAME=$(grep "domain_name" terraform.tfvars | cut -d'"' -f2)
if [ -z "$DOMAIN_NAME" ]; then
    DOMAIN_NAME="ccfdemo.com"  # fallback default
fi
echo -e "${GREEN}✓ Using domain: $DOMAIN_NAME${NC}"

# Get certificate ARN from ACM for HTTPS
echo "Getting ACM certificate ARN..."
CERT_ARN=$(aws acm list-certificates --region $AWS_REGION --query "CertificateSummaryList[?DomainName=='$DOMAIN_NAME'].CertificateArn" --output text)
if [ -z "$CERT_ARN" ]; then
    echo -e "${YELLOW}⚠ Certificate for $DOMAIN_NAME not found. HTTPS will not be available.${NC}"
else
    echo -e "${GREEN}✓ Found certificate: $CERT_ARN${NC}"
fi

# Check if we should deploy using local Helm charts
if [ -d "../../../ccf-deployments/charts/ccf-api" ]; then
    echo "Deploying CCF API using local Helm chart..."
    
    # Create basic secrets if they don't exist
    kubectl create secret generic ccf-api-secrets -n ccf \
        --from-literal=jwt-secret="$(openssl rand -base64 32)" \
        --from-literal=postgresql-password="$(openssl rand -base64 16)" \
        --from-literal=api-key="$(openssl rand -base64 32)" \
        --dry-run=client -o yaml | kubectl apply -f -
    
    # Deploy CCF API with Ingress for DNS
    HELM_ARGS="--set service.type=ClusterIP \
        --set ingress.enabled=true \
        --set ingress.className=alb \
        --set ingress.annotations.\"alb\.ingress\.kubernetes\.io/scheme\"=internet-facing \
        --set ingress.annotations.\"alb\.ingress\.kubernetes\.io/target-type\"=ip \
        --set ingress.annotations.\"alb\.ingress\.kubernetes\.io/listen-ports\"='[{\"HTTP\": 80}, {\"HTTPS\": 443}]' \
        --set ingress.annotations.\"alb\.ingress\.kubernetes\.io/ssl-redirect\"='443' \
        --set ingress.annotations.\"external-dns\.alpha\.kubernetes\.io/hostname\"=api.$DOMAIN_NAME \
        --set ingress.hosts[0].host=api.$DOMAIN_NAME"
    
    # Add certificate ARN if found
    if [ -n "$CERT_ARN" ]; then
        HELM_ARGS="$HELM_ARGS --set ingress.annotations.\"alb\.ingress\.kubernetes\.io/certificate-arn\"=\"$CERT_ARN\""
    fi
    
    helm upgrade --install ccf-api ../../../ccf-deployments/charts/ccf-api \
        $HELM_ARGS \
        --set ingress.hosts[0].paths[0].path=/ \
        --set ingress.hosts[0].paths[0].pathType=Prefix \
        --set postgresql.enabled=true \
        --set migration.enabled=true \
        --set seed.enabled=true \
        -n ccf \
        --wait --timeout 10m || true
fi

if [ -d "../../../ccf-deployments/charts/ccf-ui" ]; then
    echo "Deploying CCF UI using local Helm chart..."
    
    # Deploy CCF UI with Ingress for DNS
    HELM_ARGS_UI="--set service.type=ClusterIP \
        --set ingress.enabled=true \
        --set ingress.className=alb \
        --set ingress.annotations.\"alb\.ingress\.kubernetes\.io/scheme\"=internet-facing \
        --set ingress.annotations.\"alb\.ingress\.kubernetes\.io/target-type\"=ip \
        --set ingress.annotations.\"alb\.ingress\.kubernetes\.io/listen-ports\"='[{\"HTTP\": 80}, {\"HTTPS\": 443}]' \
        --set ingress.annotations.\"alb\.ingress\.kubernetes\.io/ssl-redirect\"='443' \
        --set ingress.annotations.\"external-dns\.alpha\.kubernetes\.io/hostname\"=$DOMAIN_NAME \
        --set ingress.hosts[0].host=$DOMAIN_NAME"
    
    # Add certificate ARN if found
    if [ -n "$CERT_ARN" ]; then
        HELM_ARGS_UI="$HELM_ARGS_UI --set ingress.annotations.\"alb\.ingress\.kubernetes\.io/certificate-arn\"=\"$CERT_ARN\""
    fi
    
    helm upgrade --install ccf-ui ../../../ccf-deployments/charts/ccf-ui \
        $HELM_ARGS_UI \
        --set ingress.hosts[0].paths[0].path=/ \
        --set ingress.hosts[0].paths[0].pathType=Prefix \
        --set config.apiUrl="https://api.$DOMAIN_NAME" \
        -n ccf \
        --wait --timeout 5m || true
fi

# Post-deployment information
echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}✅ Deployment Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "Access Information:"
echo "-------------------"
echo ""

# Get actual URLs
FINAL_ARGOCD_URL=$(kubectl get ingress argocd-server -n argocd -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo "pending")
FINAL_ARGOCD_PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" 2>/dev/null | base64 -d)

echo "ArgoCD:"
if [ "$FINAL_ARGOCD_URL" != "pending" ]; then
    echo -e "  URL: ${GREEN}https://$FINAL_ARGOCD_URL/${NC}"
    echo -e "  Username: ${GREEN}admin${NC}"
    echo -e "  Password: ${GREEN}$FINAL_ARGOCD_PASSWORD${NC}"
else
    echo "  Status: Pending (use port-forward: kubectl port-forward svc/argocd-server -n argocd 8080:443)"
fi

echo ""
echo "Application URLs (DNS propagation may take 5-10 minutes):"
echo -e "  CCF UI: ${GREEN}https://$DOMAIN_NAME${NC}"
echo -e "  CCF API: ${GREEN}https://api.$DOMAIN_NAME${NC}"

# Check if ingresses are created
echo ""
echo "Checking Ingress status..."
CCF_UI_ALB=$(kubectl get ingress ccf-ui -n ccf -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo "")
CCF_API_ALB=$(kubectl get ingress ccf-api -n ccf -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null || echo "")

if [ -n "$CCF_UI_ALB" ] || [ -n "$CCF_API_ALB" ]; then
    echo -e "${GREEN}✓ ALB created successfully${NC}"
    if [ -n "$CCF_UI_ALB" ]; then
        echo "  UI ALB: $CCF_UI_ALB"
    fi
    if [ -n "$CCF_API_ALB" ]; then
        echo "  API ALB: $CCF_API_ALB"
    fi
    echo ""
    echo -e "${YELLOW}Note: External-DNS will automatically create Route53 records.${NC}"
    echo -e "${YELLOW}DNS propagation typically takes 2-5 minutes.${NC}"
else
    echo -e "${YELLOW}⚠ Ingresses are being created. Check status with:${NC}"
    echo "  kubectl get ingress -n ccf"
fi
echo ""
echo "Default CCF Credentials:"
echo "  Email: admin@example.com"
echo "  Password: admin123"
echo ""
echo "Useful Commands:"
echo "----------------"
echo "  kubectl get nodes                    # Check cluster nodes"
echo "  kubectl get pods -A                  # Check all pods"
echo "  kubectl get ingress -A               # Check ingresses"
echo "  kubectl logs -n ccf deployment/ccf-api  # Check API logs"
echo ""
echo -e "${YELLOW}Note: DNS propagation and certificate validation may take 5-10 minutes.${NC}"
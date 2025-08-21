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

# Post-deployment information
echo ""
echo -e "${GREEN}========================================${NC}"
echo -e "${GREEN}✅ Deployment Complete!${NC}"
echo -e "${GREEN}========================================${NC}"
echo ""
echo "Access Information:"
echo "-------------------"
echo ""
echo "ArgoCD:"
echo "  Get password: kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath=\"{.data.password}\" | base64 -d"
echo "  Get URL: kubectl get svc argocd-server -n argocd -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'"
echo "  Username: admin"
echo ""
echo "Application URLs (will be available in 5-10 minutes):"
echo "  CCF UI: https://sonny.cloud"
echo "  CCF API: https://api.sonny.cloud"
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
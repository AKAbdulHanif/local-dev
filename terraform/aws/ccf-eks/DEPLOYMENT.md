# CCF EKS Deployment Guide

## Architecture Overview

This deployment uses a **hybrid approach** with Terraform, ArgoCD, and direct Helm deployments:

```
┌─────────────────────────────────────────────────────────┐
│                    Terraform                             │
│  Creates: EKS, VPC, IAM, ArgoCD via Helm                │
└────────────────────────┬─────────────────────────────────┘
                         │
                         ▼
┌─────────────────────────────────────────────────────────┐
│              Deployment Scripts                          │
│  deploy-demo.sh: Deploys infrastructure & apps          │
│  post-deploy-demo.sh: Configures GitHub auth            │
└────────────────────────┬─────────────────────────────────┘
                         │
         ┌───────────────┼───────────────┐
         ▼               ▼               ▼
    PostgreSQL      CCF API         CCF UI
    (inline)      (local Helm)    (local Helm)
```

**Note:** ArgoCD is installed but applications are currently deployed directly via Helm charts rather than GitOps.

## Prerequisites

1. AWS CLI configured with credentials
2. Terraform >= 1.0
3. kubectl
4. helm
5. GitHub CLI (`gh`) - for automatic GitHub authentication
6. GitHub Personal Access Token (optional - can be retrieved via `gh`)

## Deployment Steps

### Quick Deployment (Recommended)

```bash
# 1. Deploy infrastructure and applications
chmod +x deploy-demo.sh
./deploy-demo.sh

# 2. Configure GitHub authentication and ArgoCD
chmod +x post-deploy-demo.sh
./post-deploy-demo.sh
```

### What Actually Happens

1. **deploy-demo.sh**:
   - Checks prerequisites
   - Runs terraform apply (creates EKS, VPC, IAM, ArgoCD)
   - Installs AWS Load Balancer Controller
   - Creates ArgoCD applications
   - Deploys CCF applications via local Helm charts (initial bootstrap)
   - Configures ingresses with dynamic certificate discovery

2. **post-deploy-demo.sh**:
   - Uses GitHub CLI for authentication
   - Configures ArgoCD repository credentials
   - Enables ArgoCD to sync from Git repository
   - Displays access URLs and credentials

### 3. Access Applications

After deployment completes:

```bash
# Get ArgoCD password
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d

# Get ArgoCD URL
kubectl get svc argocd-server -n argocd -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
```

Application URLs:
- **CCF UI**: https://ccfdemo.com
- **CCF API**: https://api.ccfdemo.com
- **ArgoCD**: https://<argocd-nlb-url>

Default CCF credentials:
- Email: `admin@example.com`
- Password: `admin123`

## What Gets Deployed

1. **Infrastructure (via Terraform)**:
   - VPC with public/private/database subnets (database subnets not currently used)
   - EKS cluster with managed node groups
   - IAM roles and IRSA
   - ArgoCD (via Helm provider)
   - External DNS controller
   - AWS Secrets Manager secrets

2. **Applications (via deploy-demo.sh)**:
   - AWS Load Balancer Controller
   - CCF API (local Helm chart with PostgreSQL enabled)
   - CCF UI (local Helm chart)
   - Automatic SSL certificates (via ACM)
   - Automatic DNS records (via External DNS)

3. **Notes**:
   - Both Helm and ArgoCD deploy the same applications (potential redundancy)
   - Database subnets are created but not utilized (PostgreSQL runs in-cluster)
   - After post-deploy-demo.sh, ArgoCD will manage applications via GitOps

## Destroy Everything

```bash
# Remove all resources
terraform destroy
```

## Troubleshooting

### Check ArgoCD sync status
```bash
kubectl get applications -n argocd
```

### View application logs
```bash
kubectl logs -n ccf deployment/ccf-api
kubectl logs -n ccf deployment/ccf-ui
```

### Force ArgoCD sync
```bash
kubectl patch application <app-name> -n argocd --type merge \
  -p '{"metadata":{"annotations":{"argocd.argoproj.io/refresh":"hard"}}}'
```

## GitOps Workflow

After running both deployment scripts, ArgoCD manages the applications:

To update applications:
1. Make changes to charts in Git (`terraform/aws/ccf-eks/charts/`)
2. Push to `eks-deployment` branch
3. ArgoCD will automatically sync within 3 minutes

**Note:** The initial Helm deployment in deploy-demo.sh provides immediate application availability. ArgoCD then takes over management after GitHub authentication is configured.
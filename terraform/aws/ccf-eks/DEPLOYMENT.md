# CCF EKS Deployment Guide

## Architecture Overview

This deployment uses a **GitOps** approach with Terraform and ArgoCD:

```
┌─────────────────────────────────────────────────────────┐
│                    Terraform                             │
│  Creates: EKS, VPC, IAM, ArgoCD, App-of-Apps            │
└────────────────────────┬─────────────────────────────────┘
                         │
                         ▼
┌─────────────────────────────────────────────────────────┐
│                 ArgoCD (App-of-Apps)                     │
│  Watches Git repo and deploys all applications          │
└────────────────────────┬─────────────────────────────────┘
                         │
         ┌───────────────┼───────────────┐
         ▼               ▼               ▼
    PostgreSQL      CCF API         CCF UI
    (from Helm)   (from Git)      (from Git)
```

## Prerequisites

1. AWS CLI configured with credentials
2. Terraform >= 1.0
3. kubectl
4. GitHub Personal Access Token (for private repos)

## Deployment Steps

### 1. Set GitHub Token

```bash
# Option 1: Using GitHub CLI (recommended)
export TF_VAR_github_token=$(gh auth token)

# Option 2: Set manually
export TF_VAR_github_token="ghp_your_token_here"
```

### 2. Deploy Everything with Terraform

```bash
# Initialize Terraform
terraform init

# Review the plan
terraform plan

# Deploy everything
terraform apply
```

That's it! Terraform will:
1. Create EKS cluster and networking
2. Install ArgoCD
3. Configure ArgoCD with GitHub credentials
4. Create the App-of-Apps application
5. ArgoCD will automatically deploy:
   - PostgreSQL
   - CCF API
   - CCF UI

### 3. Access Applications

After deployment completes:

```bash
# Get ArgoCD password
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d

# Get ArgoCD URL
kubectl get svc argocd-server -n argocd -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
```

Application URLs:
- **CCF UI**: https://sonny.cloud
- **CCF API**: https://api.sonny.cloud
- **ArgoCD**: https://<argocd-nlb-url>

Default CCF credentials:
- Email: `admin@example.com`
- Password: `admin123`

## What Happens Automatically

1. **Terraform creates**:
   - VPC with public/private subnets
   - EKS cluster with managed node groups
   - IAM roles and IRSA
   - AWS Load Balancer Controller
   - External DNS controller
   - ArgoCD with App-of-Apps

2. **ArgoCD deploys**:
   - PostgreSQL database
   - CCF API with nginx CORS proxy
   - CCF UI
   - Automatic SSL certificates
   - Automatic DNS records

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

After initial deployment, all changes should be made via Git:

1. Make changes to Helm charts or values in Git
2. Push to `eks-deployment` branch
3. ArgoCD automatically syncs within 3 minutes

No manual kubectl commands needed!
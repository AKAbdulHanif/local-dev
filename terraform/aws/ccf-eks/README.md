# CCF EKS Deployment

This directory contains Terraform and deployment scripts for deploying the CCF (Compliance Configuration Framework) to AWS EKS.

## Architecture

> **Note**: ArgoCD is deployed via Terraform's Helm provider for maximum automation. ArgoCD Applications are then deployed separately to avoid circular dependencies.

```
┌─────────────────────────────────────────────────────────────┐
│                     EKS Cluster (ccf-dev)                    │
├─────────────────────────────────────────────────────────────┤
│  ┌────────────────────────────────────────────────────┐     │
│  │         AWS Application Load Balancer              │     │
│  │              (Internet-facing)                     │     │
│  └────────────┬───────────┬──────────┬───────────────┘     │
│               │           │          │                      │
│     ┌─────────▼────┐ ┌───▼────┐ ┌───▼─────┐              │
│     │   CCF API    │ │ CCF UI │ │ ArgoCD  │              │
│     │   (Port 8080)│ │(Port 3000)│(Port 443)│              │
│     └──────┬───────┘ └────────┘ └─────────┘              │
│            │                                               │
│     ┌──────▼───────┐                                      │
│     │  PostgreSQL  │                                      │
│     │  (In-cluster)│                                      │
│     └──────────────┘                                      │
└─────────────────────────────────────────────────────────────┘
```

## Components

The following components are deployed:
- VPC and networking infrastructure (3 AZs with public/private/database subnets)
- EKS cluster v1.30 with managed node groups
- IAM roles and OIDC provider for IRSA
- EKS addons (VPC CNI, CoreDNS, kube-proxy, EBS CSI driver)
- GP3 StorageClass for persistent volumes
- ArgoCD for GitOps (App-of-Apps pattern, deployed via Terraform Helm provider)
- PostgreSQL database (deployed by ArgoCD)
- ACM certificates for HTTPS
- AWS Load Balancer Controller for ingress management
- External DNS for automatic Route53 DNS management
- External Secrets Operator for AWS Secrets Manager integration
- Secrets management using AWS Secrets Manager

## Prerequisites

- AWS CLI configured with appropriate credentials
- Terraform >= 1.0
- kubectl
- helm
- GitHub Personal Access Token (for ArgoCD to access private repos)
- AWS profile with necessary permissions (EKS, EC2, IAM, etc.)

## Directory Structure

```
.
├── README.md                    # This file
├── main.tf                      # Main Terraform configuration
├── variables.tf                 # Terraform variables
├── outputs.tf                   # Terraform outputs
├── terraform.tfvars            # Terraform variable values
├── networking/                  # VPC and networking module
├── eks/                        # EKS cluster module
├── configure-kubectl.sh        # Script to configure kubectl
├── deploy-ccf-to-eks.sh       # Main deployment script
├── alb/                        # ALB Controller installation
│   └── install-alb-controller.sh
├── argocd/                     # ArgoCD applications
│   ├── deploy-argocd-apps.sh  # Script to deploy ArgoCD applications
│   └── apps/
│       └── app-of-apps.yaml    # ArgoCD App-of-Apps pattern
├── force-cleanup.sh            # Force cleanup script for stuck resources
└── helm-values/                # Helm values for EKS
    ├── ccf-api-values-eks.yaml
    └── ccf-ui-values-eks.yaml
```

## Quick Start (Fully Automated)

### Option 1: One-Command Deployment (Recommended)

```bash
# Deploy everything with the demo script
chmod +x deploy-demo.sh
./deploy-demo.sh
```

This script will:
- Check all prerequisites
- Set up AWS credentials
- Deploy infrastructure in phases (including ArgoCD via Terraform)
- Configure kubectl
- Deploy ArgoCD applications
- Deploy all CCF applications via GitOps

### Option 2: Step-by-Step Deployment

```bash
# 1. Set AWS credentials
export AWS_ACCESS_KEY_ID=your-access-key
export AWS_SECRET_ACCESS_KEY=your-secret-key
export AWS_SESSION_TOKEN=your-session-token  # If using temporary credentials

# 2. Run the deployment script
chmod +x deploy-ccf-to-eks.sh
cd /path/to/terraform/aws/ccf-eks
./deploy-ccf-to-eks.sh
```

## Manual Deployment Steps

> **Important**: ArgoCD is now deployed via Terraform for maximum automation. The ArgoCD applications are deployed separately after ArgoCD is running to avoid dependency issues.

### 1. Set AWS Credentials (if needed)

```bash
# Option 1: Use a specific AWS profile
export AWS_PROFILE=your-profile-name

# Option 2: Use environment variables
export AWS_ACCESS_KEY_ID=your-access-key
export AWS_SECRET_ACCESS_KEY=your-secret-key
export AWS_SESSION_TOKEN=your-session-token  # If using temporary credentials
```

### 2. Deploy EKS Infrastructure

```bash
terraform apply
```

### 3. Configure kubectl

```bash
aws eks update-kubeconfig --region eu-west-1 --name ccf-dev
```

### 4. Install AWS Load Balancer Controller

```bash
cd alb
chmod +x install-alb-controller.sh
./install-alb-controller.sh
```

### 5. Deploy ArgoCD Applications

```bash
cd argocd
chmod +x deploy-argocd-apps.sh
./deploy-argocd-apps.sh
```

### 6. Deploy Applications

```bash
# Applications are deployed automatically via ArgoCD App-of-Apps pattern
# To manually sync:
kubectl get applications -n argocd
argocd app sync ccf-apps
```

## Configuration

### Domain Setup

1. Update `ccfdemo.com` in the Helm values files to your domain
2. Create ACM certificate for your domain
3. Update the certificate ARN in the ingress annotations
4. Configure Route53 to point to the ALB

### Secrets Management

The deployment automatically configures secure secrets management:

1. **AWS Secrets Manager** stores all sensitive data (passwords, API keys, JWT secrets)
2. **External Secrets Operator** syncs secrets from AWS to Kubernetes
3. **IRSA** provides secure pod-level access to AWS Secrets Manager
4. **No hardcoded secrets** - all sensitive data is managed externally

For more details, see [docs/SECRETS-MANAGEMENT.md](docs/SECRETS-MANAGEMENT.md)

## Accessing Services

### ArgoCD

```bash
# Get initial admin password
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d

# Get NLB URL
kubectl get svc argocd-server -n argocd -o jsonpath='{.status.loadBalancer.ingress[0].hostname}'
```

### Setting up ArgoCD with Private GitHub Repository

ArgoCD needs credentials to access private GitHub repositories. 

```bash
# Option 1: Export GitHub token using GitHub CLI
export GITHUB_TOKEN=$(gh auth token)

# Option 2: Set in terraform.tfvars
github_token = "your-github-token"
```

### Application URLs

- CCF UI: https://ccfdemo.com
- CCF API: https://api.ccfdemo.com
- ArgoCD: https://argocd.ccfdemo.com

## Monitoring

```bash
# Check cluster status
kubectl get nodes
kubectl get pods -A

# Check ingresses
kubectl get ingress -A

# Check services
kubectl get svc -A
```

## Cleanup

### Standard Cleanup
```bash
# Destroy all resources
terraform destroy -auto-approve
```

### Force Cleanup (if terraform destroy times out)
If `terraform destroy` fails with timeout errors (common with Load Balancers), use the force cleanup script:

```bash
chmod +x force-cleanup.sh
./force-cleanup.sh
```

This script will:
- Delete all Load Balancers and Target Groups
- Remove Load Balancer Security Groups
- Force delete AWS Secrets Manager secrets
- Remove stuck resources from Terraform state
- Retry terraform destroy with reduced parallelism

### Manual Cleanup Commands
If you need to manually clean specific resources:

```bash
# Delete specific Load Balancers
aws elbv2 describe-load-balancers --region eu-west-1 \
  --query 'LoadBalancers[?contains(DNSName, `k8s-argocd`)].[LoadBalancerArn]' \
  --output text | xargs -I {} aws elbv2 delete-load-balancer --load-balancer-arn {} --region eu-west-1

# Force delete secrets
aws secretsmanager list-secrets --region eu-west-1 \
  --query "SecretList[?contains(Name, 'ccf-dev')].[Name]" \
  --output text | xargs -I {} aws secretsmanager delete-secret \
  --secret-id {} --force-delete-without-recovery --region eu-west-1

# Delete the EKS cluster directly
aws eks delete-cluster --name ccf-dev --region eu-west-1
```

## Important Notes

### AWS Permissions Required

For full deployment including AWS Load Balancer Controller, the AWS profile needs:
- EKS full access
- EC2 full access
- IAM permissions to create policies and attach to roles
- Route53 access for DNS management
- ACM access for certificate management
- ELB/ALB access for load balancers

### DNS Management

DNS records are managed automatically by External DNS:
- Monitors Kubernetes Ingress resources
- Creates/updates Route53 records based on ingress annotations
- No manual DNS configuration required
- TTL set to 300 seconds for quick updates

## Troubleshooting

### EKS Node Issues
```bash
kubectl describe nodes
kubectl get events -A
```

### Application Issues
```bash
kubectl logs -n ccf <pod-name>
kubectl describe pod -n ccf <pod-name>
```

### ALB Issues
```bash
kubectl logs -n kube-system -l app.kubernetes.io/name=aws-load-balancer-controller
```

## Cost Optimization

- Using single NAT Gateway for dev environment
- t3.medium instances for nodes
- Autoscaling configured with min 1, max 4 nodes
- GP3 storage for better price/performance

## Security Notes

- EKS cluster has encryption enabled for secrets
- Private subnets for nodes
- Public access to API server (can be restricted)
- IRSA (IAM Roles for Service Accounts) ready
- Network policies can be added for additional security

## Next Steps

1. Configure proper container registries
2. Set up CI/CD pipelines
3. Configure monitoring (CloudWatch, Prometheus)
4. Set up backup strategies
5. Implement GitOps with ArgoCD
6. Configure auto-scaling policies
7. Set up observability stack


---

N.B:
Get ArgoCD password: kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d

Get secret list: aws secretsmanager list-secrets \
    --region eu-west-1 \
    --query "SecretList[?contains(Name, 'ccf-dev')].[Name, DeletedDate]" \
    --output table
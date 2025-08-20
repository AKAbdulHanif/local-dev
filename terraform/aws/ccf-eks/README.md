# CCF EKS Deployment

This directory contains Terraform and deployment scripts for deploying the CCF (Compliance Configuration Framework) to AWS EKS.

## Architecture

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

## Current Status

✅ **Infrastructure Deployed Successfully**

The following components have been deployed:
- ✅ VPC and networking infrastructure (3 AZs with public/private/database subnets)
- ✅ EKS cluster v1.30 with managed node groups (2 nodes)
- ✅ IAM roles and OIDC provider for IRSA
- ✅ EKS addons (VPC CNI, CoreDNS, kube-proxy, EBS CSI driver)
- ✅ GP3 StorageClass for persistent volumes
- ✅ ArgoCD for GitOps (accessible via NLB)
- ✅ PostgreSQL database (in-cluster with 10Gi storage)
- ✅ ACM certificates for HTTPS (sonny.cloud domain)
- ⚠️ AWS Load Balancer Controller (requires additional IAM permissions)

## Prerequisites

- AWS CLI configured with appropriate credentials
- Terraform >= 1.0
- kubectl
- helm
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
├── argocd/                     # ArgoCD installation and apps
│   ├── install-argocd.sh
│   └── apps/
│       ├── ccf-api-app.yaml
│       └── ccf-ui-app.yaml
└── helm-values/                # Helm values for EKS
    ├── ccf-api-values-eks.yaml
    └── ccf-ui-values-eks.yaml
```

## Quick Start

### 1. Set AWS Profile (Optional)

```bash
# If you have multiple AWS profiles, set the one to use
export AWS_PROFILE=your-profile-name

# Or use the default profile configured in ~/.aws/credentials
```

### 2. Deploy Infrastructure

```bash
# Initialize Terraform
terraform init

# Review the plan
terraform plan

# Apply infrastructure
terraform apply
```

### 3. Configure kubectl

```bash
chmod +x configure-kubectl.sh
./configure-kubectl.sh
```

### 4. Deploy Everything (Automated)

```bash
chmod +x deploy-ccf-to-eks.sh
./deploy-ccf-to-eks.sh
```

## Manual Deployment Steps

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

### 5. Install ArgoCD

```bash
cd argocd
chmod +x install-argocd.sh
./install-argocd.sh
```

### 6. Deploy Applications

```bash
# Using Helm
helm upgrade --install ccf-api <path-to-chart> -f helm-values/ccf-api-values-eks.yaml -n ccf
helm upgrade --install ccf-ui <path-to-chart> -f helm-values/ccf-ui-values-eks.yaml -n ccf

# Or using ArgoCD
kubectl apply -f argocd/apps/
```

## Configuration

### Domain Setup

1. Update `sonny.cloud` in the Helm values files to your domain
2. Create ACM certificate for your domain
3. Update the certificate ARN in the ingress annotations
4. Configure Route53 to point to the ALB

### Secrets Management

For production, use AWS Secrets Manager:

1. Create secrets in AWS Secrets Manager
2. Install External Secrets Operator
3. Configure ExternalSecret resources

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

# Option 2: Run the setup script (will prompt for token)
cd argocd
./setup-repo-credentials.sh
```

### Application URLs

- CCF UI: https://sonny.cloud
- CCF API: https://api.sonny.cloud
- ArgoCD: https://argocd.sonny.cloud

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

```bash
# Destroy all resources
terraform destroy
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

### Current Limitations

Due to IAM permission constraints:
- AWS Load Balancer Controller is commented out in `eks/alb-controller.tf`
- To enable ALB Controller, uncomment the code and ensure proper IAM permissions
- Currently using NLB for ArgoCD instead of ALB ingress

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
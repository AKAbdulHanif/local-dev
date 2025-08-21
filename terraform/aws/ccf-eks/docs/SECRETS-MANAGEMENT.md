# Secrets Management with External Secrets Operator

## Overview

This implementation uses AWS Secrets Manager with External Secrets Operator (ESO) to manage secrets securely in EKS.

## Architecture

```
AWS Secrets Manager → External Secrets Operator → Kubernetes Secrets → Pods
```

## Components

### 1. AWS Secrets Manager (`secrets-manager.tf`)
- Stores the actual secret values
- Provides audit logging and access control
- Supports encryption at rest with KMS

### 2. External Secrets Operator
- Installed via Helm in the `external-secrets` namespace
- Syncs secrets from AWS to Kubernetes every hour
- Uses IRSA for secure AWS authentication

### 3. SecretStore
- Defines how to connect to AWS Secrets Manager
- Uses ServiceAccount with IRSA role

### 4. ExternalSecret Resources
- Define which AWS secrets to sync
- Map AWS secret keys to Kubernetes secret keys
- Auto-refresh every hour

## Secrets Created

| Secret Name | Purpose | Used By |
|------------|---------|---------|
| `ccf-postgresql` | Database password | PostgreSQL, CCF API |
| `ccf-jwt-secret` | JWT signing key | CCF API |
| `ccf-api-config` | API keys and encryption | CCF API |

## How It Works

1. **Terraform creates secrets in AWS Secrets Manager**:
   ```hcl
   resource "aws_secretsmanager_secret" "postgresql" {
     name = "ccf-dev-postgresql-password"
   }
   ```

2. **External Secrets Operator syncs to Kubernetes**:
   ```yaml
   apiVersion: external-secrets.io/v1beta1
   kind: ExternalSecret
   metadata:
     name: ccf-postgresql
   spec:
     secretStoreRef:
       name: aws-secrets-manager
     target:
       name: ccf-postgresql  # Creates K8s secret
   ```

3. **Pods use the Kubernetes secrets**:
   ```yaml
   env:
   - name: DB_PASSWORD
     valueFrom:
       secretKeyRef:
         name: ccf-postgresql
         key: postgres-password
   ```

## Manual Operations

### Force Sync a Secret
```bash
# Annotate the ExternalSecret to force immediate sync
kubectl annotate externalsecret -n ccf ccf-postgresql \
  force-sync=$(date +%s) --overwrite
```

### View Secret Status
```bash
# Check if secrets are synced
kubectl get externalsecrets -n ccf

# View secret sync status
kubectl describe externalsecret ccf-postgresql -n ccf
```

### Update a Secret in AWS
```bash
# Update secret value in AWS Secrets Manager
aws secretsmanager put-secret-value \
  --secret-id ccf-dev-postgresql-password \
  --secret-string "new-password-here" \
  --region eu-west-1

# Wait for sync (or force sync as above)
# Then restart pods to pick up new value
kubectl rollout restart deployment/ccf-api -n ccf
```

## Security Benefits

1. **No secrets in Git**: All sensitive data in AWS Secrets Manager
2. **Audit trail**: AWS CloudTrail logs all secret access
3. **Fine-grained access**: IRSA limits which pods can access secrets
4. **Encryption**: Secrets encrypted at rest in AWS and etcd
5. **Rotation ready**: Can update secrets without code changes

## Troubleshooting

### Secret not syncing
```bash
# Check External Secrets Operator logs
kubectl logs -n external-secrets deployment/external-secrets

# Check SecretStore status
kubectl describe secretstore aws-secrets-manager -n ccf

# Verify IRSA role
kubectl describe sa external-secrets-sa -n ccf
```

### Permission issues
```bash
# Test AWS access from pod
kubectl run aws-cli --rm -it \
  --image=amazon/aws-cli \
  --serviceaccount=external-secrets-sa \
  -n ccf -- \
  secretsmanager get-secret-value \
  --secret-id ccf-dev-postgresql-password \
  --region eu-west-1
```

## Cost Optimization

- AWS Secrets Manager: $0.40/secret/month + $0.05 per 10,000 API calls
- Consider using SSM Parameter Store for non-critical configs (free tier: 10,000 parameters)

## Next Steps

1. Enable secret rotation with Lambda functions
2. Add Prometheus metrics for secret sync status
3. Implement secret versioning for rollback capability
4. Add HashiCorp Vault as alternative backend
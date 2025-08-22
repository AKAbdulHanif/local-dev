#!/bin/bash

# AWS EKS Terraform Cleanup Script
# Run this when terraform destroy times out due to stuck resources

set -e

REGION="eu-west-1"
TERRAFORM_DIR="/Users/sonny/github/ccf/local-dev/terraform/aws/ccf-eks"
CLUSTER_NAME="ccf-dev"

echo "🧹 Starting comprehensive AWS EKS cleanup process..."
echo "================================================"

# Step 1: Delete ALL Load Balancers related to the cluster
echo ""
echo "📍 Step 1: Finding and deleting ALL Load Balancers..."

# Find all load balancers (ArgoCD, ALB controller, etc.)
LB_ARNS=$(aws elbv2 describe-load-balancers \
    --region $REGION \
    --query 'LoadBalancers[?contains(DNSName, `k8s-`) || contains(DNSName, `ccf`)].[LoadBalancerArn]' \
    --output text 2>/dev/null || true)

if [ -n "$LB_ARNS" ]; then
    echo "Found Load Balancers to delete:"
    echo "$LB_ARNS"
    
    while IFS= read -r arn; do
        if [ -n "$arn" ]; then
            echo "  ➤ Deleting Load Balancer: $arn"
            aws elbv2 delete-load-balancer --load-balancer-arn "$arn" --region $REGION 2>/dev/null || true
        fi
    done <<< "$LB_ARNS"
else
    echo "  ✓ No Load Balancers found"
fi

# Step 2: Delete Target Groups
echo ""
echo "📍 Step 2: Finding and deleting Target Groups..."

TG_ARNS=$(aws elbv2 describe-target-groups \
    --region $REGION \
    --query 'TargetGroups[?contains(TargetGroupName, `k8s-`) || contains(TargetGroupName, `ccf`)].[TargetGroupArn]' \
    --output text 2>/dev/null || true)

if [ -n "$TG_ARNS" ]; then
    echo "Found Target Groups to delete:"
    
    while IFS= read -r arn; do
        if [ -n "$arn" ]; then
            echo "  ➤ Deleting Target Group: $arn"
            aws elbv2 delete-target-group --target-group-arn "$arn" --region $REGION 2>/dev/null || true
        fi
    done <<< "$TG_ARNS"
else
    echo "  ✓ No Target Groups found"
fi

# Step 3: Delete Security Groups created by Load Balancers
echo ""
echo "📍 Step 3: Finding and deleting Load Balancer Security Groups..."

SG_IDS=$(aws ec2 describe-security-groups \
    --region $REGION \
    --filters "Name=tag:kubernetes.io/cluster/$CLUSTER_NAME,Values=owned" \
    --query 'SecurityGroups[?contains(GroupName, `k8s-elb`) || contains(GroupName, `k8s-alb`)].[GroupId]' \
    --output text 2>/dev/null || true)

if [ -n "$SG_IDS" ]; then
    echo "Found Security Groups to delete:"
    
    while IFS= read -r sg_id; do
        if [ -n "$sg_id" ]; then
            echo "  ➤ Deleting Security Group: $sg_id"
            # First remove all ingress rules
            aws ec2 revoke-security-group-ingress \
                --group-id "$sg_id" \
                --region $REGION \
                --ip-permissions "$(aws ec2 describe-security-groups --group-ids $sg_id --region $REGION --query 'SecurityGroups[0].IpPermissions')" 2>/dev/null || true
            # Then delete the security group
            aws ec2 delete-security-group --group-id "$sg_id" --region $REGION 2>/dev/null || true
        fi
    done <<< "$SG_IDS"
else
    echo "  ✓ No Load Balancer Security Groups found"
fi

# Step 4: Clean up Secrets Manager secrets
echo ""
echo "📍 Step 4: Cleaning up AWS Secrets Manager..."

SECRETS=$(aws secretsmanager list-secrets \
    --region $REGION \
    --query "SecretList[?contains(Name, 'ccf-dev')].[Name]" \
    --output text 2>/dev/null || true)

if [ -n "$SECRETS" ]; then
    echo "Found secrets to delete:"
    
    while IFS= read -r secret; do
        if [ -n "$secret" ]; then
            echo "  ➤ Force deleting secret: $secret"
            aws secretsmanager delete-secret \
                --secret-id "$secret" \
                --force-delete-without-recovery \
                --region $REGION 2>/dev/null || true
        fi
    done <<< "$SECRETS"
else
    echo "  ✓ No secrets found"
fi

# Wait for AWS resources to be cleaned up
echo ""
echo "⏳ Waiting 30 seconds for AWS resources to be cleaned up..."
sleep 30

# Step 5: Try terraform destroy again with reduced parallelism
echo ""
echo "📍 Step 5: Attempting Terraform destroy with reduced parallelism..."
cd "$TERRAFORM_DIR"

if terraform destroy -auto-approve -parallelism=1 2>/dev/null; then
    echo "✅ Terraform destroy completed successfully!"
    exit 0
else
    echo "⚠️  Terraform destroy still having issues, proceeding to force cleanup..."
fi

# Step 6: Remove problematic resources from Terraform state
echo ""
echo "📍 Step 6: Removing Kubernetes/Helm resources from Terraform state..."

# List all resources that might be problematic
RESOURCES_TO_REMOVE=$(terraform state list 2>/dev/null | grep -E 'helm_release|kubernetes_|aws_lb_|aws_alb_' || true)

if [ -n "$RESOURCES_TO_REMOVE" ]; then
    echo "Removing the following resources from state:"
    echo "$RESOURCES_TO_REMOVE"
    
    while IFS= read -r resource; do
        if [ -n "$resource" ]; then
            echo "  ➤ Removing: $resource"
            terraform state rm "$resource" 2>/dev/null || true
        fi
    done <<< "$RESOURCES_TO_REMOVE"
else
    echo "  ✓ No problematic resources found in state"
fi

# Step 7: Clean up VPC dependencies
echo ""
echo "📍 Step 7: Cleaning up VPC dependencies..."

# Get VPC ID
VPC_ID=$(aws ec2 describe-vpcs \
    --region $REGION \
    --filters "Name=tag:Name,Values=ccf-dev-vpc" \
    --query 'Vpcs[0].VpcId' \
    --output text 2>/dev/null || true)

if [ -n "$VPC_ID" ] && [ "$VPC_ID" != "None" ]; then
    echo "Found VPC: $VPC_ID"
    
    # Delete Network Interfaces
    echo "  ➤ Deleting Network Interfaces..."
    ENI_IDS=$(aws ec2 describe-network-interfaces \
        --region $REGION \
        --filters "Name=vpc-id,Values=$VPC_ID" \
        --query 'NetworkInterfaces[?Status!=`in-use`].[NetworkInterfaceId]' \
        --output text 2>/dev/null || true)
    
    if [ -n "$ENI_IDS" ]; then
        while IFS= read -r eni_id; do
            if [ -n "$eni_id" ]; then
                echo "    Deleting ENI: $eni_id"
                aws ec2 delete-network-interface --network-interface-id "$eni_id" --region $REGION 2>/dev/null || true
            fi
        done <<< "$ENI_IDS"
    fi
    
    # Delete NAT Gateways
    echo "  ➤ Deleting NAT Gateways..."
    NAT_IDS=$(aws ec2 describe-nat-gateways \
        --region $REGION \
        --filter "Name=vpc-id,Values=$VPC_ID" "Name=state,Values=available" \
        --query 'NatGateways[].NatGatewayId' \
        --output text 2>/dev/null || true)
    
    if [ -n "$NAT_IDS" ]; then
        while IFS= read -r nat_id; do
            if [ -n "$nat_id" ]; then
                echo "    Deleting NAT Gateway: $nat_id"
                aws ec2 delete-nat-gateway --nat-gateway-id "$nat_id" --region $REGION 2>/dev/null || true
            fi
        done <<< "$NAT_IDS"
        echo "    Waiting for NAT Gateways to delete..."
        sleep 60
    fi
    
    # Release Elastic IPs
    echo "  ➤ Releasing Elastic IPs..."
    EIP_IDS=$(aws ec2 describe-addresses \
        --region $REGION \
        --filters "Name=tag:Name,Values=ccf-dev-*" \
        --query 'Addresses[].AllocationId' \
        --output text 2>/dev/null || true)
    
    if [ -n "$EIP_IDS" ]; then
        while IFS= read -r eip_id; do
            if [ -n "$eip_id" ]; then
                echo "    Releasing EIP: $eip_id"
                aws ec2 release-address --allocation-id "$eip_id" --region $REGION 2>/dev/null || true
            fi
        done <<< "$EIP_IDS"
    fi
    
    # Delete ALL Security Groups in the VPC (except default)
    echo "  ➤ Cleaning up ALL Security Groups in VPC..."
    ALL_SG_IDS=$(aws ec2 describe-security-groups \
        --region $REGION \
        --filters "Name=vpc-id,Values=$VPC_ID" \
        --query "SecurityGroups[?GroupName!='default'].GroupId" \
        --output text 2>/dev/null || true)
    
    if [ -n "$ALL_SG_IDS" ]; then
        # First, remove all rules from security groups
        echo "    Removing all security group rules..."
        while IFS= read -r sg_id; do
            if [ -n "$sg_id" ]; then
                # Get and revoke all ingress rules
                INGRESS_RULES=$(aws ec2 describe-security-groups --group-ids "$sg_id" --region $REGION --query 'SecurityGroups[0].IpPermissions' 2>/dev/null || echo "[]")
                if [ "$INGRESS_RULES" != "[]" ] && [ "$INGRESS_RULES" != "null" ]; then
                    aws ec2 revoke-security-group-ingress --group-id "$sg_id" --region $REGION --ip-permissions "$INGRESS_RULES" 2>/dev/null || true
                fi
                
                # Get and revoke all egress rules
                EGRESS_RULES=$(aws ec2 describe-security-groups --group-ids "$sg_id" --region $REGION --query 'SecurityGroups[0].IpPermissionsEgress' 2>/dev/null || echo "[]")
                if [ "$EGRESS_RULES" != "[]" ] && [ "$EGRESS_RULES" != "null" ]; then
                    aws ec2 revoke-security-group-egress --group-id "$sg_id" --region $REGION --ip-permissions "$EGRESS_RULES" 2>/dev/null || true
                fi
            fi
        done <<< "$ALL_SG_IDS"
        
        # Now delete all security groups
        echo "    Deleting security groups..."
        while IFS= read -r sg_id; do
            if [ -n "$sg_id" ]; then
                echo "      Deleting Security Group: $sg_id"
                aws ec2 delete-security-group --group-id "$sg_id" --region $REGION 2>/dev/null || true
            fi
        done <<< "$ALL_SG_IDS"
    fi
    
    # Delete Internet Gateway
    echo "  ➤ Detaching and deleting Internet Gateway..."
    IGW_ID=$(aws ec2 describe-internet-gateways \
        --region $REGION \
        --filters "Name=attachment.vpc-id,Values=$VPC_ID" \
        --query 'InternetGateways[0].InternetGatewayId' \
        --output text 2>/dev/null || true)
    
    if [ -n "$IGW_ID" ] && [ "$IGW_ID" != "None" ]; then
        echo "    Detaching IGW: $IGW_ID from VPC: $VPC_ID"
        aws ec2 detach-internet-gateway --internet-gateway-id "$IGW_ID" --vpc-id "$VPC_ID" --region $REGION 2>/dev/null || true
        echo "    Deleting IGW: $IGW_ID"
        aws ec2 delete-internet-gateway --internet-gateway-id "$IGW_ID" --region $REGION 2>/dev/null || true
    fi
else
    echo "  ✓ No VPC found or already deleted"
fi

# Step 8: Final terraform destroy
echo ""
echo "📍 Step 8: Final Terraform destroy attempt..."
if terraform destroy -auto-approve; then
    echo ""
    echo "✅ Cleanup completed successfully!"
else
    echo ""
    echo "⚠️  Some resources may still remain. Check AWS Console for:"
    echo "  • EKS Cluster: $CLUSTER_NAME"
    echo "  • VPC and Subnets"
    echo "  • Security Groups"
    echo "  • Route Tables"
    echo ""
    echo "You can manually delete the EKS cluster with:"
    echo "  aws eks delete-cluster --name $CLUSTER_NAME --region $REGION"
fi

echo ""
echo "🎯 Cleanup process completed!"
echo ""
echo "Next steps:"
echo "1. Verify all resources are deleted in AWS Console"
echo "2. Run 'terraform state list' to check if state is clean"
echo "3. When ready to redeploy, run: ./deploy-demo.sh"
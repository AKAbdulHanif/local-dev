#!/bin/bash
set -e

echo "Setting up DNS for ArgoCD..."
echo "============================="

# Get the ALB hostname from the ingress
ALB_HOSTNAME=$(kubectl get ingress argocd-server -n argocd -o jsonpath='{.status.loadBalancer.ingress[0].hostname}')

if [ -z "$ALB_HOSTNAME" ]; then
    echo "Error: Could not get ALB hostname from ingress"
    exit 1
fi

echo "ALB Hostname: $ALB_HOSTNAME"

# Create Route53 A record using AWS CLI
echo ""
echo "Creating Route53 A record for argocd.ccfdemo.com..."

# Get the hosted zone ID
ZONE_ID=$(aws route53 list-hosted-zones-by-name --query "HostedZones[?Name=='ccfdemo.com.'].Id" --output text | cut -d'/' -f3)

if [ -z "$ZONE_ID" ]; then
    echo "Error: Could not find hosted zone for ccfdemo.com"
    exit 1
fi

echo "Hosted Zone ID: $ZONE_ID"

# Create the change batch JSON
cat > /tmp/route53-change.json <<EOF
{
  "Changes": [
    {
      "Action": "UPSERT",
      "ResourceRecordSet": {
        "Name": "argocd.ccfdemo.com",
        "Type": "A",
        "AliasTarget": {
          "HostedZoneId": "Z32O12XQLNTSW2",
          "DNSName": "dualstack.$ALB_HOSTNAME",
          "EvaluateTargetHealth": false
        }
      }
    }
  ]
}
EOF

# Apply the change
echo "Applying Route53 change..."
CHANGE_ID=$(aws route53 change-resource-record-sets --hosted-zone-id $ZONE_ID --change-batch file:///tmp/route53-change.json --query 'ChangeInfo.Id' --output text)

echo "Change ID: $CHANGE_ID"

# Wait for the change to propagate
echo "Waiting for DNS change to propagate..."
aws route53 wait resource-record-sets-changed --id $CHANGE_ID

echo ""
echo "✅ DNS configuration complete!"
echo ""
echo "ArgoCD should now be accessible at:"
echo "https://argocd.ccfdemo.com"
echo ""
echo "To get the admin password, run:"
echo "kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath=\"{.data.password}\" | base64 -d"
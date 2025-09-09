#!/bin/bash
set -e

echo "🚀 Deploying ArgoCD Applications"
echo "================================="

# Check if ArgoCD is installed and ready
echo "Checking ArgoCD status..."
if ! kubectl get pods -n argocd -l app.kubernetes.io/name=argocd-server --no-headers 2>/dev/null | grep -q "Running"; then
    echo "❌ ArgoCD server is not running. Checking installation..."
    if ! kubectl get namespace argocd &>/dev/null; then
        echo "❌ ArgoCD namespace doesn't exist. Please run the main deployment script first."
        exit 1
    fi
fi

# Check if ArgoCD pods are ready (excluding Completed jobs)
READY_PODS=$(kubectl get pods -n argocd --no-headers 2>/dev/null | grep -v "Completed" | grep -c "Running" || echo "0")
TOTAL_PODS=$(kubectl get pods -n argocd --no-headers 2>/dev/null | grep -v "Completed" | wc -l | tr -d ' ' || echo "0")

if [ "$READY_PODS" -eq 0 ]; then
    echo "⚠ No ArgoCD pods are running"
    echo "Checking for issues..."
    kubectl get pods -n argocd
    exit 1
elif [ "$READY_PODS" != "$TOTAL_PODS" ]; then
    echo "⚠ ArgoCD is not fully ready ($READY_PODS/$TOTAL_PODS pods running)"
    echo "Waiting for ArgoCD to be ready (ignoring init containers and completed jobs)..."
    # Wait only for the main pods, not init containers
    kubectl wait --for=condition=Ready pod -l app.kubernetes.io/part-of=argocd -n argocd --timeout=60s || true
fi

echo "✓ ArgoCD is ready"

# Get the directory where this script is located
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"

# Apply the App-of-Apps pattern
echo ""
echo "Deploying ArgoCD App-of-Apps..."
kubectl apply -f "$SCRIPT_DIR/apps/app-of-apps.yaml"

# Apply any other ArgoCD applications
if [ -d "$SCRIPT_DIR/apps" ]; then
    echo "Applying all ArgoCD applications..."
    kubectl apply -f "$SCRIPT_DIR/apps/"
fi

# Get ArgoCD password and URL
echo ""
echo "Getting ArgoCD access information..."
ARGOCD_PASSWORD=$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" 2>/dev/null | base64 -d)

# Get ArgoCD URL - Check Ingress first (internet-facing ALB), then fallback to service
echo "Getting ArgoCD URL..."
ARGOCD_URL=""

# First try to get the Ingress ALB (internet-facing)
INGRESS_URL=$(kubectl get ingress argocd-server -n argocd -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null)
if [ -n "$INGRESS_URL" ]; then
    ARGOCD_URL="$INGRESS_URL"
    echo "ArgoCD URL (via Ingress): https://$ARGOCD_URL"
else
    # Fallback to LoadBalancer service
    for i in {1..10}; do
        ARGOCD_URL=$(kubectl get svc argocd-server -n argocd -o jsonpath='{.status.loadBalancer.ingress[0].hostname}' 2>/dev/null)
        if [ -n "$ARGOCD_URL" ]; then
            echo "ArgoCD URL (via Service): http://$ARGOCD_URL"
            break
        fi
        echo "Waiting for LoadBalancer... (attempt $i/10)"
        sleep 5
    done
fi

if [ -z "$ARGOCD_URL" ]; then
    echo "⚠️  ArgoCD URL not available yet. Use port-forward instead:"
    echo "    kubectl port-forward svc/argocd-server -n argocd 8080:443"
    echo "    Then access: http://localhost:8080"
    ARGOCD_URL="<pending>"
fi

echo ""
echo "✅ ArgoCD Applications Deployed!"
echo "================================"
if [ -n "$INGRESS_URL" ]; then
    echo "ArgoCD URL: https://$ARGOCD_URL"
else
    echo "ArgoCD URL: http://$ARGOCD_URL"
fi
echo "Username: admin"
echo "Password: $ARGOCD_PASSWORD"
echo ""
echo "To check application status:"
echo "kubectl get applications -n argocd"
echo ""
echo "To sync all applications:"
echo "argocd app sync -l argocd.argoproj.io/instance=ccf-apps --server $ARGOCD_URL --insecure"
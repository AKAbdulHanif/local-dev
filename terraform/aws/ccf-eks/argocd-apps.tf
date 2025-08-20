# ArgoCD App-of-Apps pattern
# This creates a single ArgoCD application that manages all other applications

resource "kubernetes_manifest" "argocd_app_of_apps" {
  manifest = {
    apiVersion = "argoproj.io/v1alpha1"
    kind       = "Application"
    metadata = {
      name      = "ccf-apps"
      namespace = "argocd"
      finalizers = [
        "resources-finalizer.argocd.argoproj.io"
      ]
    }
    spec = {
      project = "default"
      source = {
        repoURL        = "https://github.com/compliance-framework/local-dev.git"
        targetRevision = "eks-deployment"
        path           = "terraform/aws/ccf-eks/argocd/applications"
      }
      destination = {
        server    = "https://kubernetes.default.svc"
        namespace = "argocd"
      }
      syncPolicy = {
        automated = {
          prune     = true
          selfHeal  = true
          allowEmpty = false
        }
        syncOptions = [
          "CreateNamespace=true"
        ]
        retry = {
          limit = 5
          backoff = {
            duration    = "5s"
            factor      = 2
            maxDuration = "3m"
          }
        }
      }
    }
  }

  depends_on = [
    helm_release.argocd,
    kubernetes_secret.argocd_github_repo
  ]
}

# Configure ArgoCD with GitHub credentials
resource "kubernetes_secret" "argocd_github_repo" {
  metadata {
    name      = "repo-compliance-framework"
    namespace = "argocd"
    labels = {
      "argocd.argoproj.io/secret-type" = "repository"
    }
  }

  data = {
    type     = "git"
    url      = "https://github.com/compliance-framework/local-dev.git"
    password = var.github_token
    username = "not-used"  # For token auth, username is ignored
  }

  depends_on = [helm_release.argocd]
}

# Variable for GitHub token
variable "github_token" {
  description = "GitHub personal access token for ArgoCD to access private repos"
  type        = string
  sensitive   = true
}
# The help target prints out all targets with their descriptions organized
# beneath their categories. The categories are represented by '##@' and the
# target descriptions by '##'. The awk commands is responsible for reading the
# entire set of makefiles included in this invocation, looking for lines of the
# file as xyz: ## something, and then pretty-format the target and help. Then,
# if there's a line with ##@ something, that gets pretty-printed as a category.
# More info on the usage of ANSI catalog characters for terminal formatting:
# https://en.wikipedia.org/wiki/ANSI_escape_code#SGR_parameters
# More info on the awk command:
# http://linuxcommand.org/lc3_adv_awk.php

##@ Help
help: ## Display this concise help, ie only the porcelain target
	@awk 'BEGIN {FS = ":.*##"; printf "\033[1mUsage\033[0m\n  make \033[36m<target>\033[0m\n"} /^[a-zA-Z_0-9-]+:.*?##/ { printf "  \033[36m%-30s\033[0m %s\n", $$1, $$2 } /^##@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) } ' $(MAKEFILE_LIST)

help-all: ## Display all help items, ie including plumbing targets
	@awk 'BEGIN {FS = ":.*#"; printf "\nUsage:\n  make \033[36m<target>\033[0m\n"} /^[a-zA-Z_0-9-]+:.*?#/ { printf "  \033[36m%-25s\033[0m %s\n", $$1, $$2 } /^#@/ { printf "\n\033[1m%s\033[0m\n", substr($$0, 5) } ' $(MAKEFILE_LIST)

## Set up environment at start
-include .env

## Kubernetes
K8S_NAMESPACE=ccf

## DOCKER COMPOSE
COMPOSE_COMMAND ?= podman-compose
export COMPOSE_COMMAND

##@ Demo
demo-go-check-all:    check-tools docker-check aws-check-creds azure-check-creds github-check-creds  # Check and set up creds before setting up demo
demo-go-check-aws:    check-tools docker-check aws-check-creds                                       # Check and set up creds before setting up AWS demo
demo-go-check-azure:  check-tools docker-check azure-check-creds                                     # Check and set up creds before setting up Azure demo
demo-go-check-github: check-tools docker-check github-check-creds                                    # Check and set up creds before setting up github demo
demo-go-check-ubuntu: check-tools docker-check                                                       # Check and set up creds before setting up ubuntu demo

demo-recreate-all:    demo-destroy-all demo-up-all                                                   ## Tear down whole demo, then bring up
demo-recreate-aws:    demo-destroy-aws demo-up-aws                                                   ## Tear down AWS demo, then bring up
demo-recreate-free:   demo-destroy-free demo-up-free                                                 ## Tear down free demo, then bring up

demo-destroy-all:     demo-go-check-all compose-destroy aws-tf-destroy azure-tf-destroy              ## Tear down whole demo
demo-destroy-aws:     demo-go-check-aws demo-go-check-github compose-destroy aws-tf-destroy          ## Tear down AWS demo
demo-destroy-free:    compose-destroy                                                                ## Tear down free demo

demo-up-all:          demo-go-check-all aws-tf azure-tf compose-up-all demo-up-load                  ## Start up demo
demo-up-aws:          demo-go-check-aws demo-go-check-github aws-tf compose-up-aws demo-up-load      ## Start up AWS demo, and free
demo-up-free:         demo-go-check-github compose-up-free demo-up-load                              ## Start up demo, just stuff that doesn't cost money
demo-up-todo:         demo-go-check-github compose-up-todo## Start up demo for todo App (DO178c)
	DASHBOARD_NAME="demo-data/do178c_dashboards.json" make demo-up-load
demo-up-load:         check-db-up create-user load-data load-dashboards

demo-status:                                                                                         ## Report on status of demo
	@if docker ps | grep compose-api-1 | grep -q Up; then echo "up"; else echo "down"; fi

demo-run-specific:                                                                                   ## Run a specific version of the demo
	@./scripts/run-specific.sh

#demo-up-azure:        demo-go-check-azure azure-tf compose-up-azure demo-up-load                    # Start up demo, just Azure, deprecated (expensive, but included in 'all')

##@ Development
compose-restart: compose-down-all compose-up-all ## Tear down environment and setup new one (preserves volumes)

compose-destroy: docker-check                    ## Tear down environment and destroy volumes
	@COMPOSE_COMMAND="$(COMPOSE_COMMAND)" ./scripts/do destroy_all

compose-down-all: docker-check                   ## Bring down environment
	@COMPOSE_COMMAND="$(COMPOSE_COMMAND)" ./scripts/do stop_all

compose-down-common: build                            # Bring down common
	@COMPOSE_COMMAND="$(COMPOSE_COMMAND)" ./scripts/do stop_common

compose-down-api: build                            # Bring down api
	@COMPOSE_COMMAND="$(COMPOSE_COMMAND)" ./scripts/do stop_api

compose-down-aws: build                            # Bring down AWS
	@COMPOSE_COMMAND="$(COMPOSE_COMMAND)" ./scripts/do stop_aws

compose-down-free: build                            # Bring down free providers
	@COMPOSE_COMMAND="$(COMPOSE_COMMAND)" ./scripts/do stop_free

compose-up-all: build                            ## Bring everything up
	@COMPOSE_COMMAND="$(COMPOSE_COMMAND)" ./scripts/do start_all

compose-up-common: build                            # Bring up common
	@COMPOSE_COMMAND="$(COMPOSE_COMMAND)" ./scripts/do start_common

compose-up-api: build                            # Bring up api
	@COMPOSE_COMMAND="$(COMPOSE_COMMAND)" ./scripts/do start_api

compose-up-aws: build                            # Bring up AWS
	@COMPOSE_COMMAND="$(COMPOSE_COMMAND)" ./scripts/do start_aws_and_free

compose-up-free: build                            # Bring up free providers
	@COMPOSE_COMMAND="$(COMPOSE_COMMAND)" ./scripts/do start_free

compose-up-todo: build                            # Bring up free providers
	@COMPOSE_COMMAND="$(COMPOSE_COMMAND)" ./scripts/do start_todo

compose-pull: docker-check                   # Update all local images
	@COMPOSE_COMMAND="$(COMPOSE_COMMAND)" ./scripts/do pull

common-only-restart: compose-down-common compose-up-common    # Restart common services only
api-only-restart:    compose-down-api compose-up-api          # Restart common services and api only

build: docker-check                          ## Build images
	@COMPOSE_COMMAND="$(COMPOSE_COMMAND)" ./scripts/do build


#@ Load data
load-data:     ## Load OSCAL content into the demo
	@echo "================================================================================"
	@echo "Loading OSCAL content... (duplicate errors are OK)"
	@./scripts/load-data.sh
	@echo "... loading OSCAL content done"   ## Load all the data in for the demo

#@ Export dashboards
export-dashboards:   ## Export dashboards from the demo
	@echo "================================================================================"
	@echo "Exporting dashboards... "
	@./scripts/export-dashboards.sh
	@echo "... exporting dashboards done"   ## Load all the data in for the demo

#@ Load dashboards
load-dashboards:   ## Load dashboards into the demo
	@echo "================================================================================"
	@echo "Loading dashboards... (duplicate errors are OK)"
	@./scripts/load-dashboards.sh
	@echo "... loading dashboards done"   ## Load all the data in for the demo

#@ Create user
create-user:   ## Create a CCF user for the demo
	@echo "================================================================================"
	@echo "Creating CCF user... (duplicate errors are OK)"
	@./scripts/create-user.sh
	@echo "\033[1mCCF User: username=admin@example.com password=password\033[0m"
	@echo "... creating CCF user done"   ## Load all the data in for the demo

#@  Pre-flight checks
check-tools:                               # Checks that needed programs are available
	@/bin/echo -n "Checking installed tools..."
	@if ! command -v jq &>/dev/null;  then echo "❌ ERROR: jq must be installed.";  exit 1; else /bin/echo -n ' jq installed...';      fi
	@if ! command -v aws &>/dev/null; then echo "❌ ERROR: aws must be installed."; exit 1; else /bin/echo -n ' aws installed...'; fi
	@if ! command -v az &>/dev/null;  then echo "❌ ERROR: az must be installed.";  exit 1; else /bin/echo -n ' az installed...';  fi
	@echo "\r\033[79C""✅"

docker-check:                                # Check docker command works
	@/bin/echo -n "Checking compose command: $$COMPOSE_COMMAND..."
	@if eval $$COMPOSE_COMMAND ls >/dev/null 2>&1 || podman-info >/dev/null 2>&1; then \
		true; \
	else \
		echo ""; \
		echo '================================================================================'; \
		echo 'Docker should be running (is it?) and the compose command set up, eg:\n\nexport COMPOSE_COMMAND="docker compose"; source <(grep '"'"'^[A-Z_]'"'"' .env | sed '"'"'s/^/export /'"'"')\n'; \
		echo '================================================================================'; \
		exit 1; \
	fi
	@echo "\r\033[79C""✅"

init-env: github-init-env aws-init-env azure-init-env        # Ensure the .env file is set up for use with dummy values

#@  AWS setup
aws-init-env:                                # Ensure the .env file is set up for use with dummy values for AWS
	@for var in AWS_REGION AWS_ACCESS_KEY_ID AWS_SECRET_ACCESS_KEY AWS_SESSION_TOKEN; do grep -q "^$$var=" .env || echo "$$var=" >> .env; done

aws-check-creds: aws-init-env         # Check AWS credentials exist
	@/bin/echo -n "Checking AWS credentials..."
	@./scripts/aws-check-creds.sh
	@echo "\r\033[79C""✅"

aws-get-sts: aws-init-env                         # Update .env file with aws details
	@/bin/echo -n "Getting AWS creds by running 'aws sts get-session-token' ..."
	@(aws sts get-session-token --profile ccf-demo-1 --duration-seconds 129600 || exit) | tee | grep -E '(Key|Token)' | sed 's/^[^"]*"\([a-zA-Z]*\)": "\([^"]*\)",/\1=\2/' | sed 's/AccessKeyId/AWS_ACCESS_KEY_ID/;s/SecretAccessKey/AWS_SECRET_ACCESS_KEY/;s/SessionToken/AWS_SESSION_TOKEN/' | while IFS='=' read -r key value; do sed -i.bak "s|^$$key=.*|$$key=$$value|" .env; done
	@echo "\r\033[79C""✅"
	@echo "Now run:\n\nsource <(grep '^[A-Z_]' .env | sed 's/^/export /')\n\nand re-run your original makefile command"

#@  Azure setup
azure-init-env:                                     # Ensure the .env file is set up for use with dummy values for Azure
	@for var in AZURE_SUBSCRIPTION_ID AZURE_CLIENT_SECRET AZURE_CLIENT_ID AZURE_TENANT_ID; do grep -q "^$$var=" .env || echo "$$var=" >> .env; done

azure-check-tools:
	@/bin/echo -n "Checking az..."
	@if ! command -v az &>/dev/null; then \
		echo "❌ ERROR: az needs installing."; \
		exit 1; \
	else \
		echo "\r\033[79C""✅"; \
	fi

azure-check-subscription-id: azure-check-tools
	@/bin/echo -n "Checking Azure subscription..."
	@if [ -z "$$AZURE_SUBSCRIPTION_ID" ]; then \
		echo "Azure subscription ID not set: Please set AZURE_SUBSCRIPTION_ID in the '.env' file."; \
		exit 1; \
	fi
	@if [ "$$AZURE_SUBSCRIPTION_ID" != "$$(az account show --query id --output tsv)" ]; then \
		echo "AZURE_SUBSCRIPTION_ID different from output of: az account show --query id --output tsv"; \
		exit 1; \
	fi
	@echo "\r\033[79C""✅"

azure-check-creds: azure-check-subscription-id azure-check-tools azure-create-service-principal
	@/bin/echo -n "Checking Azure credentials..."
	@if [ -z "$$AZURE_CLIENT_ID" ] || [ -z "$$AZURE_CLIENT_SECRET" ] || [ -z "$$AZURE_TENANT_ID" ] || [ -z "$$AZURE_SUBSCRIPTION_ID" ]; then \
		echo "Azure credentials not set. Run\n\n\tmake azure-create-service-principal\n\nbefore retrying."; \
		exit 1; \
	fi
	@echo "\r\033[79C""✅"

azure-create-service-principal: azure-init-env azure-check-subscription-id   # Get Azure creds (requires AZURE_SUBSCRIPTION_ID in env)
	@/bin/echo -n "Getting Azure creds and updating .env file..."
	@./scripts/azure-create-service-principal.sh
	@echo "\r\033[79C""✅"

#@  Minikube setup
minikube-check-tools:                        # Check tools are available for running kube locally
	@if ! command -v minikube &>/dev/null || ! command -v kubectl &>/dev/null; then \
		echo "❌ ERROR: Both minikube and kubectl must be installed."; \
		exit 1; \
	else \
		echo "✅ All required tools (minikube and kubectl) are installed."; \
	fi

#@  GitHub setup
github-init-env:                                # Ensure the .env file is set up for use with dummy values for GitHub
	@for var in CCF_PLUGINS_DEPENDABOT_CONFIG_TOKEN CCF_PLUGINS_GITHUB_CONFIG_TOKEN; do grep -q "^$$var=" .env || echo "$$var=" >> .env; done

github-check-creds:
	@/bin/echo -n "Checking github access..."
	@./scripts/check-github.sh
	@echo "\r\033[79C""✅"


#@  AWS terraform
aws-tf: aws-check-creds                      # Set up Terraform for aws
	@pushd ./terraform/aws && terraform init; \
	if [ $$? -ne 0 ]; then \
		echo "Terraform init failed. Exiting."; \
		exit 1; \
	fi
	@pushd ./terraform/aws && terraform plan -out tfplan; \
	if [ $$? -ne 0 ]; then \
		echo "Terraform plan failed. Exiting."; \
		exit 1; \
	fi
	@pushd ./terraform/aws && terraform apply -auto-approve tfplan

aws-tf-destroy: aws-check-creds              # Destroy Terraform for aws
	@pushd ./terraform/aws && terraform init; \
	if [ $$? -ne 0 ]; then \
		echo "AWS Terraform init failed. Exiting."; \
		exit 1; \
	fi
	@pushd ./terraform/aws && terraform apply -destroy -auto-approve; \
	if [ $$? -ne 0 ]; then \
		echo "AWS Terraform destroy failed. Exiting."; \
		exit 1; \
	fi

#@  Azure terraform
azure-tf:  # Set up Terraform for Azure
	@pushd ./terraform/azure && \
	terraform init -input=false && \
	terraform plan -input=false -var "subscription_id=${AZURE_SUBSCRIPTION_ID}" -var "tenant_id=${AZURE_TENANT_ID}" -out tfplan && \
	terraform apply -auto-approve tfplan; \
	popd

azure-tf-destroy:    # Destroy Terraform for Azure
	@pushd ./terraform/azure && terraform init; \
	if [ $$? -ne 0 ]; then \
		echo "Azure Terraform init failed. Exiting."; \
		exit 1; \
	fi
	@pushd ./terraform/azure && terraform apply -input=false -var "subscription_id=${AZURE_SUBSCRIPTION_ID}" -var "tenant_id=${AZURE_TENANT_ID}" -destroy -auto-approve; \
	if [ $$? -ne 0 ]; then \
		echo "Azure Terraform destroy failed. Exiting."; \
		exit 1; \
	fi

##@ Kubernetes
minikube-run: minikube-check-tools           ## Start up minikube
	@minikube status -f='{{.Host}}' | grep Running >/dev/null 2>&1 || minikube start --driver=docker --network=bridged --extra-config=kubelet.enable-debugging-handlers=true

kubernetes-ns: minikube-run                  ## Create minikube namespace
	@kubectl get ns | grep $(K8S_NAMESPACE) >/dev/null 2>&1 || kubectl create namespace $(K8S_NAMESPACE)

# Deploy kubernetes resources
kubernetes-agent-deployment: kubernetes-ns   ## Deploy agent to Kubernetes
	@echo "Applying perms and agent/plugins"
	@kubectl apply -n $(K8S_NAMESPACE) -f ./demo-agents/versions/k8s-native/cluster-role.yaml
	@kubectl apply -n $(K8S_NAMESPACE) -f ./demo-agents/versions/k8s-native/cluster-role-binding.yaml
	@kubectl apply -n $(K8S_NAMESPACE) -f ./demo-agents/versions/k8s-native/deployment.yaml

##@ Debug
print-env:                                   # Prints environment (for debug)
	@env
	@exit 1

access-db:   ## Access Postgres database
	@docker exec -ti postgres-db psql -Upostgres ccf

access-db-container:   ## Access Postgres database
	@echo "To access db: psql -Upostgres ccf"
	@docker exec -ti postgres-db bash

check-db-up:    ## Check that db is up and running
	@scripts/check-db-up.sh

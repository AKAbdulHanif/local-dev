    @echo "================================================================================"
    @echo "\033[1mIf you see an ERROR with insufficient permissions, try 'az login' and choose the correct subscription\033[0m"
    @echo "================================================================================"
    @az ad sp create-for-rbac \
        --name terraform-sp-$(USER) \
        --role Contributor \
        --scopes /subscriptions/$(AZURE_SUBSCRIPTION_ID) | \
            grep -E "(appId|password|tenant)" | \
            sed 's/",/"/' | \
            sed 's/^[^"]*"\([a-zA-Z]*\)": "\([^"]*\)"/\1=\2/' | \
            sed 's/appId/AZURE_CLIENT_ID/;s/password/AZURE_CLIENT_SECRET/;s/tenant/AZURE_TENANT_ID/' | \
            while IFS='=' read -r key value; do sed -i.bak "s|^$$key=.*|$$key=$$value|" .env; done

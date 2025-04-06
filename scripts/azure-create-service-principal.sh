TMPFILE="$(mktemp)"
az ad sp create-for-rbac --name terraform-sp-$USER --role Contributor --scopes /subscriptions/$AZURE_SUBSCRIPTION_ID > "${TMPFILE}" 2>&1

if grep ERROR "$TMPFILE"
then
	echo "Try 'az login' and choose the correct subscription"
	exit 1
fi

grep -E "(appId|password|tenant)" "${TMPFILE}" | sed 's/",/"/' | sed 's/^[^"]*"\([a-zA-Z]*\)": "\([^"]*\)"/\1=\2/' | sed 's/appId/AZURE_CLIENT_ID/;s/password/AZURE_CLIENT_SECRET/;s/tenant/AZURE_TENANT_ID/' | while IFS='=' read -r key value; do sed -i.bak "s|^$key=.*|$key=$value|" .env; done

rm -f "${TMPFILE}"

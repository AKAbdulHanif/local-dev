# Don't put a hashbang here!

AUTH_TOKEN=$(curl -s  --header "Content-Type: application/json" --request POST --data "{\"email\": \"test@example.com\", \"password\": \"$CCF_USER_PASSWORD\"}" localhost:8080/api/auth/login | jq -r ".data.auth_token")

while ! curl -s --request POST --url http://localhost:8080/api/oscal/system-security-plans --header 'Content-Type: application/json' --header "Authorization: Bearer $AUTH_TOKEN" -d @./oscal-content/system-security-plans/FedRampSystemSecurityPlan.json > /dev/null 2>&1
do
	sleep 10
done

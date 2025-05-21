# Don't put a hashbang here!

while ! curl --request POST --url http://localhost:8080/api/oscal/catalogs --header 'Content-Type: application/json' -d @./oscal-content/catalogs/SAMA_CSF_1.0_catalog.json > /dev/null 2>&1
do
	sleep 10
done
while ! curl --request POST --url http://localhost:8080/api/oscal/catalogs --header 'Content-Type: application/json' -d @./oscal-content/catalogs/SAMA_ITGF_1.0_catalog.json > /dev/null 2>&1
do
	sleep 10
done
while ! curl --request POST --url http://localhost:8080/api/oscal/catalogs --header 'Content-Type: application/json' -d @./oscal-content/catalogs/NIST_SP-800-53_rev5_catalog.json > /dev/null 2>&1
do
	sleep 10
done
while ! curl -s --request POST --url http://localhost:8080/api/oscal/catalogs --header 'Content-Type: application/json' -d @./oscal-content/catalogs/NIST_SP-800_218_catalog.json > /dev/null 2>&1
do
	sleep 10
done
while ! curl -s --request POST --url http://localhost:8080/api/oscal/catalogs --header 'Content-Type: application/json' -d @./oscal-content/catalogs/OWASP_DSOMM_3.28.2.json > /dev/null 2>&1
do
	sleep 10
done

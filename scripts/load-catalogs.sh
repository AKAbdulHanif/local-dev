#!/bin/bash

if ! curl --request POST --url http://localhost:8080/api/catalogs --header 'Content-Type: multipart/form-data' --form file=@./catalogs/SAMA_CSF_1.0_catalog.json | grep -v '^{"data"'
then
	echo $?
fi
if ! curl --request POST --url http://localhost:8080/api/catalogs --header 'Content-Type: multipart/form-data' --form file=@./catalogs/SAMA_ITGF_1.0_catalog.json | grep -v '^{"data"'
then
	echo $?
fi
if ! curl --request POST --url http://localhost:8080/api/catalogs --header 'Content-Type: multipart/form-data' --form file=@./catalogs/NIST_SP-800-53_rev5_catalog.json | grep -v '^{"data"'
then
	echo $?
fi

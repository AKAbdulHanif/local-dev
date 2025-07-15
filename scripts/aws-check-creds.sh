#!/bin/bash

if ! aws sts get-caller-identity >/dev/null 2>&1; then
    echo "'aws sts get-caller-identity' was not run successfully, running 'make aws-get-sts'"
    make aws-get-sts
    exit 1
fi
if [[ $AWS_REGION == "" ]]
then
	echo "AWS_REGION is not set. Please ensure it is set in the '.env' file and run:\n\nsource <(grep '^[A-Z_]' .env | sed 's/^/export /')"
	exit 1
fi

#!/bin/bash

set -e

CCF_PASSWORD=$(./hack/local-shared/do exec configuration-service ./configuration-service users add -e test@example.com -f Test -l User 2>&1 | grep -E '^\s*[\{\[]' |  jq -r 'select(.password != null) | .password')

if [ -z "$CCF_PASSWORD" ]; then
    exit 1
else
    echo "$CCF_PASSWORD"
fi

#!/bin/bash
cd "$(dirname "$0")/../.." || exit 1
if [[ $COMPOSE_COMMAND =~ ^docker.* ]]
then
        COMPOSE_COMMAND="${COMPOSE_COMMAND}" ./hack/local-shared/do exec configuration-service ./configuration-service users add -e admin@example.com -f Tony -l Smith -p password
else
        COMPOSE_COMMAND="${COMPOSE_COMMAND}" ./hack/local-shared/do exec configuration-service -- ./configuration-service users add -e admin@example.com -f Tony -l Smith -p password
fi

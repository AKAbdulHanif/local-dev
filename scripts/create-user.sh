#!/bin/bash
cd "$(dirname "$0")/.." || exit 1

echo Waiting a couple of seconds for schema to be created...
sleep 2
if [[ $COMPOSE_COMMAND =~ ^docker.* ]]
then
        COMPOSE_COMMAND="${COMPOSE_COMMAND}" ./scripts/do exec api ./configuration-service users add -e admin@example.com -f Tony -l Smith -p password
else
        COMPOSE_COMMAND="${COMPOSE_COMMAND}" ./scripts/do exec api -- ./configuration-service users add -e admin@example.com -f Tony -l Smith -p password
fi

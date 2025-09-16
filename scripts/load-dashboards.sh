#!/bin/bash
cd "$(dirname "$0")/.." || exit 1
if [[ $COMPOSE_COMMAND =~ ^docker.* ]]
then
        COMPOSE_COMMAND="${COMPOSE_COMMAND}" ./scripts/do exec api ./api dashboards import -f demo-data/owasp_dashboards.json
else
        COMPOSE_COMMAND="${COMPOSE_COMMAND}" ./scripts/do exec api -- ./api dashboards import -f demo-data/owasp_dashboards.json
fi

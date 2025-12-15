#!/bin/bash
cd "$(dirname "$0")/.." || exit 1
# check if dashboard name variable exists - or set it to default
if [ -z "$DASHBOARD_NAME" ]; then
    DASHBOARD_NAME="demo-data/owasp_dashboards.json"
fi

if [[ $COMPOSE_COMMAND =~ ^docker.* ]]
then
        COMPOSE_COMMAND="${COMPOSE_COMMAND}" ./scripts/do exec api ./api dashboards import -f $DASHBOARD_NAME
else
        COMPOSE_COMMAND="${COMPOSE_COMMAND}" ./scripts/do exec api -- ./api dashboards import -f $DASHBOARD_NAME
fi

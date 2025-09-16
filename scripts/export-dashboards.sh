#!/bin/bash
cd "$(dirname "$0")/.." || exit 1
if [[ $COMPOSE_COMMAND =~ ^docker.* ]]
then
        COMPOSE_COMMAND="${COMPOSE_COMMAND}" ./scripts/do exec api ./api dashboards export -o ./demo-data/dashboards_export.json
else
        COMPOSE_COMMAND="${COMPOSE_COMMAND}" ./scripts/do exec api -- ./api dashboards export -o /demo-data/dashboards_export.json
fi

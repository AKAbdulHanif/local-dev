#!/bin/bash

set -e

if [[ $CCF_PLUGINS_GITHUB_CONTAINERSOLUTIONS_CONFIG_TOKEN == "" || $CCF_PLUGINS_GITHUB_COMPLIANCE_FRAMEWORK_CONFIG_TOKEN == "" ]]
then
	echo -e "CCF_PLUGINS_GITHUB_CONTAINERSOLUTIONS_CONFIG_TOKEN or CCF_PLUGINS_GITHUB_COMPLIANCE_FRAMEWORK_CONFIG_TOKEN is not set. Please ensure it is set in the '.env' file and run:\n\nsource <(grep '^[A-Z_]' .env | sed 's/^/export /')\n"
	exit 1
fi

set -x
NUM_REPOS="$(curl -s -H "Authorization: token ${CCF_PLUGINS_GITHUB_CONTAINERSOLUTIONS_CONFIG_TOKEN}" https://api.github.com/orgs/compliance-framework/repos\?per_page\=100 | jq '[.[]] | length')"
if [[ ${NUM_REPOS} -eq 0 ]]
then
	echo -e "No access to any repos, set up CCF_PLUGINS_GITHUB_CONTAINERSOLUTIONS_CONFIG_TOKEN in .env file and run:\n\nsource <(grep '^[A-Z_]' .env | sed 's/^/export /')\n"
	exit 1
fi

NUM_REPOS="$(curl -s -H "Authorization: token ${CCF_PLUGINS_GITHUB_COMPLIANCE_FRAMEWORK_CONFIG_TOKEN}" https://api.github.com/orgs/compliance-framework/repos\?per_page\=100 |  jq '[.[]] | length')"
if [[ ${NUM_REPOS} -eq 0 ]]
then
	echo -e "No access to any repos, set up CCF_PLUGINS_GITHUB_COMPLIANCE_FRAMEWORK_CONFIG_TOKEN in .env file and run:\n\nsource <(grep '^[A-Z_]' .env | sed 's/^/export /')\n"
	exit 1
fi

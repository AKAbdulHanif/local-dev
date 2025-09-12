#!/bin/bash
cd "$(dirname "$0")/.." || exit 1

if [[ $(make demo-status) == up ]]
then
        echo "Demo is already running. Please destroy demo first."
        exit 1
fi

pushd ../ui || exit 1
git pull --rebase
git log --decorate --all --oneline --simplify-by-decoration | head -30
popd || exit 1
echo
echo "Which version of the UI do you want to run?"
read -r CCF_CODE_VERSION

if [[ $CCF_CODE_VERSION != "" ]]
then
        rm -rf /tmp/ccf_ui_build && mkdir -p /tmp/ccf_ui_build && pushd /tmp/ccf_ui_build || exit 1
        git clone git@github.com:compliance-framework/ui.git || exit 1
        pushd /tmp/ccf_ui_build/ui || exit 1
        git checkout "$CCF_CODE_VERSION" || exit 1
        docker rm -f ccf_ui_build || true
        docker build -t ccf_ui_build .
        export CCF_UI_IMAGE
        CCF_UI_IMAGE=ccf_ui_build
        popd || exit 1
        popd || exit 1
fi

make help
echo "Which make target do you want to run?"
read -r MAKE_TARGET
export MAKE_TARGET

exec make "${MAKE_TARGET}"

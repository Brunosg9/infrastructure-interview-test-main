#!/usr/bin/env bash
# Deletes the local kind cluster and the cloud-provider-kind helper container.
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require docker kind

log "deleting kind cluster '$CLUSTER_NAME'"
kind delete cluster --name "$CLUSTER_NAME"
docker rm -f cloud-provider-kind >/dev/null 2>&1 || true

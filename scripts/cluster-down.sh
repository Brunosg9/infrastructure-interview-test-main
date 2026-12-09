#!/usr/bin/env bash
# Deletes the local kind cluster and the cloud-provider-kind helper container.
# shellcheck source=scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require docker kind

log "deleting kind cluster '$CLUSTER_NAME'"
kind delete cluster --name "$CLUSTER_NAME"
docker rm -f cloud-provider-kind >/dev/null 2>&1 || true
# Load balancer proxy containers created by cloud-provider-kind outlive the cluster.
docker ps -aq --filter name=kindccm- | xargs -r docker rm -f >/dev/null

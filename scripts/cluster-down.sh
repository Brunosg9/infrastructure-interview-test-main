#!/usr/bin/env bash
# Deletes the kind cluster and its load balancer containers.
# shellcheck source=scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require docker kind

log "deleting kind cluster '$CLUSTER_NAME'"
kind delete cluster --name "$CLUSTER_NAME"
docker rm -f cloud-provider-kind >/dev/null 2>&1 || true
docker ps -aq --filter name=kindccm- | xargs -r docker rm -f >/dev/null

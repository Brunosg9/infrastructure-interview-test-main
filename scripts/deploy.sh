#!/usr/bin/env bash
# Build, load into kind and deploy MariaDB + the chart.
#   ./scripts/deploy.sh
#   SKIP_BUILD=1 IMAGE_TAG=1.2.3 ./scripts/deploy.sh
# shellcheck source=scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require docker kind kubectl helm

# One tag per commit so every deploy triggers a rollout.
if [[ "$IMAGE_TAG" == "local" ]]; then
  IMAGE_TAG="sha-$(git -C "$ROOT_DIR" rev-parse --short HEAD)"
  [[ -z "$(git -C "$ROOT_DIR" status --porcelain)" ]] || IMAGE_TAG="${IMAGE_TAG}-dirty-$(date +%s)"
fi
image="${IMAGE_REPO}:${IMAGE_TAG}"

if [[ -z "${SKIP_BUILD:-}" ]]; then
  log "building $image"
  docker build -q -t "$image" \
    --build-arg VERSION="$IMAGE_TAG" --build-arg REVISION="$(git -C "$ROOT_DIR" rev-parse HEAD)" \
    "$ROOT_DIR" >/dev/null
  log "loading $image into kind"
  kind load docker-image "$image" --name "$CLUSTER_NAME" >/dev/null
fi

log "preparing namespace '$NAMESPACE'"
k create namespace "$NAMESPACE" --dry-run=client -o yaml | k apply -f - >/dev/null
k label namespace "$NAMESPACE" --overwrite \
  gateway-access=public \
  pod-security.kubernetes.io/enforce=restricted \
  pod-security.kubernetes.io/warn=restricted >/dev/null

if ! k -n "$NAMESPACE" get secret posts-db >/dev/null 2>&1; then
  log "creating database credentials"
  rand() { head -c 24 /dev/urandom | base64 | tr -dc 'A-Za-z0-9' | head -c 24; }
  k -n "$NAMESPACE" create secret generic posts-db \
    --from-literal=DB_NAME=posts \
    --from-literal=DB_USER=posts \
    --from-literal=DB_PASSWORD="$(rand)" \
    --from-literal=DB_ROOT_PASSWORD="$(rand)" >/dev/null
fi

log "deploying MariaDB"
k -n "$NAMESPACE" apply -f "$ROOT_DIR/deploy/local/mariadb.yaml" >/dev/null
k -n "$NAMESPACE" rollout status statefulset/mariadb --timeout=300s

log "deploying chart '$RELEASE' with image $image"
helm --kube-context "$(kctx)" upgrade --install "$RELEASE" "$ROOT_DIR/charts/posts-api" \
  --namespace "$NAMESPACE" \
  -f "$ROOT_DIR/charts/posts-api/values-local.yaml" \
  --set image.repository="$IMAGE_REPO" --set image.tag="$IMAGE_TAG" \
  --wait --timeout 5m

k -n "$NAMESPACE" get pods -l app.kubernetes.io/instance="$RELEASE" \
  -o custom-columns='POD:.metadata.name,NODE:.spec.nodeName,STATUS:.status.phase'
log "API available at http://$(gateway_address)/posts"

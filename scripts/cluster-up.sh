#!/usr/bin/env bash
# Creates the local kind cluster (3 workers in 3 "zones") and installs the
# platform add-ons the application relies on. Idempotent: safe to re-run.
# shellcheck source=scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require docker kind kubectl helm

if grep -qx "$CLUSTER_NAME" < <(kind get clusters 2>/dev/null); then
  log "cluster '$CLUSTER_NAME' already exists"
else
  log "creating kind cluster '$CLUSTER_NAME'"
  kind create cluster --name "$CLUSTER_NAME" --config "$ROOT_DIR/deploy/kind/cluster.yaml" --wait 120s
fi

log "starting cloud-provider-kind $CLOUD_PROVIDER_KIND_VERSION (LoadBalancer Services)"
if [[ -z "$(docker ps -q -f name=^cloud-provider-kind$)" ]]; then
  docker rm -f cloud-provider-kind >/dev/null 2>&1 || true
  docker run -d --name cloud-provider-kind --restart unless-stopped --network kind \
    -v /var/run/docker.sock:/var/run/docker.sock \
    "registry.k8s.io/cloud-provider-kind/cloud-controller-manager:${CLOUD_PROVIDER_KIND_VERSION}" \
    --gateway-channel=disabled --enable-default-ingress=false >/dev/null
  # Only LoadBalancer Services are needed from it: its built-in Gateway API
  # support would install CRDs that conflict with Envoy Gateway's.
fi

log "installing metrics-server $METRICS_SERVER_CHART_VERSION (required by the HPA)"
helm --kube-context "$(kctx)" upgrade --install metrics-server metrics-server \
  --repo https://kubernetes-sigs.github.io/metrics-server/ --version "$METRICS_SERVER_CHART_VERSION" \
  --namespace kube-system \
  --set 'args={--kubelet-insecure-tls}' \
  --wait

log "installing Envoy Gateway $ENVOY_GATEWAY_VERSION (Gateway API implementation)"
helm --kube-context "$(kctx)" upgrade --install envoy-gateway oci://docker.io/envoyproxy/gateway-helm \
  --version "$ENVOY_GATEWAY_VERSION" \
  --namespace envoy-gateway-system --create-namespace \
  --set deployment.replicas=2 \
  --wait
k -n envoy-gateway-system wait --for=condition=Available deploy/envoy-gateway --timeout=180s

log "creating the shared public Gateway"
k apply -f "$ROOT_DIR/deploy/local/gateway.yaml"
k -n envoy-gateway-system wait --for=condition=Programmed gateway/public --timeout=300s

log "cluster ready; gateway address: $(gateway_address)"
k get nodes -L topology.kubernetes.io/zone

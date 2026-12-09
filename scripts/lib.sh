#!/usr/bin/env bash
# Shared settings and helpers for the scripts in this folder.
# Tool and add-on versions are pinned here so every environment is reproducible.

set -euo pipefail

# Variables below are consumed by the scripts that source this file.
# shellcheck disable=SC2034
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

CLUSTER_NAME="${CLUSTER_NAME:-posts}"
NAMESPACE="${NAMESPACE:-posts}"
RELEASE="${RELEASE:-posts-api}"
IMAGE_REPO="${IMAGE_REPO:-posts-api}"
IMAGE_TAG="${IMAGE_TAG:-local}"

ENVOY_GATEWAY_VERSION="${ENVOY_GATEWAY_VERSION:-1.10.0}"
METRICS_SERVER_CHART_VERSION="${METRICS_SERVER_CHART_VERSION:-3.14.0}"
CLOUD_PROVIDER_KIND_VERSION="${CLOUD_PROVIDER_KIND_VERSION:-v0.12.0}"
K6_IMAGE="${K6_IMAGE:-grafana/k6:2.4.0}"

log() { printf '\033[1;34m==>\033[0m %s\n' "$*"; }
warn() { printf '\033[1;33mwarning:\033[0m %s\n' "$*" >&2; }
die() { printf '\033[1;31merror:\033[0m %s\n' "$*" >&2; exit 1; }

require() {
  local missing=()
  for tool in "$@"; do command -v "$tool" >/dev/null 2>&1 || missing+=("$tool"); done
  ((${#missing[@]} == 0)) || die "missing required tools: ${missing[*]} (see README > Prerequisites)"
}

kctx() { echo "kind-${CLUSTER_NAME}"; }
k() { kubectl --context "$(kctx)" "$@"; }

# Public address of the shared gateway (LoadBalancer IP assigned by cloud-provider-kind).
gateway_address() {
  k -n envoy-gateway-system get gateway public -o jsonpath='{.status.addresses[0].value}'
}

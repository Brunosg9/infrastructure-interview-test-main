#!/usr/bin/env bash
# Runs the post-deployment test suites against the local cluster.
#   ./scripts/test.sh smoke | load | all
# shellcheck source=scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require docker kubectl curl

BASE_URL="${BASE_URL:-http://$(gateway_address)}"
export BASE_URL

run_smoke() {
  log "functional smoke tests"
  "$ROOT_DIR/tests/e2e/smoke.sh"
}

# k6 runs in a container attached to the kind network, so no local install is needed.
run_k6() {
  local script="$1"
  shift
  docker run --rm -i --network kind \
    -e BASE_URL -e RATE -e DURATION "$@" \
    -v "$ROOT_DIR/tests/load:/scripts:ro" \
    "$K6_IMAGE" run --quiet "/scripts/$script"
}

run_load() {
  log "load test (${RATE:-100} req/s for ${DURATION:-1m})"
  run_k6 load.js
}

run_zone_failure() {
  log "zone failure test (MODE=${MODE:-drain})"
  "$ROOT_DIR/tests/resilience/zone-failure.sh"
}

case "${1:-all}" in
  smoke) run_smoke ;;
  load) run_load ;;
  zone-failure) run_zone_failure ;;
  all) run_smoke && run_load && run_zone_failure ;;
  *) die "usage: $0 [smoke|load|zone-failure|all]" ;;
esac

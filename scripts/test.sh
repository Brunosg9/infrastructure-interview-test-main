#!/usr/bin/env bash
# ./scripts/test.sh smoke | load | zone-failure | all
# shellcheck source=scripts/lib.sh
source "$(dirname "${BASH_SOURCE[0]}")/lib.sh"
require docker kubectl curl

export BASE_URL="${BASE_URL:-http://$(gateway_address)}"

smoke() {
  log "smoke tests"
  "$ROOT_DIR/tests/e2e/smoke.sh"
}

load() {
  log "load test (${RATE:-100} req/s for ${DURATION:-1m})"
  docker run --rm -i --network kind -e BASE_URL -e RATE -e DURATION \
    -v "$ROOT_DIR/tests/load:/scripts:ro" "$K6_IMAGE" run --quiet /scripts/load.js
}

zone_failure() {
  log "zone failure test (MODE=${MODE:-drain})"
  "$ROOT_DIR/tests/resilience/zone-failure.sh"
}

case "${1:-all}" in
  smoke) smoke ;;
  load) load ;;
  zone-failure) zone_failure ;;
  all) smoke && load && zone_failure ;;
  *) die "usage: $0 [smoke|load|zone-failure|all]" ;;
esac

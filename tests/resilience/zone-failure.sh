#!/usr/bin/env bash
# Takes a zone down under load; fails if the k6 SLOs are not met.
#   MODE=drain  cordon + drain (default)
#   MODE=kill   freeze the zone's nodes (sudden outage)
# The MariaDB zone is skipped (single local instance).
# shellcheck source=scripts/lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/../../scripts" && pwd)/lib.sh"
require docker kubectl

MODE="${MODE:-drain}"
export RATE="${RATE:-50}"
export DURATION="${DURATION:-2m}"
DELAY="${DELAY:-30}"
export BASE_URL="${BASE_URL:-http://$(gateway_address)}"

db_node=$(k -n "$NAMESPACE" get pod mariadb-0 -o jsonpath='{.spec.nodeName}')
db_zone=$(k get node "$db_node" -o jsonpath='{.metadata.labels.topology\.kubernetes\.io/zone}')
zone=$(k get nodes -L topology.kubernetes.io/zone --no-headers | awk -v z="$db_zone" '$NF ~ /^zone-/ && $NF != z {print $NF; exit}')
mapfile -t nodes < <(k get nodes -l "topology.kubernetes.io/zone=$zone" -o name | sed 's#node/##')
[[ ${#nodes[@]} -gt 0 ]] || die "no nodes found in zone $zone"

# shellcheck disable=SC2329 # called by the EXIT trap
restore() {
  log "restoring zone $zone"
  if [[ "$MODE" == "kill" ]]; then
    for n in "${nodes[@]}"; do docker unpause "$n" >/dev/null 2>&1 || true; done
    k wait --for=condition=Ready node "${nodes[@]}" --timeout=180s >/dev/null || true
  fi
  k uncordon "${nodes[@]}" >/dev/null || true
}
trap restore EXIT

# Pods don't move back after a previous test; restart so every zone has replicas.
log "rebalancing pods across zones"
k -n "$NAMESPACE" rollout restart deploy -l app.kubernetes.io/component=api >/dev/null
k -n "$NAMESPACE" rollout status deploy -l app.kubernetes.io/component=api --timeout=180s >/dev/null
k -n envoy-gateway-system rollout restart deploy -l gateway.envoyproxy.io/owning-gateway-name=public >/dev/null
k -n envoy-gateway-system rollout status deploy -l gateway.envoyproxy.io/owning-gateway-name=public --timeout=180s >/dev/null
log "API pods per zone:"
for n in $(k -n "$NAMESPACE" get pods -l app.kubernetes.io/component=api -o jsonpath='{.items[*].spec.nodeName}'); do
  k get node "$n" -o jsonpath='{.metadata.labels.topology\.kubernetes\.io/zone}{"\n"}'
done | sort | uniq -c

out=$(mktemp)
log "load: ${RATE} req/s for ${DURATION}; zone '$zone' (${nodes[*]}) down after ${DELAY}s, mode=$MODE"
docker run --rm --network kind -e BASE_URL -e RATE -e DURATION \
  -v "$ROOT_DIR/tests/load:/scripts:ro" "$K6_IMAGE" run --quiet /scripts/load.js >"$out" 2>&1 &
k6_pid=$!

sleep "$DELAY"
case "$MODE" in
  drain)
    log "draining zone $zone"
    k drain "${nodes[@]}" --ignore-daemonsets --delete-emptydir-data --timeout=180s >/dev/null
    ;;
  kill)
    # pause instead of stop: kind nodes lose networking after a restart.
    log "freezing zone $zone"
    for n in "${nodes[@]}"; do docker pause "$n" >/dev/null; done
    ;;
  *) die "unknown MODE '$MODE' (drain|kill)" ;;
esac

sleep 20
log "API pods while zone $zone is down:"
k -n "$NAMESPACE" get pods -l app.kubernetes.io/component=api \
  -o custom-columns='POD:.metadata.name,NODE:.spec.nodeName,STATUS:.status.phase,READY:.status.containerStatuses[0].ready'

rc=0
wait "$k6_pid" || rc=$?
sed -n '/THRESHOLDS/,/TOTAL RESULTS/p' "$out" | grep -v 'TOTAL RESULTS'
grep -E 'http_req_failed|http_reqs' "$out" | grep -v "'rate" || true
rm -f "$out"
if ((rc == 0)); then log "zone failure test passed (mode=$MODE)"; else warn "zone failure test FAILED (mode=$MODE)"; fi
exit "$rc"

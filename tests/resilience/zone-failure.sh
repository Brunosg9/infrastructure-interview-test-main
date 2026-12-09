#!/usr/bin/env bash
# Takes a whole availability zone out while the API is under load and fails
# if the service level objectives of tests/load/load.js are not met.
#
#   MODE=drain  planned zone evacuation (cordon + drain, respects PDBs)  [default]
#   MODE=kill   abrupt zone loss (the zone's node containers are frozen)
#
# The zone hosting the local MariaDB is never chosen: the local database is
# a single instance by design (production uses a managed Multi-AZ database).
# shellcheck source=scripts/lib.sh
source "$(cd "$(dirname "${BASH_SOURCE[0]}")/../../scripts" && pwd)/lib.sh"
require docker kubectl

MODE="${MODE:-drain}"
export RATE="${RATE:-50}"
export DURATION="${DURATION:-2m}"
DISRUPT_AFTER="${DISRUPT_AFTER:-30}"
export BASE_URL="${BASE_URL:-http://$(gateway_address)}"

db_node=$(k -n "$NAMESPACE" get pod mariadb-0 -o jsonpath='{.spec.nodeName}')
db_zone=$(k get node "$db_node" -o jsonpath='{.metadata.labels.topology\.kubernetes\.io/zone}')
zone=$(k get nodes -L topology.kubernetes.io/zone --no-headers | awk -v z="$db_zone" '$NF ~ /^zone-/ && $NF != z {print $NF; exit}')
mapfile -t nodes < <(k get nodes -l "topology.kubernetes.io/zone=$zone" -o name | sed 's#node/##')
[[ ${#nodes[@]} -gt 0 ]] || die "no nodes found in zone $zone"

# shellcheck disable=SC2329 # invoked through the EXIT trap
restore() {
  log "restoring zone $zone"
  if [[ "$MODE" == "kill" ]]; then
    for n in "${nodes[@]}"; do docker unpause "$n" >/dev/null 2>&1 || true; done
    k wait --for=condition=Ready node "${nodes[@]}" --timeout=180s >/dev/null || true
  fi
  k uncordon "${nodes[@]}" >/dev/null || true
}
trap restore EXIT

# Kubernetes does not rebalance running pods after an earlier disruption
# (in production a descheduler does). Restart the rollout so every zone,
# including the one about to fail, runs replicas when the test starts.
log "rebalancing API and gateway pods across zones"
k -n "$NAMESPACE" rollout restart deploy -l app.kubernetes.io/component=api >/dev/null
k -n "$NAMESPACE" rollout status deploy -l app.kubernetes.io/component=api --timeout=180s >/dev/null
k -n envoy-gateway-system rollout restart deploy -l gateway.envoyproxy.io/owning-gateway-name=public >/dev/null
k -n envoy-gateway-system rollout status deploy -l gateway.envoyproxy.io/owning-gateway-name=public --timeout=180s >/dev/null
log "API pods per zone before the failure:"
for n in $(k -n "$NAMESPACE" get pods -l app.kubernetes.io/component=api -o jsonpath='{.items[*].spec.nodeName}'); do
  k get node "$n" -o jsonpath='{.metadata.labels.topology\.kubernetes\.io/zone}{"\n"}'
done | sort | uniq -c

results=$(mktemp)
log "load: ${RATE} req/s for ${DURATION}; zone '$zone' (${nodes[*]}) goes down after ${DISRUPT_AFTER}s, mode=$MODE"
docker run --rm --network kind -e BASE_URL -e RATE -e DURATION \
  -v "$ROOT_DIR/tests/load:/scripts:ro" "$K6_IMAGE" run --quiet /scripts/load.js >"$results" 2>&1 &
k6_pid=$!

sleep "$DISRUPT_AFTER"
case "$MODE" in
  drain)
    log "draining zone $zone"
    k drain "${nodes[@]}" --ignore-daemonsets --delete-emptydir-data --timeout=180s >/dev/null
    ;;
  kill)
    # Freezing the node container mimics a sudden zone outage: the kubelet stops
    # reporting and in-flight packets are dropped, with no graceful shutdown.
    # (`docker stop/start` is not used: kind nodes do not recover their
    # networking after a restart.)
    log "freezing node containers of zone $zone"
    for n in "${nodes[@]}"; do docker pause "$n" >/dev/null; done
    ;;
  *) die "unknown MODE '$MODE' (drain|kill)" ;;
esac

sleep 20
log "API pods while zone $zone is down:"
k -n "$NAMESPACE" get pods -l app.kubernetes.io/component=api \
  -o custom-columns='POD:.metadata.name,NODE:.spec.nodeName,STATUS:.status.phase,READY:.status.containerStatuses[0].ready'

wait "$k6_pid"
rc=$?
sed -n '/THRESHOLDS/,/TOTAL RESULTS/p' "$results" | grep -v 'TOTAL RESULTS'
grep -E 'http_req_failed|http_reqs' "$results" | grep -v "'rate" || true
rm -f "$results"
if ((rc == 0)); then log "zone failure test passed (mode=$MODE)"; else warn "zone failure test FAILED (mode=$MODE)"; fi
exit "$rc"

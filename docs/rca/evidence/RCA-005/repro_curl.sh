#!/bin/sh
# RCA-005 manual reproduction, independent of the Robot suite: only curl and a running bench.
#   sh docs/rca/evidence/RCA-005/repro_curl.sh                                   # bench default ports
#   BACKEND=http://localhost:8001 sh docs/rca/evidence/RCA-005/repro_curl.sh     # this machine (.env BACKEND_PORT=8001)
#   CYCLES=20 sh docs/rca/evidence/RCA-005/repro_curl.sh                         # more samples (default 10)
# Expected by REQ-LCK-003: every lock/unlock COMPLETED (0 FAILED over 20 cycles); a command reported FAILED shall not
# have changed the vehicle state.
# For each command it prints the final record (status, reason, elapsed_ms) and, 1.5 s later (door actuation takes up to
# 1 s), the physical door state from the gateway telematics receiver (GET :8081/telematics/state, VHAL DOOR_LOCK).
# The bench is reset before and after.
BACKEND="${BACKEND:-http://localhost:8000}"
GATEWAY="${GATEWAY:-http://localhost:8081}"
KEY="X-API-Key: ${VEHICLE_API_KEY:-dev-key-001}"
CYCLES="${CYCLES:-10}"

send() {   # $1 = lock | unlock
  id=$(curl -s -X POST -H "$KEY" "$BACKEND/vehicle/$1" | sed -n 's/.*"request_id":"\([^"]*\)".*/\1/p')
  sleep 1.5
  rec=$(curl -s -H "$KEY" "$BACKEND/vehicle/commands/$id")
  st=$(echo "$rec" | sed -n 's/.*"status":"\([A-Z]*\)".*/\1/p')
  rs=$(echo "$rec" | sed -n 's/.*"reason":"\{0,1\}\([A-Z_a-z]*\)"\{0,1\},.*/\1/p')
  ms=$(echo "$rec" | sed -n 's/.*"elapsed_ms":\([0-9a-z]*\).*/\1/p')
  door=$(curl -s "$GATEWAY/telematics/state" | grep -o '"DOOR_LOCK": *[0-9]*')
  printf '%-7s %s  status=%-9s reason=%-12s elapsed_ms=%-5s  vehicle %s\n' "$1" "$id" "$st" "$rs" "$ms" "$door"
  [ "$st" = "COMPLETED" ] || FAILED=$((FAILED + 1))
}

echo "== 1. reset the bench (factory state: doors locked)"
curl -s -X POST -H "$KEY" "$BACKEND/bench/reset"; echo
sleep 6

echo "== 2. $CYCLES cycles of unlock + lock (expected DOOR_LOCK after unlock: 0, after lock: 1)"
FAILED=0
i=1
while [ "$i" -le "$CYCLES" ]; do
  echo "-- cycle $i"; send unlock; send lock
  i=$((i + 1))
done
echo "== 3. not COMPLETED: $FAILED of $((CYCLES * 2)) commands"

echo "== 4. reset the bench again"
curl -s -X POST -H "$KEY" "$BACKEND/bench/reset"; echo

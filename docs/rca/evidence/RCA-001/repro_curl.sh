#!/bin/sh
# RCA-001 manual reproduction, independent of the Robot suite: only curl and a running bench.
#   sh docs/rca/evidence/RCA-001/repro_curl.sh                      # backend on the default port 8000
#   BACKEND=http://localhost:8001 sh docs/rca/evidence/RCA-001/repro_curl.sh
# Expected by REQ-CLI-002: HTTP 422 and no command forwarded to the vehicle.
# The bench is reset before and after, so it is left in factory state.
BACKEND="${BACKEND:-http://localhost:8000}"
KEY="${VEHICLE_API_KEY:-dev-key-001}"
TEMP="${TEMP:-35.0}"

echo "== 1. reset the bench (factory state)"
curl -s -X POST -H "X-API-Key: $KEY" "$BACKEND/bench/reset"; echo
sleep 6   # one state report period (5 s) so /vehicle/status shows the reset state

echo "== 2. POST /climate/start with target_temp_c=$TEMP (outside [16.0, 28.0])"
RESP=$(curl -s -X POST -H "X-API-Key: $KEY" -H "Content-Type: application/json" \
       -d "{\"target_temp_c\": $TEMP}" -w '\nHTTP %{http_code} in %{time_total}s' "$BACKEND/climate/start")
echo "$RESP"
REQ_ID=$(echo "$RESP" | sed -n 's/.*"request_id":"\([^"]*\)".*/\1/p')

echo "== 3. command record 2 s later: GET /vehicle/commands/$REQ_ID"
sleep 2
curl -s -H "X-API-Key: $KEY" "$BACKEND/vehicle/commands/$REQ_ID"; echo

echo "== 4. vehicle status after the next state report (climate part)"
sleep 5
curl -s -H "X-API-Key: $KEY" "$BACKEND/vehicle/status" | sed -n 's/.*\("climate":{[^}]*}\).*/\1/p'; echo

echo "== 5. reset the bench again"
curl -s -X POST -H "X-API-Key: $KEY" "$BACKEND/bench/reset"; echo

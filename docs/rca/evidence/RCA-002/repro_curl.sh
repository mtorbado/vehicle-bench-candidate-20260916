#!/bin/sh
# RCA-002 manual reproduction, independent of the Robot suite: only curl and a running bench.
#   sh docs/rca/evidence/RCA-002/repro_curl.sh                                   # bench default ports
#   BACKEND=http://localhost:8001 sh docs/rca/evidence/RCA-002/repro_curl.sh     # this machine (.env BACKEND_PORT=8001)
#   TEMP=19.5 sh docs/rca/evidence/RCA-002/repro_curl.sh                         # any x.5 value
# Expected by REQ-CLI-001: the gateway mirror shows the requested value (0.5 degC resolution).
# The gateway state is read from its telematics receiver, published on the host by docker compose
# (TCU_TELEMATICS_PORT, default 8081): GET /telematics/state returns the VHAL mirror of the Body ECU.
# The bench is reset before and after, so it is left in factory state.
BACKEND="${BACKEND:-http://localhost:8000}"
GATEWAY="${GATEWAY:-http://localhost:8081}"
KEY="${VEHICLE_API_KEY:-dev-key-001}"
TEMP="${TEMP:-22.5}"

echo "== 1. reset the bench (factory state)"
curl -s -X POST -H "X-API-Key: $KEY" "$BACKEND/bench/reset"; echo
sleep 6   # one state report period (5 s)

echo "== 2. POST /climate/start with target_temp_c=$TEMP (inside [16.0, 28.0], half degree)"
curl -s -X POST -H "X-API-Key: $KEY" -H "Content-Type: application/json" \
     -d "{\"target_temp_c\": $TEMP}" -w '\nHTTP %{http_code}\n' "$BACKEND/climate/start"

sleep 6   # command (< 1 s) + next state report (5 s)
echo "== 3. gateway VHAL mirror (what the vehicle applied): HVAC_TEMPERATURE_SET"
curl -s "$GATEWAY/telematics/state" | sed -n 's/.*\("HVAC_TEMPERATURE_SET": *[^,}]*\).*/\1/p'; echo
echo "== 4. backend status (what the app shows): climate.target_temp_c"
curl -s -H "X-API-Key: $KEY" "$BACKEND/vehicle/status" | sed -n 's/.*\("climate":{[^}]*}\).*/\1/p'; echo

echo "== 5. reset the bench again"
curl -s -X POST -H "X-API-Key: $KEY" "$BACKEND/bench/reset"; echo

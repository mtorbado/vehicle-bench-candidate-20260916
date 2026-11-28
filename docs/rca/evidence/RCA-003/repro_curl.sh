#!/bin/sh
# RCA-003 manual reproduction, independent of the Robot suite: only curl and a running bench.
#   sh docs/rca/evidence/RCA-003/repro_curl.sh                                   # bench default ports
#   BACKEND=http://localhost:8001 sh docs/rca/evidence/RCA-003/repro_curl.sh     # this machine (.env BACKEND_PORT=8001)
#   TEMP=22.5 DURATION=60 sh docs/rca/evidence/RCA-003/repro_curl.sh             # other value / longer observation
# Expected by REQ-CLI-004: once converged (10 s), the set point shown by the backend equals the one the vehicle applied.
# It also checks whether the backend is only late: it compares backend and vehicle every 2 s for DURATION seconds
# (default 30 s, three times the 10 s of the requirement and six vehicle state reports of 5 s).
# The vehicle value is read from the gateway telematics receiver published on the host (TCU_TELEMATICS_PORT, default
# 8081): GET /telematics/state returns the VHAL mirror of the Body ECU.
# The bench is reset before and after, so it is left in factory state.
BACKEND="${BACKEND:-http://localhost:8000}"
GATEWAY="${GATEWAY:-http://localhost:8081}"
KEY="X-API-Key: ${VEHICLE_API_KEY:-dev-key-001}"
TEMP="${TEMP:-35.0}"
DURATION="${DURATION:-30}"

echo "== 1. reset the bench (factory state)"
curl -s -X POST -H "$KEY" "$BACKEND/bench/reset"; echo
sleep 6   # one state report period (5 s)

echo "== 2. POST /climate/start with target_temp_c=$TEMP"
curl -s -X POST -H "$KEY" -H "Content-Type: application/json" -d "{\"target_temp_c\": $TEMP}" \
     -w '\nHTTP %{http_code}\n' "$BACKEND/climate/start"

echo "== 3. backend (what the app shows) vs gateway (what the vehicle applied), every 2 s for ${DURATION} s"
for i in $(seq 0 2 "$DURATION"); do
  backend=$(curl -s -H "$KEY" "$BACKEND/vehicle/status" | grep -o '"target_temp_c":[^,]*')
  gateway=$(curl -s "$GATEWAY/telematics/state" | grep -o '"HVAC_TEMPERATURE_SET": *[^,}]*')
  printf 't=%2ss  backend %s  |  gateway %s\n' "$i" "$backend" "$gateway"
  sleep 2
done

echo "== 4. reset the bench again"
curl -s -X POST -H "$KEY" "$BACKEND/bench/reset"; echo

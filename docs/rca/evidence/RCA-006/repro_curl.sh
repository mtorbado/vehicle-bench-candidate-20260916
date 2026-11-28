#!/bin/sh
# RCA-006 manual reproduction, independent of the Robot suite: only curl and a running bench.
#   sh docs/rca/evidence/RCA-006/repro_curl.sh                                   # bench default ports
#   BACKEND=http://localhost:8001 sh docs/rca/evidence/RCA-006/repro_curl.sh     # this machine (.env BACKEND_PORT=8001)
# Expected by REQ-LCK-004: lock/unlock shall not modify the climate or charging state.
# It starts climate pre-conditioning, then unlocks and locks the doors, and after each step reads the climate state on
# the backend and on the vehicle (gateway telematics receiver, GET :8081/telematics/state, VHAL HVAC_POWER_ON).
# Each door command is followed by a 2 s wait (door actuation takes up to 1 s). The bench is reset before and after.
BACKEND="${BACKEND:-http://localhost:8000}"
GATEWAY="${GATEWAY:-http://localhost:8081}"
KEY="X-API-Key: ${VEHICLE_API_KEY:-dev-key-001}"

climate_state() {
  echo "   backend: $(curl -s -H "$KEY" "$BACKEND/vehicle/status" | grep -o '"climate":{[^}]*}')   doors $(curl -s -H "$KEY" "$BACKEND/vehicle/status" | grep -o '"doors":{[^}]*}')"
  echo "   vehicle: $(curl -s "$GATEWAY/telematics/state" | grep -o '"HVAC_POWER_ON": *[0-9]*')  $(curl -s "$GATEWAY/telematics/state" | grep -o '"DOOR_LOCK": *[0-9]*')"
}

echo "== 1. reset the bench (factory state: doors locked, climate off)"
curl -s -X POST -H "$KEY" "$BACKEND/bench/reset"; echo
sleep 6

echo "== 2. POST /climate/start 22.0 degC, then wait for the next state report"
curl -s -X POST -H "$KEY" -H "Content-Type: application/json" -d '{"target_temp_c": 22.0}' -w '\nHTTP %{http_code}\n' "$BACKEND/climate/start"
sleep 6
climate_state

echo "== 3. POST /vehicle/unlock"
curl -s -X POST -H "$KEY" -w '\nHTTP %{http_code}\n' "$BACKEND/vehicle/unlock"
sleep 2; sleep 5   # actuation (<= 1 s) + next state report (5 s)
climate_state

echo "== 4. POST /vehicle/lock"
curl -s -X POST -H "$KEY" -w '\nHTTP %{http_code}\n' "$BACKEND/vehicle/lock"
sleep 2; sleep 5
climate_state

echo "== 5. reset the bench again"
curl -s -X POST -H "$KEY" "$BACKEND/bench/reset"; echo

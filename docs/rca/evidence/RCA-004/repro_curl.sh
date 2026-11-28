#!/bin/sh
# RCA-004 manual reproduction, independent of the Robot suite: only curl and a running bench.
#   sh docs/rca/evidence/RCA-004/repro_curl.sh                                   # bench default ports
#   BACKEND=http://localhost:8001 sh docs/rca/evidence/RCA-004/repro_curl.sh     # this machine (.env BACKEND_PORT=8001)
# Expected by REQ-API-003 / REQ-CHG-002: the stop command reaches COMPLETED (or FAILED with a reason) within 5 s and
# charging goes back to IDLE on the vehicle.
# The vehicle state is read from the gateway telematics receiver published on the host (TCU_TELEMATICS_PORT, default
# 8081): GET /telematics/state returns the VHAL mirror of the Body ECU (EV_CHARGE_STATE).
# The bench is reset before and after, so it is left in factory state (charging stopped).
BACKEND="${BACKEND:-http://localhost:8000}"
GATEWAY="${GATEWAY:-http://localhost:8081}"
KEY="X-API-Key: ${VEHICLE_API_KEY:-dev-key-001}"

charging_state() {
  echo "   backend: $(curl -s -H "$KEY" "$BACKEND/vehicle/status" | grep -o '"charging":{[^}]*}')"
  echo "   gateway: $(curl -s "$GATEWAY/telematics/state" | grep -o '"EV_CHARGE_STATE": *"[A-Z]*"')"
}

echo "== 1. reset the bench (factory state)"
curl -s -X POST -H "$KEY" "$BACKEND/bench/reset"; echo
sleep 6   # one state report period (5 s)

echo "== 2. POST /charging/start (target 80 %), then wait for the next state report"
curl -s -X POST -H "$KEY" -H "Content-Type: application/json" -d '{"target_soc_percent": 80}' \
     -w '\nHTTP %{http_code}\n' "$BACKEND/charging/start"
sleep 6
charging_state

echo "== 3. POST /charging/stop"
RESP=$(curl -s -X POST -H "$KEY" -w '\nHTTP %{http_code}' "$BACKEND/charging/stop")
echo "$RESP"
REQ_ID=$(echo "$RESP" | sed -n 's/.*"request_id":"\([^"]*\)".*/\1/p')

echo "== 4. stop command record 6 s later (REQ-API-003 allows 5 s): GET /vehicle/commands/$REQ_ID"
sleep 6
curl -s -H "$KEY" "$BACKEND/vehicle/commands/$REQ_ID"; echo

echo "== 5. charging state after the stop (REQ-CHG-002 expects IDLE within 10 s)"
sleep 5
charging_state

echo "== 6. reset the bench again"
curl -s -X POST -H "$KEY" "$BACKEND/bench/reset"; echo

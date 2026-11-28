"""Bench configuration when the suite runs on the host (ports published by docker compose on localhost).

Run from the repository root:
    robot --variablefile robot/variables/bench_local.py --outputdir results robot/tests

Every address and credential can be overridden with an environment variable, so the same file works
when ports are changed in `.env` (see SUBMISSION.md, "Bench modifications").
"""
import os

# --- REST backend (CVB_API) ------------------------------------------------------------------------
# This machine publishes the backend on 8001 (`.env`: BACKEND_PORT=8001); the bench default is 8000.
BACKEND_URL = os.environ.get("BACKEND_URL", f"http://localhost:{os.environ.get('BACKEND_PORT', '8001')}")
API_KEY = os.environ.get("VEHICLE_API_KEY", "dev-key-001")

# --- Timing, all justified by docs/REQUIREMENTS.md or docs/API_REFERENCE.md -----------------------
# REQ-API-003: every accepted command reaches COMPLETED/FAILED within 5 s.
COMMAND_TERMINAL_TIMEOUT = "5s"
# The vehicle pushes a state report every 5 s; after a bench reset we wait up to two periods.
STATE_REPORT_TIMEOUT = "10s"
# Polling period while waiting; 10x faster than the 5 s state report period.
POLL_INTERVAL = "500ms"

# --- Test data ------------------------------------------------------------------------------------
# Vehicle identification number of the bench vehicle (docs/API_REFERENCE.md, /vehicle/status example).
EXPECTED_VIN = "WVGZZZ5NZTW000042"

# Values sent when a step does not give one ("/climate/start", "/charging/start"):
# the defaults documented for the API in docs/API_REFERENCE.md.
DEFAULT_CLIMATE_TEMP_C = 22.0
DEFAULT_CHARGING_TARGET_SOC = 80

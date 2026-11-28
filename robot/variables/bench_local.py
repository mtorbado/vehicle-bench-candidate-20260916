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

# --- ADB to the gateway ECU (TCU-GW-2) ------------------------------------------------------------
# docker compose publishes the gateway adbd on localhost:5555 (`.env`: ADB_PORT). 127.0.0.1 instead of
# "localhost" because adb names the device after this exact string (docs/ADB_GUIDE.md).
ADB_SERIAL = os.environ.get("ADB_SERIAL", f"127.0.0.1:{os.environ.get('ADB_PORT', '5555')}")

# --- gRPC to the Body ECU (BCM-4) ------------------------------------------------------------------
# docker compose publishes the Body ECU gRPC server on localhost:50051 (`.env`: BODY_GRPC_PORT).
BODY_ECU_ADDR = os.environ.get("BODY_ECU_ADDR", f"127.0.0.1:{os.environ.get('BODY_GRPC_PORT', '50051')}")
# Contract of the Body ECU delivered with the bench; the gRPC client is generated from it at import time.
PROTO_PATH = os.environ.get("PROTO_PATH", "env/proto/vehicle_ecu.proto")

# --- Logs and captures -----------------------------------------------------------------------------
# traces/ is bind-mounted into the bench containers (docker-compose.yml), so the DLT logs appear in
# traces/logs/ on the host; relative to the repository root, which is also /work in the toolbox and the
# checkout folder in CI.
TRACES_DIR = os.environ.get("TRACES_DIR", "traces")
# Captures of the lock/unlock scenario S01 (docs/NETWORK_TRACES.md): this build and the golden reference.
# Point BUILD_PCAP_S01 to your own capture (docker compose run --rm scenario-runner) to analyse a fresh run.
BUILD_PCAP_S01 = os.environ.get("BUILD_PCAP_S01", "traces/samples/S01_lock_unlock_cycles.pcap")
REFERENCE_PCAP_S01 = "traces/reference/S01_lock_unlock_cycles.pcap"
# Fixed IP of the gateway in the vehicle network (docker-compose.yml, docs/ARCHITECTURE.md), to tell who sent a frame.
GATEWAY_IP = "172.28.0.10"
# TCP port of the Body ECU gRPC server inside the vehicle network (docs/NETWORK_TRACES.md).
GRPC_PORT = 50051

# --- Timing, all justified by docs/REQUIREMENTS.md or docs/API_REFERENCE.md -----------------------
# REQ-API-003: every accepted command reaches COMPLETED/FAILED within 5 s.
COMMAND_TERMINAL_TIMEOUT = "5s"
# The vehicle pushes a state report every 5 s; after a bench reset we wait up to two periods.
STATE_REPORT_TIMEOUT = "10s"
# Polling period while waiting; 10x faster than the 5 s state report period.
POLL_INTERVAL = "500ms"
# Upper bound for one adb call (connect, getprop, cat of a small file). Not a requirement: a local adb
# over TCP answers in well under a second, so 20 s only catches a hung adb server or a gateway that is down.
ADB_COMMAND_TIMEOUT = "20s"
# Lines read from the end of the gateway command journal (Read Command Journal). A test sends at most a few
# commands and each one writes 2 lines (received, finished), so 200 lines cover far more than one test, and stay
# small enough for adb (large outputs through adb shell hang on this gateway, see adb.resource).
JOURNAL_TAIL_LINES = 200
# Deadline of one GetBodyState call, in seconds. Not a requirement: a local gRPC read answers in milliseconds,
# so 2 s only catches a Body ECU that is down (the gateway itself declares the ECU offline after 3 missed 2 s
# heartbeats, REQ-ECU-001).
GRPC_TIMEOUT_S = 2.0
# Upper bound for one tshark run on a capture file. Not a requirement: the captures are a few hundred kB and
# tshark reads them in about a second, so 60 s only catches a hung tshark.
TSHARK_TIMEOUT = "60s"

# --- Test data ------------------------------------------------------------------------------------
# Vehicle identification number of the bench vehicle (docs/API_REFERENCE.md, /vehicle/status example).
EXPECTED_VIN = "WVGZZZ5NZTW000042"

# Values sent when a step does not give one ("/climate/start", "/charging/start"):
# the defaults documented for the API in docs/API_REFERENCE.md.
DEFAULT_CLIMATE_TEMP_C = 22.0
DEFAULT_CHARGING_TARGET_SOC = 80

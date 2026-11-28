"""Bench configuration when the suite runs inside the vehicle network (toolbox container or CI job
attached to it), where services are reached by name instead of localhost:

    docker compose run --rm toolbox robot --variablefile robot/variables/bench_ci.py --outputdir results robot/tests

Same constants as bench_local.py; only the addresses change.
"""
import importlib.util
import os

_spec = importlib.util.spec_from_file_location(
    "bench_local", os.path.join(os.path.dirname(os.path.abspath(__file__)), "bench_local.py"))
_local = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(_local)
globals().update({k: v for k, v in vars(_local).items() if k.isupper()})

BACKEND_URL = os.environ.get("BACKEND_URL", "http://backend:8000")
# Inside the vehicle network the gateway adbd is reached by service name (docs/ADB_GUIDE.md).
ADB_SERIAL = os.environ.get("ADB_SERIAL", "ecu-gateway:5555")
# The Body ECU gRPC server by service name (docs/ARCHITECTURE.md).
BODY_ECU_ADDR = os.environ.get("BODY_ECU_ADDR", "body-ecu:50051")

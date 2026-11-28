"""Robot Framework library to read the Body ECU (BCM-4) over gRPC: the physical truth of the vehicle.

Robot Framework has no standard gRPC library, so this small Python library talks to the Body ECU with the
official `grpcio` client. The Python code for the gRPC messages is generated when the library is imported,
from the contract delivered with the bench (`env/proto/vehicle_ecu.proto`), into a temporary folder: nothing
generated is committed, and the client always matches the .proto of the build under test.

Only reads are exposed (``GetBodyState``): the tests change the vehicle through the cloud API, never directly
on the Body ECU.
"""
import importlib
import os
import sys
import tempfile

import grpc
from grpc_tools import protoc
from robot.api.deco import keyword, library


def _generate_stubs(proto_path: str):
    """Generates <name>_pb2.py / <name>_pb2_grpc.py from the .proto and imports them."""
    proto_path = os.path.abspath(proto_path)
    if not os.path.isfile(proto_path):
        raise RuntimeError(f"gRPC contract not found: {proto_path}")
    out_dir = tempfile.mkdtemp(prefix="bcm4_grpc_")
    rc = protoc.main(["grpc_tools.protoc", f"-I{os.path.dirname(proto_path)}",
                      f"--python_out={out_dir}", f"--grpc_python_out={out_dir}", proto_path])
    if rc != 0:
        raise RuntimeError(f"protoc failed with code {rc} for {proto_path}")
    sys.path.insert(0, out_dir)
    name = os.path.splitext(os.path.basename(proto_path))[0]
    return importlib.import_module(f"{name}_pb2"), importlib.import_module(f"{name}_pb2_grpc")


def raw_to_celsius(raw: int) -> float:
    """HVAC temperatures travel as a raw signal: 0.5 degC per LSB, offset 0 (44 -> 22.0 degC), see the .proto."""
    return raw / 2.0


@library(scope="GLOBAL")
class BodyEcuLibrary:
    """Reads the Body ECU state. Arguments: gRPC address (``host:port``), path of the .proto, call timeout in s."""

    def __init__(self, address: str, proto_path: str, timeout_s: float = 2.0):
        self._pb, self._pbg = _generate_stubs(proto_path)
        self._address = address
        self._timeout = float(timeout_s)
        self._stub = self._pbg.BodyControlStub(grpc.insecure_channel(address))

    @keyword("Get Body State")
    def get_body_state(self) -> dict:
        """Returns ``GetBodyState`` of the Body ECU as a flat dictionary, temperatures already in degC:

        ``doors_locked`` (bool), ``climate_active`` (bool), ``target_temp_c``, ``target_temp_raw``,
        ``cabin_temp_c``, ``charging_state`` (``IDLE``/``CHARGING``/``COMPLETE``/``FAULT``), ``soc_percent``,
        ``target_soc_percent``, ``power_kw``, ``state_seq`` (increments on every state change).
        """
        try:
            s = self._stub.GetBodyState(self._pb.StateRequest(), timeout=self._timeout)
        except grpc.RpcError as exc:
            raise AssertionError(f"GetBodyState on {self._address} failed: {exc.code().name} {exc.details()}")
        return {
            "doors_locked": s.doors_locked,
            "climate_active": s.climate.active,
            "target_temp_c": raw_to_celsius(s.climate.target_temp_raw),
            "target_temp_raw": s.climate.target_temp_raw,
            "cabin_temp_c": raw_to_celsius(s.climate.cabin_temp_raw),
            "charging_state": self._pb.ChargingState.Name(s.charging.state),
            "soc_percent": s.charging.soc_percent,
            "target_soc_percent": s.charging.target_soc_percent,
            "power_kw": s.charging.power_kw_x10 / 10.0,
            "state_seq": s.state_seq,
        }

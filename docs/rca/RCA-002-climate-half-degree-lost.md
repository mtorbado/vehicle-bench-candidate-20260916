# RCA-002: Climate set points with half degrees (x.5 °C) are applied one half degree lower

| Field | Value |
|---|---|
| Requirement(s) violated | REQ-CLI-001 (0.5 °C resolution); visible as a backend/vehicle mismatch, see REQ-CLI-004 in section 4 |
| Severity | S3 degraded: the cabin is pre-conditioned 0.5 °C below the requested value, and the command is reported OK |
| Component suspected | gateway (TCU-GW-2): encoding of the HVAC set point into the Body ECU raw signal |
| Detected by | `03_e2e/climate.robot` › `Climate start applies the requested set point`<br>`03_e2e/gateway_adb.robot` › `VHAL mirror follows the Body ECU for doors, climate and chargings` |
| Reproducibility | always: failed in 6 of 6 runs (last run 2026-11-28T18:16:09: FAIL) |
| Build | TCU_GW2_SW_4.12.0, CVB_API_1.8.3, BCM4_SW_2.7.1 |

## 1. Observed behaviour

REQ-CLI-001 requires the requested set point to be applied **with 0.5 °C resolution**: within 10 s the Body ECU set point
and the gateway VHAL `HVAC_TEMPERATURE_SET` must equal the requested value.

For values with half degrees the Body ECU and the gateway end at the **integer degree below**:
22.5 → 22.0, 19.5 → 19.0, 21.5 → 21.0. Whole degrees (22.0, 16.0, 28.0) are applied correctly. The command is
`COMPLETED / OK`, and the backend keeps showing the requested value (22.5), so the user is never told.

Detected by (rows 22.5 and 19.5 fail, 22.0, 16.0 and 28.0 pass):
`Climate start applies the requested set point` (`robot/tests/03_e2e/climate.robot`, tags
`req:REQ-CLI-001 req:REQ-CLI-004 req:REQ-ADB-002`), and by `VHAL mirror follows the Body ECU for doors, climate and
chargings` (`robot/tests/03_e2e/gateway_adb.robot`, set point 21.5 °C).

## 2. Reproduction steps

From the repository root, bench up (`docker compose up -d --wait`):

```bash
docker compose run --rm toolbox robot --variablefile robot/variables/bench_ci.py --outputdir results robot/tests/03_e2e/climate.robot robot/tests/03_e2e/gateway_adb.robot
```

Run of 2026-11-28 12:59:54Z (toolbox):

| target_temp_c | request_id | Backend | VHAL `HVAC_TEMPERATURE_SET` | Body ECU | Row |
|---|---|---|---|---|---|
| 22.0 | `6f31b941-34e6-4d3f-88a1-cc476ed29b36` | 22.0 | 22.0 | 22.0 | PASS |
| 22.5 | `9c739688-fd6d-4475-8d1a-944eeb882fa9` | 22.5 | **22.0** | **22.0** | FAIL |
| 16.0 | `a9f8018c-98e8-4fe8-827d-efb3845c3ea6` | 16.0 | 16.0 | 16.0 | PASS |
| 28.0 | `d9b0c433-a6a6-4e42-b98d-0d3a2e690df2` | 28.0 | 28.0 | 28.0 | PASS |
| 19.5 | `3dd379fe-5585-416b-881f-fa8c0cc040d7` | 19.5 | **19.0** | **19.0** | FAIL |
| 21.5 (VHAL test) | `432fc005-e9ce-4129-8227-af619ed1aa58` | 21.5 | **21.0** | **21.0** | FAIL |

**Manual reproduction without Robot** (only `curl`, for the supplier):
[evidence/RCA-002/repro_curl.sh](evidence/RCA-002/repro_curl.sh). It resets the bench, sends
`POST /climate/start {"target_temp_c": 22.5}`, then reads what the vehicle applied (gateway VHAL mirror through its
telematics receiver, `GET :8081/telematics/state`) and what the backend shows, and resets again:

```bash
sh docs/rca/evidence/RCA-002/repro_curl.sh                                 # bench default ports
BACKEND=http://localhost:8001 sh docs/rca/evidence/RCA-002/repro_curl.sh   # this machine (.env BACKEND_PORT=8001)
TEMP=19.5 sh docs/rca/evidence/RCA-002/repro_curl.sh                       # any x.5 value
```

Run on 2026-11-28 13:13:37Z (host): HTTP 200, `request_id` `d06a52f5-96aa-416b-bcc2-c24d008ba5dc`, gateway
`HVAC_TEMPERATURE_SET: 22.0`, backend `target_temp_c: 22.5`
([evidence/RCA-002/repro_curl_output.txt](evidence/RCA-002/repro_curl_output.txt),
DLT lines in [evidence/RCA-002/dlt_curl_repro.txt](evidence/RCA-002/dlt_curl_repro.txt)). Same result as the Robot run,
so the defect does not depend on the test suite.

## 3. Evidence

### 3.1 REST API

The command endpoint accepts the value and the command ends `COMPLETED / OK` for every row (DLT `command result …
status=COMPLETED reason=OK`, 3.3). `/vehicle/status` shows the requested value (`climate.target_temp_c=22.5`).
Failure messages of the step `the set point is "<t>" °C on the backend, the gateway and the Body ECU within 10s`
([evidence/RCA-002/robot_failures.txt](evidence/RCA-002/robot_failures.txt)):

```
nodes disagree: backend climate.target_temp_c=22.5 (expected 22.5), VHAL HVAC_TEMPERATURE_SET=22.0 (expected 22.5), Body ECU target_temp_c=22.0 (expected 22.5)
nodes disagree: backend climate.target_temp_c=19.5 (expected 19.5), VHAL HVAC_TEMPERATURE_SET=19.0 (expected 19.5), Body ECU target_temp_c=19.0 (expected 19.5)
nodes disagree: backend climate.target_temp_c=21.5 (expected 21.5), VHAL HVAC_TEMPERATURE_SET=21.0 (expected 21.5), Body ECU target_temp_c=21.0 (expected 21.5)
```

**Published contract** (`GET /openapi.json`, 2026-11-28 12:40:11Z,
[evidence/RCA-002/openapi_half_degree.txt](evidence/RCA-002/openapi_half_degree.txt)): the endpoint description of
`/climate/start` promises *"16.0 - 28.0 degC, **0.5 degC steps**"*, and the `.proto` delivered with the bench defines
the raw signal with 0.5 °C per LSB (`45 -> 22.5 degC`). The behaviour observed (1 °C steps) contradicts both.

**Manual reproduction** ([evidence/RCA-002/repro_curl_output.txt](evidence/RCA-002/repro_curl_output.txt)):

```
POST /climate/start {"target_temp_c": 22.5} -> HTTP 200, request_id d06a52f5-96aa-416b-bcc2-c24d008ba5dc
gateway  GET :8081/telematics/state  -> "HVAC_TEMPERATURE_SET": 22.0
backend  GET /vehicle/status         -> "climate":{"active":true,"target_temp_c":22.5,"cabin_temp_c":21.5}
```

DLT of the same request: `temperature encoded temp_c=22.5 raw=44 quantize=floor_integer` (gateway), then
`SetClimate received … target_raw=44` (Body ECU).

### 3.2 ADB (VHAL, journal, logcat)

The VHAL value read over ADB (`/data/vendor/vhal/props.json`) is in the failure messages above (`HVAC_TEMPERATURE_SET=22.0`).
Gateway calibration and logcat ([evidence/RCA-002/adb_calibration_journal_logcat.txt](evidence/RCA-002/adb_calibration_journal_logcat.txt)):

```
/vendor/etc/calibration/tcu_cal.json (TCU_GW2_CAL_P4.12.0):  "hvac_temp_scale": 2,  "hvac_temp_quantize": "floor_integer"
I VehicleHal: HVAC_TEMPERATURE_SET raw=44 (22.0C) HVAC_POWER_ON=1 (req=9c739688-…)      <- requested 22.5
I VehicleHal: HVAC_TEMPERATURE_SET raw=38 (19.0C) HVAC_POWER_ON=1 (req=3dd379fe-…)      <- requested 19.5
```

The journal keeps the requested value (`"params": {"target_temp_c": 22.5}`, `"state": "COMPLETED"`).

### 3.3 DLT logs (all three nodes, time ordered)

Full extract: [evidence/RCA-002/dlt_half_degree_set_points.txt](evidence/RCA-002/dlt_half_degree_set_points.txt).

The gateway logs how it encodes every set point (`TCU1 TCU HVAC`). Whole degrees and half degrees side by side:

```
12:59:57.290339Z TCU1 TCU  HVAC DEBUG temperature encoded temp_c=22.0 raw=44 quantize=floor_integer
12:59:58.621221Z TCU1 TCU  HVAC DEBUG temperature encoded temp_c=22.5 raw=44 quantize=floor_integer
13:00:11.832689Z TCU1 TCU  HVAC DEBUG temperature encoded temp_c=19.5 raw=38 quantize=floor_integer
```

Request `9c739688…` (22.5 °C), the value travels unchanged until the gateway, then as raw 44 (22.0 °C):

```
12:59:58.609598Z CLD1 API  CMD  INFO  dispatching to vehicle req=9c739688-… command=CLIMATE_START
12:59:58.620616Z TCU1 TCU  CMD  INFO  remote command received req=9c739688-… params={"target_temp_c":22.5}
12:59:58.621348Z TCU1 TCU  GRPC INFO  SetClimate -> req=9c739688-… deadline_ms=1500 peer=body-ecu:50051
12:59:58.622160Z BCM4 BODY HVAC INFO  SetClimate received req=9c739688-… action=CLIMATE_START target_raw=44
12:59:58.676674Z BCM4 BODY HVAC INFO  SetClimate done req=9c739688-… active=True target_raw=44
12:59:58.678116Z TCU1 TCU  CMD  INFO  command finished req=9c739688-… result=COMPLETED reason=OK elapsed_ms=56
12:59:58.682725Z TCU1 TCU  SYNC INFO  body state changed seq=1 door_lock=1 hvac_on=1 hvac_set=22.0 chg=IDLE soc=42
12:59:58.685604Z CLD1 API  TLM  INFO  state report applied seq=1 doors_locked=True hvac=True chg=IDLE soc=42
```

Raw signal of the contract (`env/proto/vehicle_ecu.proto`, published with the bench): 0.5 °C per LSB, `44 -> 22.0`,
`45 -> 22.5`. So 22.5 °C should travel as **45**; the gateway sends **44**.

### 3.4 Network trace

Bench captures of scenario S02 (climate start 22.5 °C)
([evidence/RCA-002/pcap_s02_state_report.txt](evidence/RCA-002/pcap_s02_state_report.txt)): the state report the gateway
sends to the backend carries `target_temp_c: 22.0` in this build (`traces/samples/…`, frames 70 and 112) and
`22.5` on the golden bench (`traces/reference/…`, frames 65 and 128).

## 4. Analysis

1. **The backend forwards the value unchanged** (fact): `params={"target_temp_c":22.5}` on the gateway (3.3).
2. **The gateway drops the half degree when encoding** (fact): its own log says
   `temp_c=22.5 raw=44 quantize=floor_integer` and `temp_c=19.5 raw=38`; the Body ECU receives `target_raw=44` / `38`.
   With 0.5 °C per LSB the right values are 45 and 39. The encoding behaves as "integer degrees × 2" (floor of the
   temperature, then scale), which is what `quantize=floor_integer` says.
3. **The Body ECU applies what it receives** (fact): `SetClimate done … target_raw=44`; no error, `COMPLETED / OK`.
4. **The gateway mirror agrees with the Body ECU** (fact): `hvac_set=22.0` in the SYNC line and in the VHAL value read
   over ADB. So REQ-ADB-002 (mirror = Body ECU) holds; what is wrong is the value both of them hold.
5. **The backend shows the requested value, not the vehicle one** (fact for what is shown, hypothesis for why): the
   gateway sent a state report right after `hvac_set=22.0` (`state report sent seq=1`, `state report applied seq=1`),
   but `/vehicle/status` keeps `target_temp_c=22.5`. The same was seen in RCA-001 (backend 35.0, Body ECU 28.0). This
   breaks REQ-CLI-004 and hides this defect from the user. Whether the backend ignores the reported set point or the
   report does not carry it cannot be told from the logs (the payload is not logged); the PCAP of the state report
   would decide it (section 8). It is a second defect in the backend, see section 5.

Whole degrees are not affected (22.0, 16.0, 28.0 pass), which is consistent with an integer-degree encoding.

## 5. Root cause

The gateway (TCU_GW2_SW_4.12.0) encodes the HVAC set point with integer-degree quantization
(`quantize=floor_integer` in its own log) before scaling to the 0.5 °C raw signal, so any x.5 °C is sent as x.0 °C.
Confirmed over ADB (3.2): the mode is the gateway calibration parameter `hvac_temp_quantize: "floor_integer"`
(calibration `TCU_GW2_CAL_P4.12.0`), with `hvac_temp_scale: 2`.

Contributing, separate defect (backend, REQ-CLI-004): `/vehicle/status` reports the requested set point instead of the
one reported by the vehicle, which hides the difference from the user. Recorded as
[RCA-003](RCA-003-backend-shows-requested-set-point.md), with its own test.

## 6. Impact

- Every set point with half degrees is applied 0.5 °C lower, while the app shows the requested value and `OK`.
- REQ-CLI-001 (0.5 °C resolution) is not met: in practice the resolution is 1 °C.
- Combined with RCA-001: 28.5 °C is not rejected by the API and becomes 28.0 °C at the gateway, so it is also not
  detected as out of range by the Body ECU.

## 7. Recommendation

- Gateway: encode the set point as `round(temp_c × 2)` (0.5 °C per LSB) instead of integer degrees; if the mode comes from
  the calibration, deliver the calibration with a rounding mode that keeps the half degree and document the values.
- Backend: `/vehicle/status` must show the set point reported by the vehicle (REQ-CLI-004), so a mismatch becomes visible.
- Regression tests: `Climate start applies the requested set point` (rows 22.5 and 19.5) and
  `VHAL mirror follows the Body ECU for doors, climate and chargings` (21.5 °C). Both stay red until the fix.
- Verification after the fix: both tests green; whole degrees and the limits 16.0 / 28.0 still pass.

## 8. Evidence still to collect

All evidence planned for this RCA is collected: REST (Robot, `curl`), OpenAPI, DLT, ADB calibration / journal / logcat
([adb_calibration_journal_logcat.txt](evidence/RCA-002/adb_calibration_journal_logcat.txt)) and PCAP S02
([pcap_s02_state_report.txt](evidence/RCA-002/pcap_s02_state_report.txt)).

## 9. Run history

Appended by `update_rca_reproducibility.py` (skill `record-rca`); do not edit by hand.

<!-- run-history:start -->
| Run (runner clock) | Where | Test | Result | Failed rows |
|---|---|---|---|---|
| 2026-11-28T12:59:54 | toolbox | `03_e2e/climate.robot` › Climate start applies the requested set point | FAIL | 2 of 5 |
| 2026-11-28T12:59:54 | toolbox | `03_e2e/gateway_adb.robot` › VHAL mirror follows the Body ECU for doors, climate and chargings | FAIL | - |
| 2026-11-28T13:52:45 | toolbox | `03_e2e/climate.robot` › Climate start applies the requested set point | FAIL | 2 of 5 |
| 2026-11-28T13:52:45 | toolbox | `03_e2e/gateway_adb.robot` › VHAL mirror follows the Body ECU for doors, climate and chargings | FAIL | - |
| 2026-11-28T14:26:32 | toolbox | `03_e2e/climate.robot` › Climate start applies the requested set point | FAIL | 2 of 5 |
| 2026-11-28T14:26:32 | toolbox | `03_e2e/gateway_adb.robot` › VHAL mirror follows the Body ECU for doors, climate and chargings | FAIL | - |
| 2026-11-28T17:44:29 | ci | `03_e2e/climate.robot` › Climate start applies the requested set point | FAIL | 2 of 5 |
| 2026-11-28T17:44:29 | ci | `03_e2e/gateway_adb.robot` › VHAL mirror follows the Body ECU for doors, climate and chargings | FAIL | - |
| 2026-11-28T18:04:27 | toolbox | `03_e2e/climate.robot` › Climate start applies the requested set point | FAIL | 2 of 5 |
| 2026-11-28T18:04:27 | toolbox | `03_e2e/gateway_adb.robot` › VHAL mirror follows the Body ECU for doors, climate and chargings | FAIL | - |
| 2026-11-28T18:16:09 | toolbox | `03_e2e/climate.robot` › Climate start applies the requested set point | FAIL | 2 of 5 |
| 2026-11-28T18:16:09 | toolbox | `03_e2e/gateway_adb.robot` › VHAL mirror follows the Body ECU for doors, climate and chargings | FAIL | - |
<!-- run-history:end -->

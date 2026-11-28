# RCA-001: Climate set point outside [16.0, 28.0] °C is accepted and executed

| Field | Value |
|---|---|
| Requirement(s) violated | REQ-CLI-002 |
| Severity | S3 degraded: the user gets a different temperature than requested, and the app is told the command succeeded |
| Component suspected | backend (missing input validation); gateway and Body ECU do not report the problem either |
| Detected by | `02_api/climate.robot` › `Climate set point outside the allowed range is rejected` |
| Reproducibility | always: failed in 2 of 2 runs (last run 2026-11-28T12:17:42: FAIL) |
| Build | TCU_GW2_SW_4.12.0, CVB_API_1.8.3, BCM4_SW_2.7.1 |

## 1. Observed behaviour

REQ-CLI-002 says that a `target_temp_c` outside [16.0, 28.0] must be rejected by the API with **HTTP 422**
and that **no command is forwarded to the vehicle**. Both parts fail:

- the API answers **HTTP 200 `ACCEPTED`** for 15.5, 28.5, 35.0 and -5 °C;
- the command is sent to the gateway, forwarded to the Body ECU and finishes **`COMPLETED`, reason `OK`**.
  The Body ECU silently clamps the value to its own limits, so the user does not get the requested temperature
  and nobody is told.

Detected by `Climate set point outside the allowed range is rejected`
(`robot/tests/02_api/climate.robot`, from `features/REQ-CLI/climate.feature`, tags `req:REQ-CLI-002 api negative`).

## 2. Reproduction steps

From the repository root, bench up (`docker compose up -d --wait`):

```bash
docker compose run --rm toolbox robot --variablefile robot/variables/bench_ci.py --outputdir results robot/tests/02_api/climate.robot
```

Each Examples row resets the bench, then sends `POST /climate/start {"target_temp_c": <value>}`.
Request ids of the run of 2026-11-28 12:17:43Z:

| target_temp_c | request_id | HTTP |
|---|---|---|
| 15.5 | `24f49c51-05db-43bb-b9a9-eec53184639f` | 200 (expected 422) |
| 28.5 | `60c27392-c73c-4106-97a5-1bea146c33a9` | 200 (expected 422) |
| 35.0 | `e167ed50-7fb3-4157-8587-68cb0b0b7978` | 200 (expected 422) |
| -5 | `0f81e06a-71a3-4925-91fc-786d501f1b90` | 200 (expected 422) |

Same result in the previous run of 12:15:07Z (request ids `87bd528d…`, `699d787a…`, `fdc3c3e7…`, `7e29990d…`).
Control case: `Charging target outside the allowed range is rejected` (`02_api/charging.robot`) passes in the same
run, so the backend does validate charging targets (422 for 49, 5, 0, -1, 101, 9999) but not climate set points.

## 3. Evidence

### 3.1 REST API

Failure message of the step `Then the backend answers HTTP 422`, row 15.5
(full extract: [evidence/RCA-001/api_responses_robot_run.txt](evidence/RCA-001/api_responses_robot_run.txt)):

```
POST /climate/start -> 200 {"request_id":"24f49c51-05db-43bb-b9a9-eec53184639f","command":"CLIMATE_START",
"status":"ACCEPTED","submitted_at":"2026-11-28T12:17:43.303Z","message":"command queued on vehicle; ..."}: 200 != 422
```

### 3.2 ADB (VHAL, journal, logcat)

Not collected yet (see section 8, items 1 and 2). The DLT lines below already show that the gateway received the
commands.

### 3.3 DLT logs (all three nodes, time ordered)

Full extract of the 4 requests: [evidence/RCA-001/dlt_out_of_range_climate.txt](evidence/RCA-001/dlt_out_of_range_climate.txt).
Request `24f49c51…` (15.5 °C):

```
12:17:43.303344Z CLD1 API  CMD  INFO  dispatching to vehicle req=24f49c51-… command=CLIMATE_START tcu=http://ecu-gateway:8081
12:17:43.315109Z TCU1 TCU  CMD  INFO  remote command received req=24f49c51-… command=CLIMATE_START params={"target_temp_c":15.5}
12:17:43.315885Z TCU1 TCU  GRPC INFO  SetClimate -> req=24f49c51-… deadline_ms=1500 peer=body-ecu:50051
12:17:43.316858Z CLD1 API  CMD  INFO  accepted by tcu req=24f49c51-… tcu_result=QUEUED queue_depth=1
12:17:43.316863Z BCM4 BODY HVAC INFO  SetClimate received req=24f49c51-… action=CLIMATE_START target_raw=30
12:17:43.317481Z BCM4 BODY HVAC WARN  target out of range, clamped req=24f49c51-… requested_raw=30 clamped_raw=32
12:17:43.369787Z TCU1 TCU  GRPC INFO  SetClimate <- req=24f49c51-… result=OK detail=hvac on target_raw=32 elapsed_ms=53
12:17:43.370276Z TCU1 TCU  CMD  INFO  command finished req=24f49c51-… command=CLIMATE_START result=COMPLETED reason=OK elapsed_ms=54
```

What the Body ECU received for each request (raw signal, 0.5 °C per LSB, valid 32..56 = 16.0..28.0 °C):

| Requested | Raw sent by the gateway | Body ECU | Result reported |
|---|---|---|---|
| 15.5 °C | 30 (15.0 °C) | `target out of range, clamped` → 32 (16.0 °C) | COMPLETED / OK |
| 28.5 °C | 56 (28.0 °C) | accepted as in range, no warning | COMPLETED / OK |
| 35.0 °C | 70 (35.0 °C) | `target out of range, clamped` → 56 (28.0 °C) | COMPLETED / OK |
| -5 °C | -10 (-5.0 °C) | `target out of range, clamped` → 32 (16.0 °C) | COMPLETED / OK |

### 3.4 Network trace

Not collected yet (see section 8, item 3).

## 4. Analysis

Causal chain, each link with the evidence that proves it:

1. **The backend does not validate `target_temp_c`** (fact): HTTP 200 instead of 422 for the four values (3.1), and
   `dispatching to vehicle` in the backend log for each of them (3.3). Charging targets ARE validated in the same build
   (control case, section 2), so validation exists in the API but is missing or not applied for climate.
2. **The command reaches the vehicle** (fact): `remote command received` on the gateway with the original value in
   `params`, then `SetClimate ->` to the Body ECU (3.3). This is the second part of REQ-CLI-002 that fails.
3. **No layer reports the problem** (fact): the Body ECU clamps out-of-range raw values and only logs a `WARN`; it
   answers `OK`, the gateway reports `COMPLETED / OK` (3.3).
4. **28.5 °C is not even recognised as out of range by the Body ECU** (fact for the raw value, hypothesis for the
   cause): the gateway sent raw 56 (28.0 °C) instead of 57 (28.5 °C). This matches the integer-degree encoding that
   would also break the 0.5 °C resolution of REQ-CLI-001; it is a separate issue to confirm with the e2e climate tests
   (`03_e2e/climate.robot`, rows 22.5 and 19.5).

Side observation, not part of the defect (artefact of the test cadence): after each failing row the next row resets the
bench immediately (about 50 ms later). The reset reaches the Body ECU before the previous `SetClimate` is done
(`SetClimate done … active=False target_raw=44`, factory values) and clears the backend records, so the late result
callback is answered 404 (`result for unknown command`). This changes nothing in the verdict: the 200 and the
forwarding happen before the reset.

## 5. Root cause

The backend `POST /climate/start` accepts and forwards any `target_temp_c` without checking the [16.0, 28.0] range
required by REQ-CLI-002 (component: backend CVB_API_1.8.3, request validation of the climate endpoint). The
downstream nodes do not compensate: the Body ECU clamps silently and the command is reported as successful.

## 6. Impact

- The user (or app) asks for 35 °C and gets 28 °C, or asks for -5 °C and gets 16 °C, while the app shows
  `COMPLETED / OK`: wrong feedback, no error to show.
- Invalid values travel over the in-vehicle network; the system relies on the Body ECU clamp as the only protection.
- Any other client of the API (not only the official app) can send arbitrary set points.

## 7. Recommendation

- Validate `target_temp_c` in the backend (range [16.0, 28.0], step 0.5) and answer 422 without dispatching.
- Defence in depth: the gateway should reject raw values outside 32..56 with `FAILED / ECU_REJECTED` instead of
  forwarding them; the Body ECU should answer `REJECTED` instead of clamping and answering `OK`.
- Regression test: `Climate set point outside the allowed range is rejected` (`robot/tests/02_api/climate.robot`,
  tags `req:REQ-CLI-002 regression`). It stays red until the fix; when the 422 is fixed it will also check, with
  `no command reaches the vehicle`, that nothing is forwarded.
- Verification after the fix: the same test green, plus the boundaries 16.0 and 28.0 still accepted
  (`03_e2e/climate.robot`).

## 8. Evidence still to collect

1. **ADB, gateway command journal** (`/data/misc/telematics/command_journal.jsonl`): the 4 request ids with
   `state=COMPLETED`, proof on the ECU itself that the command was executed.
2. **ADB, logcat `TelematicsSvc`**: `onRemoteCommand id=… type=CLIMATE_START` and `result=COMPLETED` lines.
3. **PCAP** (`traces/pcap/live/tcu_*.pcap` covering 12:17:43Z): `POST /telematics/command` with the out-of-range value
   and the `SetClimate` gRPC call with `target_temp_raw=30/56/70/-10`, frame numbers and times.
4. **OpenAPI** (`GET /openapi.json`): whether the published schema of `/climate/start` declares the 16-28 limits
   (it would show whether the contract and the implementation disagree).
5. **Single manual reproduction** with `curl` (one value), independent of Robot, for the supplier.

## 9. Run history

Appended by `update_rca_reproducibility.py` (skill `record-rca`); do not edit by hand. The first row was added by
hand: its `output.xml` was overwritten by the next run, so it comes from the console output of that run.

<!-- run-history:start -->
| Run (runner clock) | Where | Test | Result | Failed rows |
|---|---|---|---|---|
| 2026-11-28T12:15:07 | toolbox | `02_api/climate.robot` › Climate set point outside the allowed range is rejected | FAIL | 4 of 4 |
| 2026-11-28T12:17:42 | toolbox | `02_api/climate.robot` › Climate set point outside the allowed range is rejected | FAIL | 4 of 4 |
<!-- run-history:end -->

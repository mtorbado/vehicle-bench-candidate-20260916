# RCA-004: Charging stop is silently dropped by the gateway and never completes

| Field | Value |
|---|---|
| Requirement(s) violated | REQ-API-003, REQ-ECU-002, REQ-CHG-002, REQ-LOG-001 |
| Severity | S2 function lost: remote charging cannot be stopped, and the app is never told (the command stays `ACCEPTED`) |
| Component suspected | gateway (TCU-GW-2): command dispatch table (name of the charging stop command) |
| Detected by | `02_api/api_contract.robot` › `Command endpoint returns the accepted contract and reaches final status`<br>`03_e2e/charging.robot` › `Charging stop stops charging on all nodes`<br>`04_diagnostics/body_ecu_interaction.robot` › `Gateway forwards every command exactly once`<br>`04_diagnostics/logs_and_traceability.robot` › `Every remote command is traceable across nodes` |
| Reproducibility | always: failed in 7 of 7 runs (last run 2026-11-28T18:16:09: FAIL) |
| Build | TCU_GW2_SW_4.12.0, CVB_API_1.8.3, BCM4_SW_2.7.1 |

## 1. Observed behaviour

`POST /charging/stop` is accepted (HTTP 200, `ACCEPTED`), but the command never reaches a terminal state: after 5 s
`GET /vehicle/commands/{request_id}` still says `ACCEPTED`. REQ-API-003 requires `COMPLETED` or `FAILED` with a reason
within 5 s, and REQ-ECU-002 requires that a command that cannot be executed is reported `FAILED`, never dropped silently.

The other five command endpoints reach a terminal state in the same run.

Detected by `Command endpoint returns the accepted contract and reaches final status`
(`robot/tests/02_api/api_contract.robot`, row `/charging/stop`). The e2e and diagnostics tests listed in **Detected by**
check the same flow on the vehicle side (charging must go back to `IDLE`, the gateway must forward the command to the
Body ECU); they are not runnable yet (steps pending) and will be counted when they run.

## 2. Reproduction steps

From the repository root, bench up (`docker compose up -d --wait`):

```bash
docker compose run --rm toolbox robot --variablefile robot/variables/bench_ci.py --outputdir results --test "Command endpoint returns the accepted contract and reaches final status" robot/tests/02_api/api_contract.robot
```

Run of 2026-11-28 14:10:09Z (toolbox)
([evidence/RCA-004/robot_failures.txt](evidence/RCA-004/robot_failures.txt)):

| Endpoint | request_id | Final state |
|---|---|---|
| /vehicle/lock | `a3fc6d9d-6f44-43df-99e0-ce302d8b8497` | COMPLETED / OK |
| /vehicle/unlock | `f642cbf8-afe9-4c2d-a1ca-ca958f7147c0` | FAILED / ECU_TIMEOUT (terminal, so REQ-API-003 holds; see section 4) |
| /climate/start | `eba14455-c86b-490b-b6d9-74d812deb95b` | COMPLETED / OK |
| /climate/stop | `0a9949d7-db1f-4863-9782-aa3e9b389d9f` | COMPLETED / OK |
| /charging/start | `7caa4eca-2b77-41df-a025-7f1ef28d542a` | COMPLETED / OK |
| **/charging/stop** | `c647b698-27e0-4cdc-b3fc-b85924017265` | **still ACCEPTED after 5 s** |

**Manual reproduction without Robot** (only `curl`, for the supplier):
[evidence/RCA-004/repro_curl.sh](evidence/RCA-004/repro_curl.sh). It resets the bench, starts charging (80 %), sends
`POST /charging/stop`, reads the stop command record 6 s later and the charging state on the backend and on the vehicle
(gateway VHAL mirror through its telematics receiver, `GET :8081/telematics/state`), and resets again:

```bash
sh docs/rca/evidence/RCA-004/repro_curl.sh                                 # bench default ports
BACKEND=http://localhost:8001 sh docs/rca/evidence/RCA-004/repro_curl.sh   # this machine (.env BACKEND_PORT=8001)
```

Run on 2026-11-28 14:21:11Z (host), stop request `924731c2-fb13-4049-9ad8-cc11596ecba6`: HTTP 200, the record still
`"status":"ACCEPTED","reason":null` after 6 s, and the vehicle **still charging**: `EV_CHARGE_STATE: CHARGING`, SOC from
44 % to 47 % after the stop ([evidence/RCA-004/repro_curl_output.txt](evidence/RCA-004/repro_curl_output.txt), DLT lines in
[evidence/RCA-004/dlt_curl_repro.txt](evidence/RCA-004/dlt_curl_repro.txt)). Same result as the Robot run.

## 3. Evidence

### 3.1 REST API

```
command c647b698-27e0-4cdc-b3fc-b85924017265 is still ACCEPTED
(Keyword 'Command Should Be Terminal' failed after retrying for 5 seconds)
```

**Published contract** (`GET /openapi.json`, 2026-11-28 12:40:11Z,
[evidence/RCA-004/openapi_command_names.txt](evidence/RCA-004/openapi_command_names.txt)):

- the backend names the commands with a closed list: `CommandRecord.command` enum
  `LOCK, UNLOCK, CLIMATE_START, CLIMATE_STOP, CHARGING_START, `**`CHARGING_STOP`**. The name the gateway knows,
  `CHARGE_STOP`, is not in the published contract;
- `GET /vehicle/commands/{request_id}`: *"Lifecycle of one remote command: ACCEPTED -> COMPLETED | FAILED."*; the
  vehicle reports the outcome with `POST /internal/commands/{request_id}/result` (`status` COMPLETED or FAILED,
  `reason` required). A command that stays `ACCEPTED` is outside the documented lifecycle.

**Manual reproduction** ([evidence/RCA-004/repro_curl_output.txt](evidence/RCA-004/repro_curl_output.txt)):

```
POST /charging/start {"target_soc_percent": 80} -> HTTP 200; then backend "state":"CHARGING","soc_percent":44, gateway "EV_CHARGE_STATE": "CHARGING"
POST /charging/stop                              -> HTTP 200, request_id 924731c2-fb13-4049-9ad8-cc11596ecba6
GET /vehicle/commands/924731c2-… (6 s later)     -> "status":"ACCEPTED","reason":null,"completed_at":null
charging 5 s after that                          -> backend "state":"CHARGING","soc_percent":47, gateway "EV_CHARGE_STATE": "CHARGING"
```

So the backend follows its contract (it sends `CHARGING_STOP`) and the gateway does not. It is a **naming
(spelling) mismatch of one command**: contract, backend and gateway all use `CHARGING_START`, but for the stop the
gateway uses `CHARGE_STOP` instead of `CHARGING_STOP`. The command arrives intact and is rejected only because its
name is not in the gateway table.

### 3.2 ADB (journal, logcat, calibration)

Gateway calibration, command journal and logcat
([evidence/RCA-004/adb_calibration_journal_logcat.txt](evidence/RCA-004/adb_calibration_journal_logcat.txt)):

```
/vendor/etc/calibration/tcu_cal.json (TCU_GW2_CAL_P4.12.0) command_map:
  {"LOCK": "door_lock", "UNLOCK": "door_unlock", "CLIMATE_START": "hvac_start", "CLIMATE_STOP": "hvac_stop",
   "CHARGING_START": "charge_start", "CHARGE_STOP": "charge_stop"}
journal: {"request_id": "c647b698-…", "command": "CHARGING_STOP", "params": {}, …, "state": "DROPPED"}
logcat:  W TelematicsSvc: dropped command id=c647b698-… type=CHARGING_STOP (no mapping)
```

Same for the `curl` request `924731c2…`.

### 3.3 DLT logs (all three nodes, time ordered)

Full extract: [evidence/RCA-004/dlt_charging_stop_dropped.txt](evidence/RCA-004/dlt_charging_stop_dropped.txt).
Request `c647b698…` of the Robot run, complete trace (4 lines, nothing after the drop):

```
14:10:14.679945Z CLD1 API  CMD  INFO  dispatching to vehicle req=c647b698-… command=CHARGING_STOP tcu=http://ecu-gateway:8081
14:10:14.690506Z TCU1 TCU  CMD  INFO  remote command received req=c647b698-… command=CHARGING_STOP params={}
14:10:14.691074Z TCU1 TCU  CMD  WARN  no handler for command, dropping req=c647b698-… command=CHARGING_STOP known=CHARGE_STOP,CHARGING_START,CLIMATE_START,CLIMATE_STOP,LOCK,UNLOCK
14:10:14.691908Z CLD1 API  CMD  INFO  accepted by tcu req=c647b698-… tcu_result=QUEUED queue_depth=1
```

Compared with any other command (e.g. a climate start in RCA-002), there is no `GRPC … ->` call to the Body ECU, no
`command finished` on the gateway and no `command result` on the backend.

**History on disk**: every `CHARGING_STOP` the gateway received since its log starts (2026-11-27) was dropped:
**8 received, 8 dropped** at the time of the Robot run (9 of 9 after the manual reproduction), and **no other command was ever dropped** (0 `no handler` lines for other commands).

### 3.4 Network trace

Bench captures of scenario S03 (charging start, stop)
([evidence/RCA-004/pcap_s03_charging_stop.txt](evidence/RCA-004/pcap_s03_charging_stop.txt)):

| Capture | `CHARGING_STOP` to the gateway | `SetCharging` (stop) to the Body ECU |
|---|---|---|
| `traces/samples/S03_charging_session.pcap` (this build) | frame 206 | **none** |
| `traces/reference/S03_charging_session.pcap` (golden) | frame 179 (same name) | frame 185 |

The golden bench receives the same name `CHARGING_STOP` and forwards it, so the regression is in this gateway build.

## 4. Analysis

1. **The backend sends the command as `CHARGING_STOP`** (fact): `dispatching to vehicle … command=CHARGING_STOP`, and the
   gateway receives exactly that name.
2. **The gateway has no handler with that name** (fact, from its own log): `no handler for command, dropping …
   known=CHARGE_STOP,CHARGING_START,…`. The list of known commands contains `CHARGE_STOP`, not `CHARGING_STOP`, while the
   start command is `CHARGING_START` on both sides. So the two sides disagree on the name of one command.
3. **The drop is silent** (fact): the gateway answers the backend `QUEUED` before dispatching (`accepted by tcu …
   tcu_result=QUEUED`), then drops the command without reporting a result. The backend never learns it, so the record
   stays `ACCEPTED` (REQ-API-003) and no `FAILED` with a reason is produced (REQ-ECU-002).
4. **Charging keeps going on the vehicle** (fact, manual reproduction): after the stop, `EV_CHARGE_STATE` stays
   `CHARGING` and the SOC keeps rising (44 → 47 %); no `SetCharging` for the stop reaches the Body ECU (only the 4 lines
   of the start in `dlt_curl_repro.txt`). REQ-CHG-002 is not met. The e2e test `Charging stop stops charging on all
   nodes` will check it automatically.
5. **Always reproducible** (fact): 9 of 9 receptions dropped in the logs on disk (Robot runs and the manual
   reproduction); it does not depend on timing.
6. **The command is not traceable across the three nodes** (fact, consequence of the drop): REQ-LOG-001 requires every
   remote command to be traceable by its `request_id` in the backend, gateway **and Body ECU** logs. The complete trace
   of `c647b698…` ([evidence/RCA-004/dlt_charging_stop_dropped.txt](evidence/RCA-004/dlt_charging_stop_dropped.txt)) has
   backend (`CLD1`) and gateway (`TCU1`) lines only, no Body ECU (`BCM4`) line, because the command never reaches it.
   `Every remote command is traceable across nodes` (`04_diagnostics/logs_and_traceability.robot`, in **Detected by**)
   fails on the `/charging/stop` row in every run. It is the same defect, not a separate logging problem: once the
   command is forwarded, the Body ECU logs it like the other commands.

Side observation, not part of this defect: in the same run `/vehicle/unlock` ended `FAILED / ECU_TIMEOUT`. It reached a
terminal state, so it does not break REQ-API-003, but it points to the gRPC deadline of door commands (REQ-LCK-003,
REQ-NET-001). It will be analysed with the e2e locking and the PCAP tests.

## 5. Root cause

The gateway command dispatch table (TCU_GW2_SW_4.12.0) maps the charging stop command under the name `CHARGE_STOP`,
while the backend (CVB_API_1.8.3) sends `CHARGING_STOP`, the name of its published contract; the gateway drops unknown commands with only a `WARN` log line
and no result to the cloud. Confirmed over ADB (3.2): the table is the `command_map` of the gateway calibration `TCU_GW2_CAL_P4.12.0`
(`/vendor/etc/calibration/tcu_cal.json`), entry `"CHARGE_STOP": "charge_stop"`.

## 6. Impact

- Remote charging cannot be stopped from the app: the vehicle keeps charging up to its target.
- The app waits forever: the command never ends, no error is shown.
- Any unknown command name is dropped the same way, so the gateway hides integration mistakes instead of reporting them.

## 7. Recommendation

- Align the command name between backend and gateway (`CHARGING_STOP` on both, as `CHARGING_START`).
- Gateway: a command without handler must be reported to the cloud as `FAILED` with a reason (e.g. `UNKNOWN_COMMAND`)
  instead of being dropped (REQ-ECU-002).
- Regression tests: the three tests in **Detected by**.
- Verification after the fix: the `/charging/stop` row green, charging back to `IDLE` on the three nodes.

## 8. Evidence still to collect

All evidence planned for this RCA is collected: REST (Robot, `curl`), OpenAPI, DLT, ADB calibration / journal / logcat
([adb_calibration_journal_logcat.txt](evidence/RCA-004/adb_calibration_journal_logcat.txt)) and PCAP S03
([pcap_s03_charging_stop.txt](evidence/RCA-004/pcap_s03_charging_stop.txt)).

## 9. Run history

Appended by `update_rca_reproducibility.py` (skill `record-rca`); do not edit by hand.

Note on the run 2026-11-28T16:48:05 of `Every remote command is traceable across nodes` ("6 of 6"): 5 of those rows
failed because of a test bug (the logcat read timed out after 20 s, `adb shell failed: -15`), fixed in the same branch
(`Get Logcat Lines`). Only the `/charging/stop` row is this defect; the re-run of 16:54:14 after the fix fails only that
row ("1 of 6").

<!-- run-history:start -->
| Run (runner clock) | Where | Test | Result | Failed rows |
|---|---|---|---|---|
| 2026-11-28T14:10:09 | toolbox | `02_api/api_contract.robot` › Command endpoint returns the accepted contract and reaches final status | FAIL | 1 of 6 |
| 2026-11-28T14:26:32 | toolbox | `03_e2e/charging.robot` › Charging stop stops charging on all nodes | FAIL | 5 of 5 |
| 2026-11-28T16:48:05 | toolbox | `04_diagnostics/body_ecu_interaction.robot` › Gateway forwards every command exactly once | FAIL | 1 of 6 |
| 2026-11-28T16:48:05 | toolbox | `04_diagnostics/logs_and_traceability.robot` › Every remote command is traceable across nodes | FAIL | 6 of 6 |
| 2026-11-28T16:54:14 | toolbox | `04_diagnostics/logs_and_traceability.robot` › Every remote command is traceable across nodes | FAIL | 1 of 6 |
| 2026-11-28T17:44:29 | ci | `02_api/api_contract.robot` › Command endpoint returns the accepted contract and reaches final status | FAIL | 1 of 6 |
| 2026-11-28T17:44:29 | ci | `03_e2e/charging.robot` › Charging stop stops charging on all nodes | FAIL | 5 of 5 |
| 2026-11-28T17:44:29 | ci | `04_diagnostics/body_ecu_interaction.robot` › Gateway forwards every command exactly once | FAIL | 1 of 6 |
| 2026-11-28T17:44:29 | ci | `04_diagnostics/logs_and_traceability.robot` › Every remote command is traceable across nodes | FAIL | 1 of 6 |
| 2026-11-28T18:04:27 | toolbox | `02_api/api_contract.robot` › Command endpoint returns the accepted contract and reaches final status | FAIL | 1 of 6 |
| 2026-11-28T18:04:27 | toolbox | `03_e2e/charging.robot` › Charging stop stops charging on all nodes | FAIL | 5 of 5 |
| 2026-11-28T18:04:27 | toolbox | `04_diagnostics/body_ecu_interaction.robot` › Gateway forwards every command exactly once | FAIL | 1 of 6 |
| 2026-11-28T18:04:27 | toolbox | `04_diagnostics/logs_and_traceability.robot` › Every remote command is traceable across nodes | FAIL | 1 of 6 |
| 2026-11-28T18:16:09 | toolbox | `02_api/api_contract.robot` › Command endpoint returns the accepted contract and reaches final status | FAIL | 1 of 6 |
| 2026-11-28T18:16:09 | toolbox | `03_e2e/charging.robot` › Charging stop stops charging on all nodes | FAIL | 5 of 5 |
| 2026-11-28T18:16:09 | toolbox | `04_diagnostics/body_ecu_interaction.robot` › Gateway forwards every command exactly once | FAIL | 1 of 6 |
| 2026-11-28T18:16:09 | toolbox | `04_diagnostics/logs_and_traceability.robot` › Every remote command is traceable across nodes | FAIL | 1 of 6 |
<!-- run-history:end -->

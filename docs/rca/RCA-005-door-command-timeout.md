# RCA-005: Door commands reported FAILED (ECU_TIMEOUT) although the doors moved

| Field | Value |
|---|---|
| Requirement(s) violated | REQ-LCK-003, REQ-NET-001, REQ-LOG-002 |
| Severity | S2 function lost: about one door command in three is reported to the app as failed while the doors did move, so the app shows the wrong lock state to the user |
| Component suspected | gateway (TCU-GW-2): gRPC deadline of `SetDoorLock` (600 ms) shorter than the Body ECU door actuation (up to 800 ms on the bench, up to 1 s by requirement) |
| Detected by | `03_e2e/central_locking.robot` › `Lock and unlock cycles never fail`<br>`03_e2e/central_locking.robot` › `Lock command locks the doors on all nodes`<br>`03_e2e/central_locking.robot` › `Unlock command unlocks the doors on all nodes`<br>`04_diagnostics/grpc_deadlines.robot` › `No SetDoorLock stream is cancelled by the gateway`<br>`04_diagnostics/logs_and_traceability.robot` › `Nominal flows produce no gateway errors` |
| Reproducibility | always: failed in 5 of 5 runs (last run 2026-11-28T18:16:09: FAIL) |
| Build | TCU_GW2_SW_4.12.0, CVB_API_1.8.3, BCM4_SW_2.7.1 |

## 1. Observed behaviour

REQ-LCK-003: lock/unlock commands shall complete with `COMPLETED` whenever the Body ECU actuates successfully; door
actuation takes up to 1 s; over 20 consecutive cycles 0 commands shall be `FAILED`; a command reported `FAILED` shall
not have changed the vehicle state. REQ-NET-001: the gRPC deadlines of the gateway shall accommodate those actuation
times, with no `SetDoorLock` stream cancelled (`RST_STREAM`) by the gateway.

Measured (never retried) over 20 cycles = 40 commands: **13 of 40 `FAILED / ECU_TIMEOUT`**, and in **13 of 13** the Body
ECU moved the doors anyway (`executed_anyway=True`). The defect is intermittent from the outside (it depends on the
actuation time of each command), but fully deterministic once the actuation time is known (section 4).

## 2. Reproduction steps

From the repository root, bench up (`docker compose up -d --wait`):

```bash
docker compose run --rm toolbox robot --variablefile robot/variables/bench_ci.py --outputdir results --test "Lock and unlock cycles never fail" robot/tests/03_e2e/central_locking.robot
```

Run of 2026-11-28 14:26:32Z (toolbox): 13 of 40 not COMPLETED, all `FAILED / ECU_TIMEOUT`, all executed by the Body ECU
([evidence/RCA-005/robot_failures.txt](evidence/RCA-005/robot_failures.txt), one line per command with request id, status,
reason and physical door state 1.5 s later).

**Manual reproduction without Robot** (only `curl`):
[evidence/RCA-005/repro_curl.sh](evidence/RCA-005/repro_curl.sh). It resets the bench, runs `CYCLES` (default 10) cycles of
unlock + lock, and for each command prints the final record and the door state of the vehicle 1.5 s later (gateway VHAL
mirror through its telematics receiver, `GET :8081/telematics/state`):

```bash
sh docs/rca/evidence/RCA-005/repro_curl.sh                                 # bench default ports
BACKEND=http://localhost:8001 sh docs/rca/evidence/RCA-005/repro_curl.sh   # this machine (.env BACKEND_PORT=8001)
CYCLES=20 sh docs/rca/evidence/RCA-005/repro_curl.sh                       # the 20 cycles of the requirement
```

Run on 2026-11-28 14:31:41Z (host): **3 of 20 `FAILED / ECU_TIMEOUT`** (`elapsed_ms` 605-606)
([evidence/RCA-005/repro_curl_output.txt](evidence/RCA-005/repro_curl_output.txt), DLT lines of the 3 failed commands in
[evidence/RCA-005/dlt_curl_repro.txt](evidence/RCA-005/dlt_curl_repro.txt)).

**Also seen in CI, on REQ-LOG-002** ([evidence/RCA-005/ci_nominal_flows.txt](evidence/RCA-005/ci_nominal_flows.txt)).
`Nominal flows produce no gateway errors` (`04_diagnostics/logs_and_traceability.robot`) sends six nominal commands, two of
them door commands, and requires no `ERROR` line in the gateway log. It **passed locally** (2026-11-28 16:52, door
actuations 481 and 288 ms) and **failed in GitHub Actions** (job logs 124897700242, regression scope, fresh bench) with the
two `ERROR` lines that this defect writes:

```
TCU1 TCU  GRPC ERROR SetDoorLock failed req=145ac1fe-… grpc_code=DEADLINE_EXCEEDED elapsed_ms=602 detail=Deadline Exceeded
TCU1 TCU  CMD  ERROR command finished req=145ac1fe-… command=LOCK result=FAILED reason=ECU_TIMEOUT elapsed_ms=602
```

The CI run is not in the run history below: only its console log was available, not its `output.xml`.

The next CI run (2026-11-28 17:44:29, artefact `robot-results` with the bench logs) confirms the mechanism: the same test
**passed**, its door actuations were 292 ms (unlock `492808af…`) and 276 ms (lock `2f61ebd6…`) in `bench/body_ecu.dlt`; of
the 15 door commands of that run, the only `FAILED` one had an actuation of 787 ms and the `COMPLETED` ones 254-591 ms.
This run is in the run history (`ci`).

## 3. Evidence

### 3.1 REST API

Robot (first lines, full list in `robot_failures.txt`):

```
13 of 40 lock/unlock commands not COMPLETED:
cycle 1 /vehicle/unlock req=d954b383-… status=FAILED reason=ECU_TIMEOUT body_ecu_doors_locked=False executed_anyway=True
cycle 1 /vehicle/lock   req=f48527e4-… status=FAILED reason=ECU_TIMEOUT body_ecu_doors_locked=True  executed_anyway=True
```

`curl` (failed ones):

```
lock    938cea2a-bbb7-4c6e-879e-200ace949307  status=FAILED reason=ECU_TIMEOUT elapsed_ms=606
unlock  57e382d4-bdb6-421f-ba2b-762ea11e0ef7  status=FAILED reason=ECU_TIMEOUT elapsed_ms=605
unlock  b42d2ef0-b43e-4971-bb5a-cd6de43443f0  status=FAILED reason=ECU_TIMEOUT elapsed_ms=606
```

**Published contract** ([evidence/RCA-005/openapi_door_commands.txt](evidence/RCA-005/openapi_door_commands.txt)):
the contract does not cover timing nor the possible failure reasons: `reason` is a free string, no deadline or actuation
time is documented and `ECU_TIMEOUT` is not mentioned (0 occurrences of "timeout" or "deadline"). The only timing
source is `docs/REQUIREMENTS.md` (REQ-LCK-003, REQ-NET-001). Finding: the API gives the app no way to know that a
`FAILED` door command may still have moved the doors.

### 3.2 ADB (VHAL)

The VHAL `DOOR_LOCK` read 1.5 s after a `FAILED` command can still show the old value (`curl` run, lock `938cea2a…`:
`DOOR_LOCK: 0` while the Body ECU had already locked). After a failed command the gateway does not refresh its mirror
until the next periodic poll (5 s); this stays within the 10 s of REQ-ADB-002, so it is an observation, not a defect.
The Body ECU log (3.3) is the physical truth.

Gateway calibration, command journal and logcat
([evidence/RCA-005/adb_calibration_journal_logcat.txt](evidence/RCA-005/adb_calibration_journal_logcat.txt)):

```
/vendor/etc/calibration/tcu_cal.json (TCU_GW2_CAL_P4.12.0):
  "door_lock_ack_timeout_ms": 600,  "hvac_ack_timeout_ms": 1500,  "charging_ack_timeout_ms": 1500
journal: {"request_id": "d954b383-…", "command": "UNLOCK", …, "state": "FAILED", "reason": "ECU_TIMEOUT", "elapsed_ms": 603}
logcat:  E TelematicsSvc: command id=d954b383-… type=UNLOCK result=FAILED reason=ECU_TIMEOUT elapsed=603ms
```


### 3.3 DLT logs (all three nodes, time ordered)

Full trace of one `FAILED` unlock (`d954b383…`, actuation 791 ms) in
[evidence/RCA-005/dlt_door_timeouts.txt](evidence/RCA-005/dlt_door_timeouts.txt):

```
14:26:36.818986Z TCU1 TCU  GRPC INFO  SetDoorLock -> req=d954b383-… deadline_ms=600 peer=body-ecu:50051
14:26:36.819933Z BCM4 BODY LOCK INFO  SetDoorLock received req=d954b383-… action=UNLOCK actuation_ms=791
14:26:37.422062Z TCU1 TCU  GRPC ERROR SetDoorLock failed req=d954b383-… grpc_code=DEADLINE_EXCEEDED elapsed_ms=603 detail=Deadline Exceeded
14:26:37.422123Z BCM4 BODY LOCK WARN  requester cancelled the stream, actuation continues req=d954b383-… action=UNLOCK
14:26:37.422706Z TCU1 TCU  CMD  ERROR command finished req=d954b383-… command=UNLOCK result=FAILED reason=ECU_TIMEOUT elapsed_ms=603
14:26:37.424853Z CLD1 API  TLM  ERROR command result req=d954b383-… status=FAILED reason=ECU_TIMEOUT elapsed_ms=603
14:26:37.611923Z BCM4 BODY LOCK INFO  SetDoorLock done req=d954b383-… doors_locked=False elapsed_ms=791
```

The same file has **every door command of the Robot run** (47, cycles and preconditions) with the actuation time
announced by the Body ECU and the gateway result:

| | Commands | Actuation time |
|---|---|---|
| `FAILED / ECU_TIMEOUT` | 15 | 599-791 ms |
| `COMPLETED / OK` | 32 | 258-590 ms |

`SetDoorLock -> … deadline_ms=600` in 47 of 47.

### 3.4 Network trace

Bench captures of scenario S01 (5 unlock/lock cycles)
([evidence/RCA-005/pcap_s01_rst_stream.txt](evidence/RCA-005/pcap_s01_rst_stream.txt)):

| `SetDoorLock` request (frame, t) | HTTP/2 stream | `RST_STREAM` by the gateway (frame, t) | Δ |
|---|---|---|---|
| 269, 2.542 s | 99 | 321, 3.145 s (error 8, CANCEL) | 603 ms |
| 394, 3.819 s | 105 | 442, 4.421 s | 602 ms |
| 779, 7.393 s | 123 | 831, 7.995 s | 602 ms |
| 1009, 9.694 s | 133 | 1064, 10.297 s | 603 ms |
| 1133, 10.969 s | 137 | 1185, 11.571 s | 602 ms |

`traces/samples/S01_lock_unlock_cycles.pcap` (this build): 10 `SetDoorLock`, **5 cancelled by the gateway** ~600 ms after
the request (frame 322: Body ECU answers `grpc-status 4 Deadline Exceeded`).
`traces/reference/S01_lock_unlock_cycles.pcap` (golden): 10 `SetDoorLock`, **0** `RST_STREAM` (REQ-NET-001).

## 4. Analysis

1. **The gateway gives the Body ECU 600 ms** (fact): `deadline_ms=600` in every `SetDoorLock` call.
2. **The Body ECU needs up to ~800 ms** (fact): announced actuation 258-795 ms in the runs; the requirement allows up to
   1 s (REQ-LCK-003).
3. **The result depends only on the actuation time** (fact): all 15 commands with actuation >= 599 ms failed after
   ~603 ms; all 32 with actuation <= 590 ms completed. 599 ms fails because the gateway-side elapsed time adds a few ms
   of network and scheduling. So the "intermittent" rate is just the share of actuations above ~600 ms (15 of 47 = 32 %,
   13 of 40 = 33 % in the cycles, 3 of 20 = 15 % in the shorter `curl` sample).
4. **The cancellation does not stop the actuator** (fact): `requester cancelled the stream, actuation continues`, then
   `SetDoorLock done` with the new state. The vehicle changes while the cloud is told `FAILED`, which REQ-LCK-003
   forbids ("a command reported FAILED shall not have changed the vehicle state").
5. **The cancellation is visible on the network** (fact from the sample PCAP, to be detailed): `RST_STREAM` from the
   gateway, absent in the golden reference (REQ-NET-001).
6. **It also breaks REQ-LOG-002, intermittently** (fact for the CI run, estimate for the rate): each timeout writes two
   `ERROR` lines (`GRPC … SetDoorLock failed`, `CMD … command finished … FAILED`), so any nominal flow with a door
   command whose actuation exceeds ~600 ms has `ERROR` entries. `Nominal flows produce no gateway errors` has two door
   commands, so with 27-32 % of slow actuations (section 4, point 3) it fails in about half of the runs
   (1 - (1 - p)²  ≈ 47-54 %): it passed locally (481 and 288 ms) and failed in CI (lock over 600 ms, `elapsed_ms=602`).
   The difference between the two runs is the actuation time chosen by the Body ECU for each command, not the
   environment: the cut happens at the 600 ms deadline in both. It is the same root cause; the test is kept as it is
   (not retried): a green run only means that no door actuation exceeded 600 ms in that run. The same applies to
   `Lock command locks the doors on all nodes` and `Unlock command unlocks the doors on all nodes`, which have one door
   command each and passed in both runs.

## 5. Root cause

The gateway (TCU_GW2_SW_4.12.0) calls `SetDoorLock` with a 600 ms gRPC deadline, shorter than the door actuation time
of the Body ECU (up to ~800 ms measured, up to 1 s required), so it cancels every slower actuation and reports
`ECU_TIMEOUT` while the actuator completes. Confirmed over ADB (3.2): the deadline is the gateway calibration parameter
`door_lock_ack_timeout_ms: 600` (calibration `TCU_GW2_CAL_P4.12.0`), while HVAC and charging use 1500 ms.

## 6. Impact

- About one door command in three is shown to the user as failed although the doors moved: the app may show "unlock
  failed" for an unlocked car (security), or tempt the user to repeat the command.
- The backend status and the VHAL mirror converge to the real state only at the next periodic report (up to 5 s).

## 7. Recommendation

- Gateway: set the `SetDoorLock` deadline above the maximum actuation time with margin (at least 1 s per REQ-LCK-003,
  e.g. 1.5 s), as the HVAC and charging deadlines already do (1500 ms).
- Gateway: on a deadline, read the Body ECU state before reporting, and never report `FAILED` for a command that was
  executed.
- Regression tests: `Lock and unlock cycles never fail` (`03_e2e/central_locking.robot`, tag `slow`) and
  `No SetDoorLock stream is cancelled by the gateway` (`04_diagnostics/grpc_deadlines.robot`, steps pending).

## 8. Evidence still to collect

All evidence planned for this RCA is collected: REST (Robot, `curl`), OpenAPI, DLT, ADB calibration / journal / logcat
([adb_calibration_journal_logcat.txt](evidence/RCA-005/adb_calibration_journal_logcat.txt)) and PCAP S01 with frame numbers
([pcap_s01_rst_stream.txt](evidence/RCA-005/pcap_s01_rst_stream.txt)). The PCAP test `No SetDoorLock stream is cancelled
by the gateway` (`04_diagnostics/grpc_deadlines.robot`) will add its runs here once its steps exist.

## 9. Run history

Appended by `update_rca_reproducibility.py` (skill `record-rca`); do not edit by hand.

<!-- run-history:start -->
| Run (runner clock) | Where | Test | Result | Failed rows |
|---|---|---|---|---|
| 2026-11-28T14:26:32 | toolbox | `03_e2e/central_locking.robot` › Lock and unlock cycles never fail | FAIL | - |
| 2026-11-28T16:48:05 | toolbox | `04_diagnostics/grpc_deadlines.robot` › No SetDoorLock stream is cancelled by the gateway | FAIL | - |
| 2026-11-28T16:48:05 | toolbox | `04_diagnostics/logs_and_traceability.robot` › Nominal flows produce no gateway errors | PASS | - |
| 2026-11-28T17:44:29 | ci | `04_diagnostics/grpc_deadlines.robot` › No SetDoorLock stream is cancelled by the gateway | FAIL | - |
| 2026-11-28T17:44:29 | ci | `04_diagnostics/logs_and_traceability.robot` › Nominal flows produce no gateway errors | PASS | - |
| 2026-11-28T18:04:27 | toolbox | `03_e2e/central_locking.robot` › Lock command locks the doors on all nodes | PASS | - |
| 2026-11-28T18:04:27 | toolbox | `03_e2e/central_locking.robot` › Unlock command unlocks the doors on all nodes | FAIL | - |
| 2026-11-28T18:04:27 | toolbox | `03_e2e/central_locking.robot` › Lock and unlock cycles never fail | FAIL | - |
| 2026-11-28T18:04:27 | toolbox | `04_diagnostics/grpc_deadlines.robot` › No SetDoorLock stream is cancelled by the gateway | FAIL | - |
| 2026-11-28T18:04:27 | toolbox | `04_diagnostics/logs_and_traceability.robot` › Nominal flows produce no gateway errors | PASS | - |
| 2026-11-28T18:16:09 | toolbox | `03_e2e/central_locking.robot` › Lock command locks the doors on all nodes | PASS | - |
| 2026-11-28T18:16:09 | toolbox | `03_e2e/central_locking.robot` › Unlock command unlocks the doors on all nodes | PASS | - |
| 2026-11-28T18:16:09 | toolbox | `03_e2e/central_locking.robot` › Lock and unlock cycles never fail | FAIL | - |
| 2026-11-28T18:16:09 | toolbox | `04_diagnostics/grpc_deadlines.robot` › No SetDoorLock stream is cancelled by the gateway | FAIL | - |
| 2026-11-28T18:16:09 | toolbox | `04_diagnostics/logs_and_traceability.robot` › Nominal flows produce no gateway errors | PASS | - |
<!-- run-history:end -->

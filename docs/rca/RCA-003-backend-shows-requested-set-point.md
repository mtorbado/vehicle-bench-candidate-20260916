# RCA-003: The backend shows the requested climate set point, not the one the vehicle applied

| Field | Value |
|---|---|
| Requirement(s) violated | REQ-CLI-004 |
| Severity | S3 degraded: the app shows a set point the vehicle does not have, which hides RCA-001 and RCA-002 from the user |
| Component suspected | backend (CVB_API_1.8.3): source of `climate.target_temp_c` in `GET /vehicle/status` |
| Detected by | `03_e2e/climate.robot` › `Backend shows the set point applied by the Body ECU` |
| Reproducibility | always: failed in 6 of 6 runs (last run 2026-11-28T18:16:09: FAIL) |
| Build | TCU_GW2_SW_4.12.0, CVB_API_1.8.3, BCM4_SW_2.7.1 |

## 0. How it was found

This defect was **not detected by a test of its own at first**. It came up as a side observation while analysing other
defects, and it led to a new Gherkin scenario and Robot test:

1. **RCA-001** (manual `curl` reproduction, 35.0 °C): `/vehicle/status` showed `target_temp_c: 35.0` while the Body ECU
   had clamped the set point to 28.0 °C. Noted there as a candidate for its own RCA.
2. **RCA-002** (e2e climate tests, 22.5 / 19.5 / 21.5 °C): the failure messages of the three-node check showed the same
   pattern for valid values: backend 22.5, gateway VHAL and Body ECU 22.0. The backend part was separated from RCA-002
   because it is a different component (backend, not gateway) and a different requirement (REQ-CLI-004).
3. Neither test isolated it: in RCA-002 the backend mismatch only appears together with the half-degree defect, and the
   test fails for both. To measure it on its own, a new scenario was written in
   `features/REQ-CLI/climate.feature` and translated to `robot/tests/03_e2e/climate.robot`:

   ```gherkin
   @req:REQ-CLI-004 @e2e @positive @regression
   Scenario: Backend shows the set point applied by the Body ECU
     When the user requests climate start at "35.0" °C
     Then the backend shows the same set point as the Body ECU within 10s
   ```

   35.0 °C is used because the Body ECU always applies a different value (28.0 °C, its upper limit), so the scenario does
   not depend on the half-degree defect of RCA-002. The `Then` step does not assume which value the vehicle applied: it
   only checks that the backend shows the same one as the Body ECU. When RCA-001 is fixed and 35.0 °C is rejected with
   422, nothing changes on the vehicle and the step still checks a meaningful thing (both keep the previous value).

## 1. Observed behaviour

REQ-CLI-004: the set point shown by the backend shall equal the Body ECU value at all times once the state has
converged (10 s). The backend keeps showing the **requested** value although the vehicle reports a different one.

## 2. Reproduction steps

New test, first run 2026-11-28 13:15:30Z (toolbox): **FAIL**, request_id `c48c5fbe-762f-4fb7-88aa-1be7c0d63559`:

```
Keyword 'Backend Set Point Should Equal Body Ecu' failed after retrying for 10 seconds.
The last error was: backend climate.target_temp_c=35.0, Body ECU target_temp_c=28.0 (raw 56)
```

Command:

```bash
docker compose run --rm toolbox robot --variablefile robot/variables/bench_ci.py --outputdir results --test "Backend shows the set point applied by the Body ECU" robot/tests/03_e2e/climate.robot
```

Earlier observations (already recorded in other RCAs):

| Source | Requested | Backend `climate.target_temp_c` | Gateway / Body ECU | request_id |
|---|---|---|---|---|
| RCA-001, manual `curl` (12:40:48Z) | 35.0 | 35.0 | 28.0 (`hvac_set=28.0`, `target_raw=56`) | `c5919332-70f6-48da-aa87-c2a66befda25` |
| RCA-002, `Climate start applies the requested set point` (12:59:58Z) | 22.5 | 22.5 | 22.0 | `9c739688-fd6d-4475-8d1a-944eeb882fa9` |
| RCA-002, same test (13:00:11Z) | 19.5 | 19.5 | 19.0 | `3dd379fe-5585-416b-881f-fa8c0cc040d7` |
| RCA-002, `VHAL mirror follows the Body ECU…` (13:00:25Z) | 21.5 | 21.5 | 21.0 | `432fc005-e9ce-4129-8227-af619ed1aa58` |
| **RCA-003 test** `Backend shows the set point applied by the Body ECU` (13:15:31Z) | 35.0 | 35.0 | 28.0 (raw 56) | `c48c5fbe-762f-4fb7-88aa-1be7c0d63559` |
| **Timing check, 30 s** (13:33:29Z, `curl` every 2 s) | 35.0 | 35.0 in 16 of 16 reads | 28.0 in 16 of 16 reads | `82c96d5d-a491-42c7-9c67-5ca7724c9bba` |
| RCA-002, manual `curl` (13:13:43Z) | 22.5 | 22.5 | 22.0 (`HVAC_TEMPERATURE_SET` via `:8081/telematics/state`) | `d06a52f5-96aa-416b-bcc2-c24d008ba5dc` |

## 3. Evidence

### 3.1 REST API

- RCA-001 manual reproduction ([evidence/RCA-001/repro_curl_output.txt](evidence/RCA-001/repro_curl_output.txt)):
  `"climate":{"active":true,"target_temp_c":35.0,"cabin_temp_c":22.0}` after the next state report.
- RCA-002 manual reproduction ([evidence/RCA-002/repro_curl_output.txt](evidence/RCA-002/repro_curl_output.txt)):
  gateway `"HVAC_TEMPERATURE_SET": 22.0`, backend `"target_temp_c":22.5`, side by side, without Robot.
- RCA-002 failure messages ([evidence/RCA-002/robot_failures.txt](evidence/RCA-002/robot_failures.txt)):
  `backend climate.target_temp_c=22.5 (…), VHAL HVAC_TEMPERATURE_SET=22.0 (…), Body ECU target_temp_c=22.0 (…)`.
- **Published contract** ([evidence/RCA-003/openapi_status_contract.txt](evidence/RCA-003/openapi_status_contract.txt)):
  `GET /vehicle/status` is documented as *"Last vehicle state reported by the Telematics ECU"*, with
  `source = telematics_report`. The value shown is not the one reported by the vehicle, so the implementation
  contradicts its own contract.

**Timing check: is the backend only late?** (script [evidence/RCA-003/repro_curl.sh](evidence/RCA-003/repro_curl.sh), output [evidence/RCA-003/repro_curl_output.txt](evidence/RCA-003/repro_curl_output.txt), DLT [evidence/RCA-003/dlt_curl_repro.txt](evidence/RCA-003/dlt_curl_repro.txt)).
The dedicated test waits 10 s (the convergence time of REQ-CLI-004). To rule out a backend that is just slower, the
backend and the gateway were read every 2 s for **30 s** after `POST /climate/start {"target_temp_c": 35.0}`:

```
t= 0s  backend "target_temp_c":35.0  |  gateway "HVAC_TEMPERATURE_SET": 28.0
t=10s  backend "target_temp_c":35.0  |  gateway "HVAC_TEMPERATURE_SET": 28.0
t=20s  backend "target_temp_c":35.0  |  gateway "HVAC_TEMPERATURE_SET": 28.0
t=30s  backend "target_temp_c":35.0  |  gateway "HVAC_TEMPERATURE_SET": 28.0
```

16 of 16 reads disagree. In the same 30 s the backend applied **6 state reports** of the vehicle
(`CLD1 API TLM INFO state report applied`), and the gateway had `hvac_set=28.0` in every SYNC line before them.
So it is not a delay: the backend receives the vehicle state six times and still does not show the applied set point.

### 3.2 ADB (VHAL)

Gateway VHAL mirror read over ADB in the RCA-002 run: `HVAC_TEMPERATURE_SET=22.0` / `19.0` / `21.0` (failure messages
above), i.e. the vehicle side agrees with the Body ECU.

### 3.3 DLT logs

After 22.5 °C ([evidence/RCA-002/dlt_half_degree_set_points.txt](evidence/RCA-002/dlt_half_degree_set_points.txt)),
the gateway reports its state and the backend applies the report, but keeps showing 22.5:

```
12:59:58.682725Z TCU1 TCU  SYNC INFO  body state changed seq=1 door_lock=1 hvac_on=1 hvac_set=22.0 chg=IDLE soc=42
12:59:58.685604Z CLD1 API  TLM  INFO  state report applied seq=1 doors_locked=True hvac=True chg=IDLE soc=42
12:59:58.686307Z TCU1 TCU  CLD  DEBUG state report sent seq=1 http=204
```

After 35.0 °C ([evidence/RCA-001/dlt_curl_repro.txt](evidence/RCA-001/dlt_curl_repro.txt)): `hvac_set=28.0` in every
SYNC line up to the reset, backend status `target_temp_c: 35.0`.

### 3.4 Network trace

Bench captures of scenario S02 (climate start 22.5 °C)
([evidence/RCA-003/pcap_s02_state_report.txt](evidence/RCA-003/pcap_s02_state_report.txt)), decoded HTTP bodies:

| Capture | `POST /internal/vehicle/state-report` (gateway → backend) | `GET /vehicle/status` (backend answer) |
|---|---|---|
| `traces/samples/…` (this build) | frames 70, 112: `target_temp_c: 22.0` | frame 191: `target_temp_c: 22.5` |
| `traces/reference/…` (golden) | frames 65, 128: `target_temp_c: 22.5` | frame 189: `target_temp_c: 22.5` |

In this build the report carries the applied value and the backend still answers the requested one. It decides
point 4 of section 4.

## 4. Analysis

1. **The vehicle side is consistent** (fact): Body ECU and gateway VHAL agree (22.0 / 28.0), and the gateway sends a
   state report after the change (`state report sent … http=204`), which the backend applies (`state report applied`).
2. **The backend shows another value** (fact): the requested one (22.5 / 35.0), in 7 of 7 observations
   (3 Robot rows of RCA-002, 2 manual reproductions, 1 run of the dedicated test, 1 timing check).
3. **It is not a timing problem** (fact, timing check): the mismatch lasts the whole 30 s, three times the 10 s of the
   requirement, across 6 state reports applied by the backend. A slow backend would have converged at the first or
   second report (5 s period).
4. **Why** (decided by the PCAP, 3.4; the logs could not separate the two candidates because the report payload is
   not logged):
   - a) the backend fills `climate.target_temp_c` from the last value requested by the user instead of the report; or
   - b) the gateway state report does not carry the applied set point, and the backend keeps the requested one.
   The `state report` HTTP body in the PCAP (`POST /internal/vehicle/state-report`) decides it: if it contains
   `target_temp_c: 22.0`, it is (a), a backend defect. **It does (frames 70 and 112): (a).**
5. Consequence (fact): this hides RCA-001 and RCA-002 from the user: the app shows 35.0 / 22.5 and `COMPLETED / OK`.

**Decided by PCAP** ([evidence/RCA-003/pcap_s02_state_report.txt](evidence/RCA-003/pcap_s02_state_report.txt)): in
`traces/samples/S02_climate_preconditioning.pcap` (22.5 °C requested) the gateway state report (frames 70, 112) carries
`target_temp_c: 22.0`, and the backend answers `GET /vehicle/status` (frame 191) with `22.5`. The backend receives the
vehicle value and does not show it: **hypothesis (a) confirmed, backend defect**.

## 5. Root cause

Confirmed by PCAP (section 4): the backend builds `climate.target_temp_c` of `GET /vehicle/status`
from the set point requested through `POST /climate/start` instead of from the last state report of the vehicle,
contradicting the published contract ("last vehicle state reported by the Telematics ECU").

## 6. Impact

- The app always shows the requested set point, so any difference between request and vehicle is invisible: clamping
  (RCA-001), lost half degrees (RCA-002) or any future failure of the HVAC.
- REQ-CLI-004 can never be checked through the API alone; it needs the Body ECU (gRPC) as oracle.

## 7. Recommendation

- Backend: `climate.target_temp_c` in `/vehicle/status` must come from the last vehicle state report. If the app also
  needs the requested value, expose it as a separate field (e.g. `requested_target_temp_c`).
- Regression test: `Backend shows the set point applied by the Body ECU` (`robot/tests/03_e2e/climate.robot`,
  tags `req:REQ-CLI-004 regression`).
- Verification after the fix: that test green; the RCA-002 rows then fail only on the VHAL/Body ECU part.

## 8. Evidence still to collect

All evidence planned for this RCA is collected: REST (Robot, `curl`, 30 s timing check), OpenAPI, DLT, VHAL over ADB and
PCAP S02 ([pcap_s02_state_report.txt](evidence/RCA-003/pcap_s02_state_report.txt)).

## 9. Run history

Appended by `update_rca_reproducibility.py` (skill `record-rca`); do not edit by hand.

<!-- run-history:start -->
| Run (runner clock) | Where | Test | Result | Failed rows |
|---|---|---|---|---|
| 2026-11-28T13:15:30 | toolbox | `03_e2e/climate.robot` › Backend shows the set point applied by the Body ECU | FAIL | - |
| 2026-11-28T13:52:45 | toolbox | `03_e2e/climate.robot` › Backend shows the set point applied by the Body ECU | FAIL | - |
| 2026-11-28T14:26:32 | toolbox | `03_e2e/climate.robot` › Backend shows the set point applied by the Body ECU | FAIL | - |
| 2026-11-28T17:44:29 | ci | `03_e2e/climate.robot` › Backend shows the set point applied by the Body ECU | FAIL | - |
| 2026-11-28T18:04:27 | toolbox | `03_e2e/climate.robot` › Backend shows the set point applied by the Body ECU | FAIL | - |
| 2026-11-28T18:16:09 | toolbox | `03_e2e/climate.robot` › Backend shows the set point applied by the Body ECU | FAIL | - |
<!-- run-history:end -->

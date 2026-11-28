# RCA-006: Unlocking the doors stops the climate pre-conditioning

| Field | Value |
|---|---|
| Requirement(s) violated | REQ-LCK-004 |
| Severity | S3 degraded: the cabin pre-conditioning stops when the user unlocks the car, without being asked to |
| Component suspected | Body ECU (BCM-4): calibration `hvac_reset_on_door_unlock` (named in its own log) |
| Detected by | `03_e2e/central_locking.robot` › `Lock and unlock do not change climate or charging` |
| Reproducibility | always: failed in 4 of 4 runs (last run 2026-11-28T18:16:09: FAIL) |
| Build | TCU_GW2_SW_4.12.0, CVB_API_1.8.3, BCM4_SW_2.7.1 |

## 1. Observed behaviour

REQ-LCK-004: lock/unlock shall not modify the climate or charging state. With climate pre-conditioning running,
an unlock **switches the climate off** on the Body ECU, the gateway and the backend; locking again does not switch it
back on. Charging is not affected.

## 2. Reproduction steps

From the repository root, bench up (`docker compose up -d --wait`):

```bash
docker compose run --rm toolbox robot --variablefile robot/variables/bench_ci.py --outputdir results --test "Lock and unlock do not change climate or charging" robot/tests/03_e2e/central_locking.robot
```

Run of 2026-11-28 14:26:32Z (toolbox), test started 14:27:32Z
([evidence/RCA-006/robot_failures.txt](evidence/RCA-006/robot_failures.txt)): climate start 22.0 °C `bb69305f…` COMPLETED,
unlock `36eba659…`, lock `bb68fe68…`; then

```
climate_active changed by lock/unlock: before True, after False
```

**Manual reproduction without Robot** (only `curl`):
[evidence/RCA-006/repro_curl.sh](evidence/RCA-006/repro_curl.sh). It resets the bench, starts climate at 22.0 °C, unlocks,
locks, and after each step reads the climate state on the backend and on the vehicle (gateway VHAL mirror through its
telematics receiver, `GET :8081/telematics/state`):

```bash
sh docs/rca/evidence/RCA-006/repro_curl.sh                                 # bench default ports
BACKEND=http://localhost:8001 sh docs/rca/evidence/RCA-006/repro_curl.sh   # this machine (.env BACKEND_PORT=8001)
```

Run on 2026-11-28 14:32:19Z (host) ([evidence/RCA-006/repro_curl_output.txt](evidence/RCA-006/repro_curl_output.txt),
DLT lines in [evidence/RCA-006/dlt_curl_repro.txt](evidence/RCA-006/dlt_curl_repro.txt)):

| After | Backend `climate.active` | Vehicle `HVAC_POWER_ON` | Doors |
|---|---|---|---|
| climate start 22.0 °C | true | 1 | locked |
| unlock (`fe049b7f…`, COMPLETED / OK) | **false** | **0** | unlocked |
| lock (`769f337d…`) | **false** | **0** | locked |

## 3. Evidence

### 3.1 REST API

See the table above: the backend reports `climate.active` false after the unlock, and the climate stop endpoint was
never called.

**Published contract** ([evidence/RCA-006/openapi_unlock.txt](evidence/RCA-006/openapi_unlock.txt)): `/vehicle/unlock` is
documented only as *"Unlock all doors."*; no side effect on climate is documented, and stopping the climate has its own
endpoint (`/climate/stop`). The behaviour is not in the contract.

### 3.2 ADB (VHAL)

The gateway mirror follows the Body ECU: `HVAC_POWER_ON` 1 → 0 after the unlock (curl run, 3.1; SYNC lines in 3.3).

### 3.3 DLT logs (Body ECU and gateway, time ordered)

Robot run ([evidence/RCA-006/dlt_hvac_reset_on_unlock.txt](evidence/RCA-006/dlt_hvac_reset_on_unlock.txt)):

```
14:27:33.154075Z BCM4 BODY LOCK INFO  SetDoorLock received req=36eba659-… action=UNLOCK actuation_ms=667
14:27:33.778661Z TCU1 TCU  SYNC INFO  body state changed seq=2 door_lock=1 hvac_on=1 hvac_set=22.0 chg=IDLE soc=42
14:27:33.822192Z BCM4 BODY HVAC INFO  pre-conditioning ended req=36eba659-… reason=door_unlock cal=hvac_reset_on_door_unlock
14:27:33.822471Z BCM4 BODY LOCK INFO  SetDoorLock done req=36eba659-… doors_locked=False elapsed_ms=668
14:27:34.445024Z TCU1 TCU  SYNC INFO  body state changed seq=3 door_lock=0 hvac_on=0 hvac_set=22.0 chg=IDLE soc=42
```

`curl` run, unlock `fe049b7f…` that ended `COMPLETED / OK`:

```
14:32:31.716897Z BCM4 BODY HVAC INFO  pre-conditioning ended req=fe049b7f-… reason=door_unlock cal=hvac_reset_on_door_unlock
14:32:31.718411Z BCM4 BODY LOCK INFO  SetDoorLock done req=fe049b7f-… doors_locked=False elapsed_ms=517
14:32:31.723153Z TCU1 TCU  CMD  INFO  command finished req=fe049b7f-… command=UNLOCK result=COMPLETED reason=OK elapsed_ms=523
```

### 3.4 Network trace

Not needed to prove it (the change happens inside the Body ECU, reported by its own log); not collected.

## 4. Analysis

1. **The Body ECU ends the pre-conditioning on unlock** (fact): `pre-conditioning ended … reason=door_unlock`, logged by
   the Body ECU at the end of the unlock actuation, with the request id of the unlock.
2. **It is a configured behaviour** (fact for the name, hypothesis for the mechanism): the same line names the
   calibration `cal=hvac_reset_on_door_unlock`, so the Body ECU calibration enables it.
3. **It does not depend on RCA-005** (fact): it happens with an unlock reported `FAILED / ECU_TIMEOUT` (Robot run) and
   with one reported `COMPLETED / OK` (`curl` run).
4. **It is not undone by locking** (fact): climate stays off after the lock (`hvac_on=0` in the SYNC lines, backend
   `active:false`).
5. **The rest of the state is unchanged** (fact): target temperature, charging state and target are the same before
   and after (Robot snapshot), so the only side effect is the climate on/off.

## 5. Root cause

The Body ECU (BCM4_SW_2.7.1) stops the HVAC pre-conditioning when the doors are unlocked, enabled by its calibration
parameter `hvac_reset_on_door_unlock` (named in its log). This contradicts REQ-LCK-004 and is not documented in the
API contract.

## 6. Impact

- A user who pre-conditions the car remotely and then unlocks it (typically when walking to the car) loses the
  pre-conditioning just before using it.
- Nothing tells the user: the unlock is `COMPLETED / OK` and the climate simply shows off.

## 7. Recommendation

- Body ECU calibration: disable `hvac_reset_on_door_unlock` for this variant, or, if the behaviour is wanted (e.g. a
  safety or energy rule), change REQ-LCK-004 and document it in the API contract of `/vehicle/unlock`.
- Regression test: `Lock and unlock do not change climate or charging` (`03_e2e/central_locking.robot`).

## 8. Evidence still to collect

1. **Body ECU calibration value**: the Body ECU has no ADB access; the parameter name is known from its log
   (`cal=hvac_reset_on_door_unlock`). Its value can only be confirmed by the supplier (file
   `/etc/body_ecu/body_cal.json` of the Body ECU, docs/ARCHITECTURE.md §3.3).

## 9. Run history

Appended by `update_rca_reproducibility.py` (skill `record-rca`); do not edit by hand.

<!-- run-history:start -->
| Run (runner clock) | Where | Test | Result | Failed rows |
|---|---|---|---|---|
| 2026-11-28T14:26:32 | toolbox | `03_e2e/central_locking.robot` › Lock and unlock do not change climate or charging | FAIL | - |
| 2026-11-28T17:44:29 | ci | `03_e2e/central_locking.robot` › Lock and unlock do not change climate or charging | FAIL | - |
| 2026-11-28T18:04:27 | toolbox | `03_e2e/central_locking.robot` › Lock and unlock do not change climate or charging | FAIL | - |
| 2026-11-28T18:16:09 | toolbox | `03_e2e/central_locking.robot` › Lock and unlock do not change climate or charging | FAIL | - |
<!-- run-history:end -->

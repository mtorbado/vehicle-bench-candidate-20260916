# Test Strategy - TCU_GW2_SW_4.12.0 / CVB_API_1.8.3 / BCM4_SW_2.7.1

## 1. Scope and objective

**Release question:** can gateway `TCU_GW2_SW_4.12.0` + backend `CVB_API_1.8.3` + Body ECU `BCM4_SW_2.7.1` go to
vehicle testing?

**In scope** (the 23 requirements of `docs/REQUIREMENTS.md`): REST API contract, remote central locking, HVAC
pre-conditioning, remote charging, gateway / Body ECU interaction (heartbeat, forwarding, gRPC deadlines), logging and
diagnostics, ADB access and the VHAL mirror. The supplier claim KI-217 ("slow heartbeats are cosmetic") is verified.

**Out of scope:** load and performance, security beyond the API key, OTA, real CAN / automotive Ethernet timing, the
head unit UI. The bench is taken as a faithful functional replica of the vehicle (docs/EXERCISE_SPECIFICATION.md §1).

## 2. System under test and observation points

Every test drives the vehicle through the **cloud API** (as the app does) and judges the result on the interfaces that
can see it. The Body ECU over gRPC is the physical truth.

| Interface | Used as | Resource / library |
|---|---|---|
| REST, backend `:8000` | stimulus + cloud oracle (status, command lifecycle) | `robot/resources/rest_api.resource` |
| ADB, gateway `:5555` | gateway oracle: properties, VHAL mirror, command journal, logcat | `robot/resources/adb.resource` |
| gRPC, Body ECU `:50051` | physical truth (`GetBodyState`), read only | `robot/resources/body_ecu.resource`, `robot/libraries/BodyEcuLibrary.py` |
| DLT logs, three nodes | correlation by `req=<request_id>`, errors, heartbeat | `robot/resources/logs.resource`, `robot/libraries/DltLogLibrary.py` |
| PCAP (tshark) | message flow, cancelled gRPC streams, golden reference comparison | `robot/resources/pcap.resource` |

## 3. Risks and test focus

Likelihood and impact were estimated before testing; the last column says what the run found.

| Risk | Likelihood | Impact | Mitigation (tests) | Found |
|---|---|---|---|---|
| Cloud, gateway and Body ECU disagree on the state | medium | high | three-node convergence in every e2e test (one attempt must see the three agree) | yes: RCA-002, RCA-003 |
| A command is dropped silently by the gateway | medium | high | REQ-API-003 terminal state, REQ-ECU-002 one gRPC call per command, REQ-CHG-002 | yes: RCA-004 |
| gRPC deadline shorter than the actuator time | medium | high | REQ-LCK-003 measured over 20 cycles, REQ-NET-001 on the PCAP | yes: RCA-005 |
| Set point precision lost in the raw signal encoding | medium | medium | REQ-CLI-001 data-driven with whole and half degrees | yes: RCA-002 |
| Input validation gaps at the API | medium | medium | REQ-CLI-002 / REQ-CHG-003 boundaries, far values, zero and negative | yes: RCA-001 (climate only) |
| Side effects between functions (doors ↔ climate / charging) | low | medium | REQ-LCK-004 snapshot before / after | yes: RCA-006 |
| KI-217 "cosmetic" heartbeat latency | high | low / medium | REQ-ECU-001 measured ratio over 120 s | not a defect in the samples taken (below 10 %) |
| Tests that are flaky by themselves | medium | high | Background reset + log marks, justified timeouts, no retry until green, measured samples | 2 test bugs found and fixed (see §6) |

## 4. Test levels and techniques

| Level | Folder | Tests | What it answers |
|---|---|---|---|
| Smoke | `robot/tests/01_smoke` | 3 | is every interface of the bench up (REST, ADB, gRPC)? |
| API contract | `robot/tests/02_api` | 8 | does the backend keep its contract (auth, 404, lifecycle, schema, OpenAPI, input validation)? |
| End-to-end | `robot/tests/03_e2e` | 11 | does a command sent to the cloud reach the vehicle, and do the three nodes agree within 10 s? |
| Diagnostics | `robot/tests/04_diagnostics` | 6 | traceability, errors in logs, forwarding, heartbeat, gRPC deadlines on the network |

Techniques: boundary values and equivalence classes (set points and SOC targets, inside and outside the range,
limits, far values, zero, negative), data-driven `Scenario Outline` / Robot templates (one row per endpoint or value),
three-node oracle (backend, VHAL & ECU agree), statistical sampling for intermittent behaviour (20 lock/unlock cycles, 120 s of heartbeats),
golden-reference comparison of network captures.

How the suite is built: the scenarios are written in Gherkin in `features/` (source of truth, one folder per
requirement category) and translated into `robot/tests/`, organised by level; tags carry the requirement
(`req:REQ-XXX-NNN`), the level, `positive` / `negative`, `regression` / `slow` and the interface.

## 5. Traceability matrix

Generated from the `req:` tags of `robot/tests` (every requirement of `docs/REQUIREMENTS.md` is covered) and the result
of the reference run in `results/` (section 7).

| Requirement | Test case (suite › test) | Result | RCA |
|---|---|---|---|
| REQ-API-001 | `02_api/api_contract.robot` › Protected endpoints reject requests without API key | PASS |  |
| REQ-API-002 | `02_api/api_contract.robot` › Command endpoint returns the accepted contract and reaches final status | FAIL |  |
| REQ-API-003 | `02_api/api_contract.robot` › Command endpoint returns the accepted contract and reaches final status | FAIL | RCA-004 |
| REQ-API-004 | `02_api/api_contract.robot` › Unknown command id returns 404 | PASS |  |
| REQ-API-005 | `01_smoke/api_contract.robot` › Backend reports the expected vehicle | PASS |  |
|  | `02_api/api_contract.robot` › Vehicle status contains all mandatory fields | PASS |  |
|  | `02_api/api_contract.robot` › Vehicle status is fresh when the vehicle is connected | PASS |  |
| REQ-API-006 | `02_api/api_contract.robot` › OpenAPI document is published | PASS |  |
| REQ-LCK-001 | `03_e2e/central_locking.robot` › Lock command locks the doors on all nodes | PASS |  |
| REQ-LCK-002 | `03_e2e/central_locking.robot` › Unlock command unlocks the doors on all nodes | PASS |  |
| REQ-LCK-003 | `03_e2e/central_locking.robot` › Lock and unlock cycles never fail | FAIL | RCA-005 |
| REQ-LCK-004 | `03_e2e/central_locking.robot` › Lock and unlock do not change climate or charging | FAIL | RCA-006 |
| REQ-CLI-001 | `03_e2e/climate.robot` › Climate start applies the requested set point | FAIL | RCA-002 |
| REQ-CLI-002 | `02_api/climate.robot` › Climate set point outside the allowed range is rejected | FAIL | RCA-001 |
| REQ-CLI-003 | `03_e2e/climate.robot` › Climate stop stops pre-conditioning on all nodes | PASS |  |
| REQ-CLI-004 | `03_e2e/climate.robot` › Climate start applies the requested set point | FAIL | RCA-002, RCA-003 |
|  | `03_e2e/climate.robot` › Backend shows the set point applied by the Body ECU | FAIL |  |
| REQ-CHG-001 | `03_e2e/charging.robot` › Charging start charges towards the target | PASS |  |
| REQ-CHG-002 | `03_e2e/charging.robot` › Charging stop stops charging on all nodes | FAIL | RCA-004 |
| REQ-CHG-003 | `02_api/charging.robot` › Charging target outside the allowed range is rejected | PASS |  |
| REQ-CHG-004 | `03_e2e/charging.robot` › Charging completes when the target is reached | PASS |  |
| REQ-ECU-001 | `04_diagnostics/body_ecu_interaction.robot` › Heartbeat latency warnings stay below ten percent | PASS |  |
| REQ-ECU-002 | `03_e2e/charging.robot` › Charging stop stops charging on all nodes | FAIL | RCA-004 |
|  | `04_diagnostics/body_ecu_interaction.robot` › Gateway forwards every command exactly once | FAIL |  |
| REQ-NET-001 | `04_diagnostics/grpc_deadlines.robot` › No SetDoorLock stream is cancelled by the gateway | FAIL | RCA-005 |
|  | `04_diagnostics/grpc_deadlines.robot` › Golden reference has no cancelled streams | PASS |  |
| REQ-LOG-001 | `04_diagnostics/logs_and_traceability.robot` › Every remote command is traceable across nodes | FAIL |  |
| REQ-LOG-002 | `04_diagnostics/logs_and_traceability.robot` › Nominal flows produce no gateway errors | PASS | RCA-005 |
| REQ-ADB-001 | `01_smoke/gateway_adb.robot` › Gateway is booted and reachable over ADB | PASS |  |
| REQ-ADB-002 | `03_e2e/climate.robot` › Climate start applies the requested set point | FAIL |  |
|  | `03_e2e/gateway_adb.robot` › VHAL mirror follows the Body ECU for doors, climate and chargings | FAIL |  |

## 6. Environment, data, repeatability

- **Bench:** `docker compose up -d --build --wait`; the suite runs on the host (`bench_local.py`) or inside the toolbox
  container on the vehicle network (`bench_ci.py`, used for the reference run and in CI).
- **Known state per test:** the Background step of every feature resets the bench (`POST /bench/reset`), waits for a
  state report sent **after** the reset and marks the end of the three log files, so a test only reads its own log
  lines. Suites are order independent.
- **Timing constants come from the requirements** (5 s terminal state, 10 s convergence, actuation up to 1 s) or from
  known periods (5 s state report, 2 s heartbeat); every timeout has a comment with its source in `robot/variables/`.
- **Intermittent behaviour is measured, never retried:** lock/unlock cycles record every command not COMPLETED with
  what the doors physically did; the heartbeat is a 120 s sample. A green run of a test that depends on the door
  actuation time only means no actuation exceeded 600 ms in that run (RCA-005).
- **Test bugs found and fixed** (classified with `evaluate-test-results`, never weakened to turn green):
  1. `Adb Shell`: `Run Process` read `…; echo __rc=$?` as a named option, every ADB call failed → `=` escaped.
  2. Logcat read: `logcat -d <filterspec>` through `Adb Shell` hung until the 20 s timeout → filtered on the gateway
     with `grep` (`Get Logcat Lines`).
  3. Command journal read: `cat` of the whole journal (641 lines, 110 KB after a day of runs) through `Adb Shell` hung until
     the 20 s timeout, so the API negative tests failed only when the journal had grown → only the last
     `JOURNAL_TAIL_LINES` (200) are read. Same limitation of the bench adb as the logcat read: large outputs through
     `adb shell` do not arrive.
- **RCA records:** every failure classified as a system defect goes to `docs/rca/`; the Reproducibility of each RCA is
  computed from the `output.xml` of every run (skill `record-rca`).

## 7. Entry / exit criteria and current verdict

**Entry:** bench up, smoke tests green. **Exit for vehicle testing:** every `req:` test green, no open S1 / S2 defect.

**Reference run:** `results/` (`report.html`, `log.html`, `output.xml`), 2026-11-28 18:16:09, toolbox, full suite:
**28 tests, 17 pass, 11 fail. Every failure is a system defect** (no test bug left), recorded in `docs/rca/`:

| Result | Tests | Defect |
|---|---|---|
| ✅ | the 3 smoke tests; 401 without key, 404, status fields, fresh status, OpenAPI; charging range validation; lock and unlock (this run); charging start and completion; climate stop; heartbeat; golden capture; nominal flows (this run) | - |
| ❌ | `Command endpoint … reaches final status`, `Charging stop …`, `Gateway forwards every command exactly once`, `Every remote command is traceable …` (row `/charging/stop` in all of them) | RCA-004 |
| ❌ | `Climate set point outside the allowed range is rejected` | RCA-001 |
| ❌ | `Climate start applies the requested set point` (22.5, 19.5), `VHAL mirror follows the Body ECU …` (21.5) | RCA-002 |
| ❌ | `Backend shows the set point applied by the Body ECU` | RCA-003 |
| ❌ | `Lock and unlock cycles never fail` (13 of 40), `No SetDoorLock stream is cancelled by the gateway` | RCA-005 |
| ❌ | `Lock and unlock do not change climate or charging` | RCA-006 |

Tests that depend on the door actuation time (`Lock command …`, `Unlock command …`, `Nominal flows …`) pass or fail
from run to run because of RCA-005; they passed in this run and failed in others (see RCA-005).

The same failures were seen in every local run and in the two CI runs: each RCA failed in every run that executed its
tests (between 4 and 8 runs depending on the RCA, see its Reproducibility).

**Verdict: NOT ready for vehicle testing.** 9 of the 23 requirements are not met (REQ-API-003, REQ-LCK-003, REQ-LCK-004,
REQ-CLI-001, REQ-CLI-002, REQ-CLI-004, REQ-CHG-002, REQ-ECU-002, REQ-NET-001, plus REQ-LOG-002 intermittently; the
`/charging/stop` rows of the REQ-API-002 and REQ-LOG-001 tests fail as a consequence of RCA-004), with two
S2 defects open: remote charging cannot be stopped (RCA-004) and about one door command in three is reported failed
although the doors moved (RCA-005). Three of the six defects are gateway calibration values (`command_map`,
`door_lock_ack_timeout_ms`, `hvac_temp_quantize`), so a corrected calibration could fix them without new software;
RCA-001 and RCA-003 need a backend change and RCA-006 a Body ECU calibration decision. KI-217 (slow heartbeats) is not
confirmed as a defect: 4 of 59 heartbeats above 100 ms (6.8 %) in both full runs, below the 10 % of REQ-ECU-001.

## 8. CI/CD

`.github/workflows/validation.yml` (GitHub Actions): bench up → toolbox build → **smoke tests** (gate: if one fails the
job is red and nothing else runs) → **the selected tests** → reports merged with `rebot` → artefact `robot-results`
(report, log, output, xunit and the bench logs) → bench down. The selection (`.github/scripts/select_tests.sh`): a push
or pull request that changes the bench (`env/`, `docker-compose.yml`) runs the whole suite, any other one the
`regression` tests; the nightly schedule runs the whole suite; the manual run the scope chosen. The job is red when a
test fails, which is the expected result with the defects of this build. Two CI runs matched the local runs test by
test (the only difference, `Nominal flows produce no gateway errors`, is explained by RCA-005).

## 9. Use of AI assistance
Tool: Claude (Opus 5.5) in the Claude desktop app. Five skills, versioned in the repository so the process
can be reproduced:

- [`from-gherkin-to-robot`](../.claude/skills/from-gherkin-to-robot/SKILL.md): translation rules from the
  Gherkin scenarios (source of truth) to Robot suites and step keywords, plus the mandatory verification
  (dry run, then real run with every failure classified).
- [`explain`](../.claude/skills/explain/SKILL.md): plain-language explanations of Robot Framework and of the
  bench technologies (ADB, gRPC, PCAP, DLT logs, SOC...), and readability rewrites of the documentation.
- [`evaluate-test-results`](../.claude/skills/evaluate-test-results/SKILL.md): how every test result is judged
  and reported (no weakened tests, each failure classified as test bug or system defect, intermittent
  behaviour measured, conclusions backed by evidence).
- [`robot-keywords-by-branch`](../.claude/skills/robot-keywords-by-branch/SKILL.md): how the keyword layer was
  built, one interface (then one test level) per branch, stopping after each push for review and merge.
- [`record-rca`](../.claude/skills/record-rca/SKILL.md): when a failure becomes an RCA (only system defects), how an
  existing RCA is updated, the two corroborations of every new RCA (`curl` reproduction, OpenAPI contract) and the
  script that counts Reproducibility from every `output.xml`.

What was written by me and what by the AI:

- **Me:** the Gherkin scenarios in `features/`, derived from `docs/REQUIREMENTS.md`; every decision on what to
  test, which values to use and how scenarios are worded; review of each change before merging into `main`.
- **AI:** translation of the scenarios into `robot/tests/`, implementation of keywords, resources, libraries
  and variable files, analysis of logs and traces, drafts of the documentation.

Process, one branch per stage, reviewed before merging:

| # | Step | How it is verified |
|---|---|---|
| 1 | Translate the Gherkin scenarios into `.robot` suites with `from-gherkin-to-robot` | every scenario appears 1:1 with the same title and tags; the suites parse |
| 2 | Review the suites and unify steps that say the same thing with different words | the wording is changed in `features/` first, then translated again |
| 3 | Implement the interface resources: `rest_api`, `adb`, `body_ecu`, `logs`, `pcap` | each keyword is used against the running bench |
| 4 | Implement the variable files (host and CI) | the same suite runs on the host and in the toolbox container |
| 5 | Implement the steps shared by several suites | dry run: every step resolves to exactly one keyword |
| 6 | Implement and run the smoke tests (`01_smoke`) | real run against the bench; analyse the results, RCA if needed |
| 7 | Implement and run the API tests (`02_api`) | real run against the bench; analyse the results, RCA if needed |
| 8 | Implement and run the end-to-end tests (`03_e2e`) | real run against the bench; analyse the results, RCA if needed |
| 9 | Implement and run the diagnostics tests (`04_diagnostics`) | real run against the bench; analyse the results, RCA if needed |

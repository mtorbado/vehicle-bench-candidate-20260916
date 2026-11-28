# Test Strategy - TCU_GW2_SW_4.12.0 / CVB_API_1.8.3 / BCM4_SW_2.7.1

> Borrador: estructura según `templates/TEST_STRATEGY_TEMPLATE.md`. Completar con los resultados reales.

## 1. Scope and objective
Release question: _¿puede la combinación gateway 4.12.0 / backend 1.8.3 / body ECU 2.7.1 ir a pruebas en vehículo?_
In scope: remote lock/unlock, HVAC pre-conditioning, remote charging, gateway supervision, logging/diagnostics.
Out of scope: performance/load, security beyond API-key auth, OTA, real CAN/Ethernet timing.

## 2. System under test and observation points
| Interface | Role | Resource |
|---|---|---|
| REST (backend) | stimulus + cloud oracle | `robot/resources/rest_api.resource` |
| ADB (gateway) | ECU oracle: VHAL, journal, logcat, calibration | `robot/resources/adb.resource` |
| gRPC (body ECU) | physical truth oracle | `robot/resources/body_ecu.resource` |
| DLT logs | correlation / error oracle | `robot/resources/logs.resource` |
| PCAP | message flow / timing oracle | `robot/resources/pcap.resource` |

## 3. Risks and test focus
| Risk | Likelihood | Impact | Mitigation (tests) |
|---|---|---|---|
| Cloud and ECU disagree on state | | | 3-way convergence in every e2e test |
| Commands dropped silently by the gateway | | | REQ-ECU-002, REQ-CHG-002 |
| gRPC deadline shorter than actuator time | | | REQ-LCK-003 (N cycles), REQ-NET-001 |
| Set point precision lost in encoding | | | REQ-CLI-001 data-driven 0.5 °C values |
| Input validation gaps at API | | | REQ-CLI-002, REQ-CHG-003 boundaries |
| "Cosmetic" heartbeat issue KI-217 | | | REQ-ECU-001 measured ratio |

## 4. Test levels and techniques
Smoke → API contract → end-to-end (3-way oracle) → diagnostics (logs, heartbeat, pcap).
Techniques: boundary values, equivalence classes, data-driven templates, statistical sampling for intermittent behaviour.

## 5. Traceability matrix
| Requirement | Test case(s) |
|---|---|
| REQ-API-001 | Protected Endpoints Reject Requests Without Api Key |
| REQ-API-002 | Command Endpoint Returns Accepted Contract (+ every `Send Accepted Command`) |
| REQ-API-003 | Every Accepted Command Reaches A Terminal State |
| REQ-API-004 | Unknown Command Id Returns 404 |
| REQ-API-005 | Vehicle Status Contains Mandatory Fields, Backend Reports The Expected Vehicle |
| REQ-API-006 | OpenAPI Document Is Published |
| REQ-LCK-001/002 | Lock/Unlock Command ... On All Nodes |
| REQ-LCK-003 | Lock Unlock Cycles Never Fail |
| REQ-LCK-004 | Lock And Unlock Do Not Change Climate Or Charging |
| REQ-CLI-001/004 | Climate Start Applies The Requested Set Point |
| REQ-CLI-002 | Climate Set Point Outside Range Is Rejected |
| REQ-CLI-003 | Climate Stop Stops Pre-Conditioning On All Nodes |
| REQ-CHG-001 | Charging Start Charges Towards The Target |
| REQ-CHG-002 | Charging Stop Stops Charging On All Nodes |
| REQ-CHG-003 | Charging Target Outside Range Is Rejected |
| REQ-CHG-004 | Charging Completes When Target Is Reached |
| REQ-ECU-001 | Heartbeat Latency Warnings Stay Below Ten Percent |
| REQ-ECU-002 | Gateway Forwards Every Command Exactly Once, Charging Stop ... |
| REQ-NET-001 | No SetDoorLock Stream Is Cancelled By The Gateway |
| REQ-LOG-001 | Every Remote Command Is Traceable Across Nodes |
| REQ-LOG-002 | Nominal Flows Produce No Gateway Errors |
| REQ-ADB-001 | Gateway Is Booted And Reachable Over Adb |
| REQ-ADB-002 | Climate/Locking/Charging e2e (`Vehicle Should Converge To`) |

## 6. Environment, data, repeatability
- `POST /bench/reset` + log marks in every test setup; suites order independent.
- Timeouts from requirements: 5 s terminal state, 10 s convergence, polling 500 ms.
- Intermittent behaviour measured (N samples, then assert), never retried until green.

## 7. Entry / exit criteria and current verdict
Entry: smoke green. Exit: all `req:` tests green, no open S1/S2 defects.
Verdict: _pendiente de ejecución_.

## 8. CI/CD
`.github/workflows/validation.yml`: bench up → Robot → artefacts (report/log/output + bench logs) → bench down.

## 9. Use of AI assistance
Tool: Claude (Opus 5.5) in the Claude desktop app. Three skills, versioned in the repository so the process
can be reproduced:

- [`from-gherkin-to-robot`](../.claude/skills/from-gherkin-to-robot/SKILL.md): translation rules from the
  Gherkin scenarios (source of truth) to Robot suites and step keywords, plus the mandatory verification
  (dry run, then real run with every failure classified).
- [`explain`](../.claude/skills/explain/SKILL.md): plain-language explanations of Robot Framework and of the
  bench technologies (ADB, gRPC, PCAP, DLT logs, SOC...), and readability rewrites of the documentation.
- [`evaluate-test-results`](../.claude/skills/evaluate-test-results/SKILL.md): how every test result is judged
  and reported (no weakened tests, each failure classified as test bug or system defect, intermittent
  behaviour measured, conclusions backed by evidence).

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

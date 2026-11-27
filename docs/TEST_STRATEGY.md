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
_Completar._

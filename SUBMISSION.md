# Submission

## How to run

### On the host
```bash
docker compose up -d --build --wait
python3 -m venv .venv && . .venv/bin/activate && pip install -r requirements.txt
robot --variablefile robot/variables/bench_local.py --outputdir results robot/tests
```
Needs `adb` and `tshark` on the PATH. Subsets by tag: `--include smoke`, `--include negative`, `--include e2e`, by category `--include req:REQ-LCK*`; skip long tests: `--exclude slow`. `--include regression` = every test except the `slow` ones (run on each push); `slow` tests (20 lock/unlock cycles, 120 s heartbeat sampling) are measurements meant for a nightly/full run.

### Inside the toolbox container (no local adb/tshark)
```bash
docker compose run --rm toolbox robot --variablefile robot/variables/bench_ci.py --outputdir results robot/tests
```

### In CI
[`.github/workflows/validation.yml`](.github/workflows/validation.yml) (GitHub Actions) starts the bench with
`docker compose up -d --build --wait`, builds the toolbox and runs the suite **inside the toolbox** with
`robot/variables/bench_ci.py`, the same environment as the local toolbox runs (adb, tshark and Robot Framework
come with the image, nothing is installed on the runner). It runs in two stages:

1. **Smoke tests first** (`--include smoke`, 3 tests). If one fails the job is red and nothing else runs: without a
   working bench the other results would mean nothing.
2. **The rest**, chosen by [`.github/scripts/select_tests.sh`](.github/scripts/select_tests.sh) (the decision and the
   changed files are printed in the job log):

| Trigger | Tests after the smoke stage |
|---|---|
| push or pull request that changes the bench (`env/` or `docker-compose.yml`) | the whole suite (25 tests, `slow` included) |
| any other push or pull request (tests, docs, …) | `--include regression` (23 tests, `slow` excluded) |
| nightly at 02:00 UTC | the whole suite |
| manual "Run workflow" | the scope chosen: `full` or `regression` |

A push is compared with the previous commit of the branch (with `main` for the first push of a new branch), a pull
request with its base. Both stages are merged with `rebot` into one report, and the artefact `robot-results` is always
uploaded (`report.html`, `log.html`, `output.xml`, `xunit.xml` and the bench logs: `docker compose ps/logs`,
`traces/logs/*.dlt`); then the bench is stopped. The job is red when a test fails; with the defects found in this build
(`docs/rca/`) it is expected to be red.

## Repository layout
| Path | Content |
|---|---|
| `features/` | Gherkin scenarios, **source of truth** for the tests one folder per requirement category (`REQ-API`, `REQ-LCK`, `REQ-CLI`, `REQ-CHG`, `REQ-ECU`, `REQ-NET`, `REQ-LOG`, `REQ-ADB`); test type in tags (`@smoke`, `@api`, `@e2e`, `@diagnostics`, `@positive`, `@negative`) |
| `robot/tests/` | Robot suites translated from `features/`, organised by test level: `01_smoke`, `02_api`, `03_e2e`, `04_diagnostics` (the `@smoke/@api/@e2e/@diagnostics` tag of each scenario decides the folder; one suite per feature and level, same base name as the `.feature`) |
| `robot/resources/steps.resource` | single entry point imported by every suite (step files + `Bench Suite Setup`) |
| `robot/resources/steps/` | Gherkin step keywords, one keyword per step text: `bench`, `command`, `vehicle`, `diagnostics` |
| `robot/resources/` | one resource per interface: `rest_api`, `adb`, `body_ecu`, `logs`, `pcap` |
| `robot/libraries/` | `BodyEcuLibrary.py` (gRPC), `DltLogLibrary.py` (log parsing) |
| `robot/variables/` | `bench_local.py` (host), `bench_ci.py` (toolbox) |
| `docs/TEST_STRATEGY.md` | strategy + traceability |
| `docs/rca/` | root cause analyses (`RCA-001` … `RCA-006`) + `evidence/` (API, DLT, ADB, PCAP extracts, `curl` reproductions) |
| `results/` | `report.html`, `log.html`, `output.xml` of the full reference run against this bench (see `docs/TEST_STRATEGY.md` §7) |
| `.github/workflows/validation.yml` | CI pipeline |
| `.claude/skills/` | the AI skills used to build and judge the suite (see "AI usage") |

## Assumptions
- The bench is a faithful functional replica of the vehicle; the Body ECU over gRPC (`GetBodyState`) is the physical
  truth, and the gateway VHAL mirror is what the head unit shows.
- "Within N s" is measured from the HTTP response of the command (docs/REQUIREMENTS.md); timeouts come from the
  requirements or from documented periods (5 s state report, 2 s heartbeat), never tuned to make a test pass.
- Test data: valid set points 16.0-28.0 °C in 0.5 °C steps and SOC targets 50-100 %, with whole and half degrees,
  limits, values just outside, far outside, zero and negative. 35.0 °C is used for REQ-CLI-004 because the Body ECU
  always applies another value (28.0 °C), so that test does not depend on the half-degree defect.
- PCAP analysis uses the S01 capture of this build delivered in `traces/samples/` (overridable with an own capture,
  `BUILD_PCAP_S01`) against the golden one in `traces/reference/`.
- RCA evidence comes only from observable interfaces (REST, ADB, DLT logs, gRPC, PCAP, OpenAPI). The source code in
  `env/` was not used as evidence; calibration values were read over ADB on the running gateway.
- Severities in the RCAs are my proposal (S2 function lost / S3 degraded); none was considered S1 (safety) because the
  doors and the climate still end in a consistent physical state, but RCA-005 (doors reported "failed" while unlocked)
  is the closest one and should be reviewed by the safety owner.

## Defects found
Six defects, all reproducible (Reproducibility counted from every run, local and CI, by the `record-rca` script):

| Id | Requirement(s) | Summary | Component | Severity |
|---|---|---|---|---|
| [RCA-001](docs/rca/RCA-001-climate-setpoint-not-validated.md) | REQ-CLI-002 | Climate set point outside [16, 28] °C accepted (HTTP 200) and executed; the Body ECU clamps it silently | backend (legacy body schema without limits) | S3 |
| [RCA-002](docs/rca/RCA-002-climate-half-degree-lost.md) | REQ-CLI-001 | Half degrees lost: 22.5 °C applied as 22.0 °C | gateway calibration `hvac_temp_quantize: floor_integer` | S3 |
| [RCA-003](docs/rca/RCA-003-backend-shows-requested-set-point.md) | REQ-CLI-004 | Backend shows the requested set point instead of the one reported by the vehicle | backend | S3 |
| [RCA-004](docs/rca/RCA-004-charging-stop-dropped.md) | REQ-API-003, REQ-ECU-002, REQ-CHG-002, REQ-LOG-001 | Charging stop silently dropped (`CHARGING_STOP` vs `CHARGE_STOP`), never completes, charging goes on | gateway calibration `command_map` | S2 |
| [RCA-005](docs/rca/RCA-005-door-command-timeout.md) | REQ-LCK-003, REQ-NET-001, REQ-LOG-002 | About 1 door command in 3 reported FAILED / ECU_TIMEOUT although the doors moved | gateway calibration `door_lock_ack_timeout_ms: 600` | S2 |
| [RCA-006](docs/rca/RCA-006-climate-stops-on-unlock.md) | REQ-LCK-004 | Unlocking the doors stops the climate pre-conditioning | Body ECU calibration `hvac_reset_on_door_unlock` | S3 |

Each RCA has the Robot evidence, DLT extracts of the three nodes, ADB and PCAP evidence where applicable, the OpenAPI
contract excerpt and a `curl` reproduction independent of the suite (`docs/rca/evidence/RCA-00N/`).

## Time spent
All estimates are based on the time from the first to the last prompt written for each task.

| Task | Time |
|---|---|
| System setup and installation | 1.4 h |
| Test suite definition, execution, analysis and documentation | 7.5 h (of which 2 h were Claude working autonomously) |
| **Total (approximate)** | **8.9 h** |

## AI usage
Claude (Opus 5.5, Claude desktop app) was used throughout. As I had no previous Robot Framework or
vehicle bench experience, I wrote the test scenarios myself in Gherkin (`features/`) from
`docs/REQUIREMENTS.md`; Claude translated them into Robot Framework with a documented skill
([`from-gherkin-to-robot`](.claude/skills/from-gherkin-to-robot/SKILL.md)) and implemented the keywords step by
step on separate branches, which I reviewed before merging into `main`. The
[`explain`](.claude/skills/explain/SKILL.md) skill was used to clarify Robot Framework and vehicle-system
concepts in plain language and to improve the readability of the documentation. Test results are judged
with the [`evaluate-test-results`](.claude/skills/evaluate-test-results/SKILL.md) skill: no test is weakened
to turn green and every failure is classified as a test bug or a system defect. Details of the process and
how each step was verified: `docs/TEST_STRATEGY.md` §9.

## Bench modifications
None in `env/` or `docker-compose.yml`. On my machine port 8000 was taken by another local service, so I
moved the backend to 8001: `.env` (copy of `.env.example`) with `BACKEND_PORT=8001`, `BACKEND_URL` in
`robot/variables/bench_local.py` (default port, overridable with `BACKEND_PORT`/`BACKEND_URL`). The CI workflow runs
the suite inside the vehicle network (service names, `bench_ci.py`), so the published port does not matter there.

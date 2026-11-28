# Submission

> Borrador: completar al final.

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
come with the image, nothing is installed on the runner). Then it always uploads the artefact `robot-results`
(`report.html`, `log.html`, `output.xml`, `xunit.xml` and the bench logs: `docker compose ps/logs`, `traces/logs/*.dlt`)
and stops the bench.

| Trigger | Tests |
|---|---|
| push, pull request | `--include regression` (26 tests, `slow` excluded) |
| nightly at 02:00 UTC, manual "Run workflow" (scope `full`) | the whole suite (28 tests) |

The job is red when a test fails; with the defects found in this build (`docs/rca/`) it is expected to be red.

## Repository layout
| Path | Content |
|---|---|
| `features/` | Gherkin scenarios, **source of truth** for the tests one folder per requirement category (`REQ-API`, `REQ-LCK`, `REQ-CLI`, `REQ-CHG`, `REQ-ECU`, `REQ-NET`, `REQ-LOG`, `REQ-ADB`); test type in tags (`@smoke`, `@api`, `@e2e`, `@diagnostics`, `@positive`, `@negative`) |
| `robot/tests/` | Robot suites translated from `features/`, organised by test level: `01_smoke`, `02_api`, `03_e2e`, `04_diagnostics` (the `@smoke/@api/@e2e/@diagnostics` tag of each scenario decides the folder; one suite per feature and level, same base name as the `.feature`) |
| `robot/resources/steps/` | Gherkin step keywords (one keyword per step text) |
| `robot/resources/` | one resource per interface (`rest_api`, `adb`, `body_ecu`, `logs`, `pcap`) + `common`, `steps` |
| `robot/libraries/` | `BodyEcuLibrary.py` (gRPC), `DltLogLibrary.py` (log parsing) |
| `robot/variables/` | `bench_local.py` (host), `bench_ci.py` (toolbox) |
| `docs/TEST_STRATEGY.md` | strategy + traceability |
| `docs/rca/` | root cause analyses + evidence |
| `results/` | reports from a real run against this bench |

## Assumptions
- _..._

## Defects found
| Id | Requirement | Summary | RCA |
|---|---|---|---|
| | | | |

## Time spent
_..._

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

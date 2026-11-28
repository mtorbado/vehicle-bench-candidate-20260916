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
`.github/workflows/validation.yml` runs on every push / PR and uploads `report.html`, `log.html`, `output.xml`.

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
_..._

## Bench modifications
None in `env/` or `docker-compose.yml`. On my machine port 8000 was taken by another local service, so I
moved the backend to 8001: `.env` (copy of `.env.example`) with `BACKEND_PORT=8001`, `BACKEND_URL` in
`robot/variables/bench_local.py` and `BACKEND_PORT: "8001"` in the CI workflow.

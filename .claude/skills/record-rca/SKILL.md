---
name: record-rca
description: Records system defects found by the tests as Root Cause Analyses in docs/rca/ (new RCA, or update of the existing one for the same defect) and keeps the Reproducibility field of every RCA up to date from the Robot runs. Use whenever tests have been run (by me, with my permission, or in CI) and evaluate-test-results has classified a failure as a system defect, when a test linked to an RCA has run again (pass or fail), or when I ask to write or update an RCA.
---

## Why this skill exists

A defect only helps the project if it is written down with evidence, and an RCA is only convincing if its
reproducibility comes from real runs, not from memory. This skill decides **when** an RCA is written or updated
and keeps the **Reproducibility** field counted by a script, so the number is never guessed.

It works after `evaluate-test-results`: that skill classifies each failure; this one documents the failures
classified as **system defect**. A **test bug** (false positive) is never recorded as an RCA: it is fixed in the
test instead.

## Files

| Path | Content |
|---|---|
| `templates/RCA_TEMPLATE.md` | template of the exercise; every RCA follows its sections |
| `docs/rca/RCA-<NNN>-<short-title>.md` | one file per defect, `NNN` = next free number (001, 002…) |
| `docs/rca/evidence/RCA-<NNN>/` | evidence files the RCA cites (log extracts, API responses, pcap) |
| `scripts/update_rca_reproducibility.py` (in this skill) | updates Reproducibility + run history from `output.xml` |

Every RCA has, on top of the template:

- a **Detected by** row in the header table, with the tests that detect the defect, exactly as
  `` `<level folder>/<suite>.robot` › `<test name>` `` (several separated by `<br>`). This is what links runs to the RCA;
- a **Reproducibility** row written by the script, never by hand;
- a last section `## 9. Run history`, between `<!-- run-history:start -->` and `<!-- run-history:end -->`,
  also written by the script.

## After every test run

1. **Classify** each failure with `evaluate-test-results` (test bug or system defect).
2. **Update reproducibility, always**, also when everything passed, for every `output.xml` of the run
   (the script reads the file only, it does not run anything; tell me before running it):
   ```bash
   python3 -I .claude/skills/record-rca/scripts/update_rca_reproducibility.py results/output.xml
   ```
   Use `--dry-run` first if unsure, `--where ci` for CI runs. A run already recorded is skipped (same `generated`
   timestamp), so running it twice on the same file changes nothing.
3. For each failure classified as **system defect**:
   - **Same defect already recorded?** Look in `docs/rca/` for an RCA with the same requirement AND the same
     symptom (same failing step and message pattern, or same root cause). Same requirement alone is not enough:
     two different defects can break one requirement.
     - **Yes:** update that RCA: add the new request ids and evidence, new facts in Analysis, and add the test to
       **Detected by** if it is a new one (then run the script again so its runs are counted). Never delete
       earlier evidence.
     - **No:** create `RCA-<next NNN>-<short-title>.md` from the template, with **Detected by**, the evidence
       available on disk (API responses from `output.xml`, DLT lines by `req=` id), and a section listing the
       evidence still to collect. Then run the script so the first run appears in the history.
       Every new RCA also gets, always, the two corroborations of the next section (curl reproduction and
       OpenAPI contract).
   - If unsure whether it is the same defect, say so and ask me before merging two RCAs or creating a duplicate.
4. **A test linked to an RCA now passes:** do not close or delete the RCA. The script records the PASS; say in the
   report that the defect was not reproduced in that run and whether it looks fixed or intermittent.

## Two corroborations for every new RCA (always)

A supplier must be able to check the defect without our suite, and must see what was promised. For every new RCA:

1. **Manual reproduction with `curl`**, independent of Robot:
   - write `docs/rca/evidence/RCA-<NNN>/repro_curl.sh`: plain `sh` + `curl` only (no adb, no Python), a header with
     how to run it and what REQ-xxx expects, `BACKEND` defaulting to the bench port 8000 (overridable with
     `BACKEND=...`), the bench reset before and after, and one `== n.` title per step. When the vehicle side is needed,
     read it from the gateway telematics receiver published on the host (`GET :8081/telematics/state`, VHAL mirror);
   - check its syntax (`sh -n`), then **ask before running it** (it sends real commands to the bench);
   - when run, save its output as `repro_curl_output.txt` (header: who ran it, where, when, exact command) and the DLT
     lines of its request id as `dlt_curl_repro.txt`, and cite them in sections 2 and 3 of the RCA.
2. **OpenAPI contract evidence**: read `GET /openapi.json` (a copy taken earlier in the session is fine; say when it was
   taken) and save an excerpt as `openapi_<topic>.txt` with the paths, descriptions and schemas that concern the defect
   (field limits, enums, documented lifecycle, what a status field is said to contain), ending with a short
   "Contract: … / Observed: …" comparison. Cite it in section 3.1. If the contract says nothing relevant, write that
   explicitly in the RCA instead of skipping the check: "the contract does not cover X" is also a finding.

Both are listed in section 8 ("Evidence still to collect") until they exist; remove them from there when done.

## Writing rules

- Facts vs hypotheses: mark every hypothesis as such. Quote log lines with timestamp and request id; cite PCAP
  frame numbers or times.
- Evidence must be observable (API, ADB, logs, traces). Reading the source code in `env/` is not evidence.
- Evidence files go in `docs/rca/evidence/RCA-<NNN>/` with a header saying where and when they were taken and the
  exact command used.
- Collecting new evidence from the bench (adb, curl, tshark on live captures) is running something: ask first.
- Do not commit on your own initiative: say which branch the change is on and let me decide.

## Keeping this skill in sync

This skill lives in `~/.claude/skills/record-rca/` and is copied in the repository (`.claude/skills/record-rca/`,
script included). Keep both copies identical when it changes.

---
name: evaluate-test-results
description: Rules for evaluating the results of automated tests (Robot Framework runs against the bench, dry runs, CI runs) and reporting them honestly. Use whenever tests have been run and their outcome must be judged, a failing test must be explained or fixed, or results are summarised for me, a report, an RCA or CI.
---

## Why this skill exists

A test suite is only useful if its red and green mean something. These rules decide how a test result is
judged and reported, so that a failure is never hidden and a pass is never claimed without proof. They apply
to every test, whoever wrote it (me or an AI assistant).

## Rules

1. **Never weaken a test to turn it green.** Do not loosen an assertion, widen a timeout beyond what a
   requirement or a known period justifies, remove a case from an `Examples` table, skip a step or retry an
   action until it passes. If the expected behaviour itself is wrong, change the `.feature` first (and say why),
   then translate again.
2. **Classify every failure** as exactly one of:
   - **Test bug**: the test, its keywords or its data are wrong (wrong step, wrong parsing, wrong timing
     assumption). Fix it and run again.
   - **System defect**: the system under test does not meet a requirement. Keep the test red and report the
     defect with evidence (see rule 4).
   State the classification explicitly for each failure, never leave it implicit.
3. **Measure intermittent behaviour, do not retry it.** Collect N samples, count the failures, then assert.
   Report the ratio (`x of N`). An intermittent failure of the system is a result, not noise.
4. **Back every conclusion with evidence** from the run: the failing step and its message, request ids, API
   responses, log lines, PCAP frames. Distinguish facts from hypotheses.
5. **Report only what was actually run.** Say which suites were dry-run only, which were run against the bench,
   and which were not run at all. Never present a dry run as a real result.
6. **Record system defects and keep their reproducibility counted.** After classifying, apply the `record-rca`
   skill: every system defect goes to an RCA in `docs/rca/` (new, or update of the existing one for the same
   defect), and every run of a test linked to an RCA updates its Reproducibility field. Test bugs are not
   recorded as RCAs.

## Adding rules

Add new rules to the list above as they come up (numbered, one idea each, with a short reason when it is not
obvious). Keep this file in sync with its copy in the repository (`.claude/skills/evaluate-test-results/`).

---
name: robot-keywords-by-branch
description: Implements everything the Robot Framework suites need (interface resources, variables, Python libraries and Gherkin step keywords) once the .robot tests exist, one interface per Git branch, stopping after each push so I can review, open the PR and merge, and telling me which tests I can already run and how. Use when the .robot suites are translated and I ask to implement, continue or resume their keywords/resources, or say a branch was merged and the next one can start.
---

## Who I am and why this skill exists

I do not know Robot Framework and I review every piece of code before it reaches `main`. The `.robot`
suites already exist (translated from Gherkin with `from-gherkin-to-robot`), but they cannot run until
the keywords behind their steps exist. This skill builds that layer in small, reviewable pieces:
**one interface per branch, one branch at a time, and nothing new until I merge.**

## Before the first branch

1. Read the suites (`robot/tests/**/*.robot`) and the `.feature` files they come from, on an up-to-date `main`.
2. List every step text and the interfaces it needs (REST, ADB, gRPC, logs, PCAP). Count in how many suites
   each step appears: steps used in more than one suite are **shared steps**.
3. Tell me the plan (order of branches, what goes in each) and wait for my go.

## Order of the branches

Bottom-up, following the layers of the project:

| # | Branch | Adds |
|---|---|---|
| 1 | `rest_api_resource` | `robot/resources/rest_api.resource`, REST variables, shared steps that only need REST |
| 2 | `adb_resource` | `robot/resources/adb.resource`, ADB variables (serial), shared steps whose last missing interface is ADB |
| 3 | `body_ecu_resource` | `robot/resources/body_ecu.resource` (+ `robot/libraries/` gRPC library if needed), gRPC variables, shared steps |
| 4 | `logs_resource` | `robot/resources/logs.resource` (+ log parsing library if needed), shared steps |
| 5 | `pcap_resource` | `robot/resources/pcap.resource`, capture paths, shared steps |

After the five interfaces, the steps used by a single suite are added the same way, one test level per
branch (`steps_01_smoke`, `steps_02_api`, `steps_03_e2e`, `steps_04_diagnostics`). Propose this phase to me
before starting it.

## The loop, for every branch

1. **Start from main:** `git switch main && git pull`, then `git switch -c <branch>`.
2. **Add only what belongs to this branch:**
   - the interface resource, with one `[Documentation]` per keyword;
   - the variables it needs, in `robot/variables/` (host file and in-network/CI file), each one with a
     comment saying where its value or timeout comes from (requirement id, doc, known period);
   - the shared steps that become implementable: a step goes in the branch of the **last interface it
     needs**, so no pushed step depends on code that does not exist yet. If a step is the setup of every
     test (e.g. the Background), implement the part that is possible now and say what will be added later;
   - steps used by a single suite only when I ask for it (for example, to be able to run a smoke test).
3. **Follow the step rules of `from-gherkin-to-robot`:** keyword named with the exact step text, `When`
   steps act and remember, `Then` steps decide, no hard-coded addresses, justified timeouts, no two
   keywords matching the same text.
4. **Verify without touching the bench:** dry run (`robot --dryrun ...`), which only checks that steps resolve
   to exactly one keyword. Say before running it. **Never run anything against the bench without telling me
   first.** Failures of steps that do not exist yet are expected; any other error is fixed before committing.
5. **Commit and push the branch** (`git push -u origin <branch>`). Clear commit message listing what was added.
   Do not open the pull request and never merge: I do both.
6. **Stop and report** (format below). Do not start the next branch in the same turn.
7. **Review loop:** changes I ask for go on the same branch (commit + push again, report again).
8. **When I say it is merged**, go back to step 1 with the next branch.

## Report after each push

Short, in my language, without assuming Robot Framework knowledge:

1. Branch and commit pushed.
2. What was added, file by file (links), and the shared steps implemented.
3. Decisions I should review (anything partial, anything that deviates from this skill).
4. **Runnable tests:** which tests now have every step implemented (checked with the dry run), and the
   exact command to run only those, from the host and/or the toolbox (`robot/tests/<suite>.robot`,
   `--test`, `--include`). Say what each one needs to be up (bench, adb, tshark...). If none is runnable
   yet, say so and what is missing for the closest one.
5. What was only dry-run and what was not run at all (see `evaluate-test-results`).

When tests have been run (by me or with my permission), judge the results with `evaluate-test-results`.
Use `explain` when a concept needs plain-language explanation.

## Keeping this skill in sync

This skill lives in `~/.claude/skills/robot-keywords-by-branch/` and is copied in the repository
(`.claude/skills/robot-keywords-by-branch/`). Keep both copies identical when it changes.

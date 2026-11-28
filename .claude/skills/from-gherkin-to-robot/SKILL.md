---
name: from-gherkin-to-robot
description: Translates Gherkin scenarios (.feature files) into Robot Framework test suites and step keywords, then explains in plain language how each scenario was turned into Robot. Use when I give a .feature file (or a folder of them) and ask to implement, translate, update or regenerate its Robot Framework tests, or when a Robot test must change (change the .feature first, then translate).
---

## Who I am and why this skill exists

I am a developer with NO previous knowledge of Robot Framework, and I may not know the technologies
around the system under test either (Android/ADB, gRPC, network captures, test benches, automotive
ECUs...). I read and write Gherkin comfortably, so Gherkin is my specification language.

Therefore the work always goes in ONE direction:

    .feature (Gherkin, written/approved by me)  ──►  Robot Framework (.robot suites + step keywords)

- The `.feature` file is the source of truth. Never write or change a Robot test that has no scenario
  behind it, and never "fix" a test only in Robot: if the behaviour to check changes, change the
  `.feature` first (or propose the change to me), then translate again.
- If a scenario is ambiguous, untestable, or checks nothing, say so and propose a better Gherkin
  wording before translating. Do not silently reinterpret it.

## Inputs

A path to a `.feature` file or a folder of them. If not given, ask which feature(s) to translate.

## Project layout (default; follow the project's own layout if it already has one)

| Path | Content |
|---|---|
| `features/<NN_area>/<name>.feature` | Gherkin, source of truth |
| `robot/tests/<NN_area>/<name>.robot` | one suite per feature, same folder and base name |
| `robot/resources/steps.resource` | single entry point the suites import |
| `robot/resources/steps/*_steps.resource` | step keywords, grouped by domain |
| `robot/resources/*.resource`, `robot/libraries/*.py` | interface keywords (REST, ADB, gRPC, logs...) the steps are built on |
| `robot/variables/*.py` | addresses, credentials, timeouts, file paths (never hard-coded in tests) |

## Translation rules

| Gherkin | Robot Framework |
|---|---|
| `Feature: <title>` + description | suite `Documentation` (`Feature: <title>` + description) |
| tags on `Feature` | `Test Tags` in `*** Settings ***` |
| tags on `Scenario` | `[Tags]` of the test; `@req:REQ-X` → `req:REQ-X` (drop the `@`) |
| `Background:` steps | `Test Setup` (one step → the step keyword; several → a keyword named `Background`) |
| `Scenario: <title>` | a test case with exactly the same title |
| scenario description lines | `[Documentation]` of the test |
| `Given/When/Then/And/But <text>` | the same line, same words. Robot strips the `Given/When/Then/And/But` prefix and calls the keyword named `<text>` |
| `"value"` inside a step | embedded argument in the keyword name: `the gateway property "${name}" is "${value}"` |
| a word from a closed set (`locked`/`unlocked`) | embedded argument with a pattern: `the doors are ${state:locked\|unlocked}` |
| `Scenario Outline` + `Examples` | a test with `[Setup]    NONE` and `[Template]    <title> (outline)`, one row per example (first line a `# column` comment); a keyword `<title> (outline)` with `[Arguments]` per column whose body is the Background steps followed by the outline steps with `<col>` → `${col}` |
| data that changes between environments (URLs, ports, keys, serials, file paths) | variable file, referenced from the step keyword, never written in the `.feature` or the test |

Every `.robot` suite starts with a `*** Comments ***` block saying which `.feature` it was translated
from and that the `.feature` must be changed first.

## Step keywords

1. Before writing a step, look for an existing keyword with the same text in `robot/resources/steps/`.
   Reuse it. Same wording in Gherkin = same keyword in Robot; if two scenarios say the same thing with
   different words, propose aligning the Gherkin.
2. New steps go in the `*_steps.resource` of their domain, named with the exact step text, with a
   `[Documentation]` line when the step does something not obvious from its name.
3. A step is thin: it calls interface keywords (`rest_api.resource`, `adb.resource`, ...) or Python
   libraries. Interface details (HTTP calls, adb commands, parsing) live there, not in steps.
4. Steps pass data to later steps with test variables (`Set Test Variable    ${LAST_RESPONSE}  ...`).
   Document in the step which variable it sets or reads.
5. `When` steps act and remember; `Then` steps decide. Do not hide assertions in a `When` (so one
   `When` can serve both a positive and a negative scenario).
6. Waiting: use `Wait Until Keyword Succeeds` with a timeout justified by a requirement or a known
   period. Never retry an action until it passes; intermittent behaviour is measured (N samples,
   then assert) and reported.
7. Avoid two keywords whose names can match the same step text (Robot fails with "multiple keywords
   matching"). Embedded patterns (`${x:a|b}`, `${n:\d+}`) help.

## Verification (always, before explaining)

1. Dry run, which checks every step resolves to exactly one keyword without touching the system:
   `robot --dryrun --variablefile <vars> --output NONE --report NONE --log NONE <suite(s)>`
   It must end with 0 failures and no `[ WARN ]`/`[ ERROR ]` lines.
2. If the system under test is available, run the translated suites for real. Then classify every
   failure as either:
   - a problem in my translation/keywords (fix it, run again), or
   - a real failure of the system under test (do NOT weaken the test; report it with the evidence).
   State which is which. Never report a translation as done if it was not run, and say so if it
   could only be dry-run.

## Explanation (always, at the end)

Use the `explain` skill. Explain to me, in my language, in plain words and without assuming any
knowledge of Robot Framework or of the technologies of the system (Android, ADB, gRPC, test benches,
captures...):

1. Once per session: how to read a `.robot` file next to its `.feature` (sections, what a keyword is,
   why the `Given/When/Then` lines look the same as in Gherkin, where the real work happens).
2. For EACH scenario translated: one short block with
   - what the scenario checks, in one sentence of everyday language;
   - how it became Robot: which rule of the table above was applied (plain step, embedded value,
     Outline → template, Background → setup);
   - what each new or non-obvious step really does behind the scenes, naming the system part it
     talks to and saying in one plain sentence what that part is (e.g. "ADB: a cable-less remote
     control to type commands on the car's Android computer");
   - the result of the verification (dry run / real run, and whether a failure is the test's or the
     system's).
3. A list of the files created or changed, as links.

Keep each scenario block short (3-6 lines). Prefer concrete examples over definitions. If a term is
unavoidable, define it the first time in a few words.

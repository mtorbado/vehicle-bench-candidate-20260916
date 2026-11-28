*** Settings ***
Documentation     Single entry point imported by every suite in robot/tests: all Gherkin step keywords plus
...               the suite setup. Suites never import interface resources directly.
...
...               Step keywords are grouped by domain in steps/. Each keyword is named with the exact text
...               of a Gherkin step (Robot strips the Given/When/Then/And/But prefix before matching).
Resource          steps/bench_steps.resource
Resource          steps/command_steps.resource
Resource          steps/vehicle_steps.resource
Resource          steps/diagnostics_steps.resource


*** Keywords ***
Bench Suite Setup
    [Documentation]    Runs once per suite: opens the REST sessions. The ADB connection is NOT opened here but
    ...    the first time an ADB keyword needs it (``Connect Gateway`` in adb.resource), so suites that only
    ...    use REST also run on a machine without ``adb``.
    Open Backend Session

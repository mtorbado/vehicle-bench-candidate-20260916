*** Settings ***
Documentation     Single entry point imported by every suite in robot/tests: all Gherkin step keywords plus
...               the suite setup. Suites never import interface resources directly.
...
...               Step keywords are grouped by domain in steps/. Each keyword is named with the exact text
...               of a Gherkin step (Robot strips the Given/When/Then/And/But prefix before matching).
Resource          steps/bench_steps.resource
Resource          steps/command_steps.resource


*** Keywords ***
Bench Suite Setup
    [Documentation]    Runs once per suite: opens the connection to every interface of the bench.
    ...    Today only the REST backend; ADB and gRPC are added with their resources.
    Open Backend Session

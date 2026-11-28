*** Comments ***
Translated from features/REQ-LOG/logs_and_traceability.feature, scenarios tagged @diagnostics (skill from-gherkin-to-robot).
The .feature file is the source of truth: change it first, then translate again.


*** Settings ***
Documentation     Feature: Logging and traceability
Resource          ../../resources/steps.resource
Suite Setup       Bench Suite Setup
Test Setup        the bench is in factory state
Test Tags         logs


*** Test Cases ***
Every remote command is traceable across nodes
    [Tags]    req:REQ-LOG-001    diagnostics    positive    regression
    [Setup]    NONE
    [Template]    Every remote command is traceable across nodes (outline)
    # endpoint
    /vehicle/lock
    /vehicle/unlock
    /climate/start
    /climate/stop
    /charging/start
    /charging/stop

Nominal flows produce no gateway errors
    [Tags]    req:REQ-LOG-002    diagnostics    positive    regression
    When the user runs the nominal flows "/vehicle/unlock, /vehicle/lock, /climate/start, /climate/stop, /charging/start, /charging/stop"
    Then the gateway log contains no ERROR entries


*** Keywords ***
Every remote command is traceable across nodes (outline)
    [Documentation]    Scenario Outline body; one call per row of the Examples table.
    ...    Each row runs the Background first, as an independent Gherkin example would.
    [Arguments]    ${endpoint}
    Given the bench is in factory state
    When the user sends the "${endpoint}" command
    Then the command reaches a terminal state
    And its request id appears in the backend, gateway and Body ECU logs
    And its request id appears in the gateway logcat

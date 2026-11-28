*** Comments ***
Translated from features/REQ-ECU/body_ecu_interaction.feature, scenarios tagged @diagnostics (skill from-gherkin-to-robot).
The .feature file is the source of truth: change it first, then translate again.


*** Settings ***
Documentation     Feature: Gateway / Body ECU interaction
...               Verifies the supplier claim KI-217 ("slow heartbeats are cosmetic").
Resource          ../../resources/steps.resource
Suite Setup       Bench Suite Setup
Test Setup        the bench is in factory state


*** Test Cases ***
Heartbeat latency warnings stay below ten percent
    [Tags]    req:REQ-ECU-001    diagnostics    positive    slow    logs
    When the gateway heartbeat is observed for "120" seconds
    Then at least "30" heartbeats are observed
    And at most "10" % of them are latency warnings

Gateway forwards every command exactly once
    [Tags]    req:REQ-ECU-002    diagnostics    positive    logs    regression
    [Setup]    NONE
    [Template]    Gateway forwards every command exactly once (outline)
    # endpoint
    /vehicle/lock
    /vehicle/unlock
    /climate/start
    /climate/stop
    /charging/start
    /charging/stop


*** Keywords ***
Gateway forwards every command exactly once (outline)
    [Documentation]    Scenario Outline body; one call per row of the Examples table.
    ...    Each row runs the Background first, as an independent Gherkin example would.
    [Arguments]    ${endpoint}
    Given the bench is in factory state
    When the user sends the "${endpoint}" command
    Then the command reaches a terminal state
    And the gateway forwards it to the Body ECU in exactly one gRPC call

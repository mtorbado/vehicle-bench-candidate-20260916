*** Comments ***
Translated from features/REQ-CLI/climate.feature, scenarios tagged @e2e (skill from-gherkin-to-robot).
The .feature file is the source of truth: change it first, then translate again.


*** Settings ***
Documentation     Feature: HVAC pre-conditioning
Resource          ../../resources/steps.resource
Suite Setup       Bench Suite Setup
Test Setup        the bench is in factory state


*** Test Cases ***
Climate start applies the requested set point
    [Tags]    req:REQ-CLI-001    req:REQ-CLI-004    req:REQ-ADB-002    e2e    positive    regression
    [Setup]    NONE
    [Template]    Climate start applies the requested set point (outline)
    # temperature
    22.0
    22.5
    16.0
    28.0
    19.5

Climate stop stops pre-conditioning on all nodes
    [Tags]    req:REQ-CLI-003    e2e    positive    regression
    Given climate pre-conditioning is running at "21.0" °C
    When the user sends the "/climate/stop" command
    Then the command completes
    And climate is reported inactive by the backend, the gateway and the Body ECU within 10s

Backend shows the set point applied by the Body ECU
    [Documentation]    The set point shown by the backend must be the one the vehicle applied, also when the vehicle
    ...    does not apply the requested one. 35.0 °C is used because the Body ECU limits the set point
    ...    to 28.0 °C (found while analysing RCA-002, recorded as RCA-003).
    [Tags]    req:REQ-CLI-004    e2e    positive    regression
    When the user requests climate start at "35.0" °C
    Then the backend shows the same set point as the Body ECU within 10s


*** Keywords ***
Climate start applies the requested set point (outline)
    [Documentation]    Scenario Outline body; one call per row of the Examples table.
    ...    Each row runs the Background first, as an independent Gherkin example would.
    [Arguments]    ${temperature}
    Given the bench is in factory state
    When the user requests climate start at "${temperature}" °C
    Then the command completes
    And climate is reported active by the backend, the gateway and the Body ECU within 10s
    And the set point is "${temperature}" °C on the backend, the gateway and the Body ECU within 10s

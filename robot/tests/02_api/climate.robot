*** Comments ***
Translated from features/REQ-CLI/climate.feature, scenarios tagged @api (skill from-gherkin-to-robot).
The .feature file is the source of truth: change it first, then translate again.


*** Settings ***
Documentation     Feature: HVAC pre-conditioning
Resource          ../../resources/steps.resource
Suite Setup       Bench Suite Setup
Test Setup        the bench is in factory state


*** Test Cases ***
Climate set point outside the allowed range is rejected
    [Tags]    req:REQ-CLI-002    api    negative    rest    regression
    [Setup]    NONE
    [Template]    Climate set point outside the allowed range is rejected (outline)
    # temperature
    15.5
    28.5
    35.0
    -5


*** Keywords ***
Climate set point outside the allowed range is rejected (outline)
    [Documentation]    Scenario Outline body; one call per row of the Examples table.
    ...    Each row runs the Background first, as an independent Gherkin example would.
    [Arguments]    ${temperature}
    Given the bench is in factory state
    When the user requests climate start at "${temperature}" °C
    Then the backend answers HTTP 422
    And no command reaches the vehicle

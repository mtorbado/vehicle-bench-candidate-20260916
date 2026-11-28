*** Comments ***
Translated from features/REQ-CHG/charging.feature, scenarios tagged @api (skill from-gherkin-to-robot).
The .feature file is the source of truth: change it first, then translate again.


*** Settings ***
Documentation     Feature: Remote charging
Resource          ../../resources/steps.resource
Suite Setup       Bench Suite Setup
Test Setup        the bench is in factory state


*** Test Cases ***
Charging target outside the allowed range is rejected
    [Documentation]    Just below and just above the limits, far below, far above, zero and a negative value.
    [Tags]    req:REQ-CHG-003    api    negative    rest    regression
    [Setup]    NONE
    [Template]    Charging target outside the allowed range is rejected (outline)
    # soc
    49
    5
    0
    -1
    101
    9999


*** Keywords ***
Charging target outside the allowed range is rejected (outline)
    [Documentation]    Scenario Outline body; one call per row of the Examples table.
    ...    Each row runs the Background first, as an independent Gherkin example would.
    [Arguments]    ${soc}
    Given the bench is in factory state
    When the user requests charging start with target "${soc}" %
    Then the backend answers HTTP 422
    And no command reaches the vehicle

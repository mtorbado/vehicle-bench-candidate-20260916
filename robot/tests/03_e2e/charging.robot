*** Comments ***
Translated from features/REQ-CHG/charging.feature, scenarios tagged @e2e (skill from-gherkin-to-robot).
The .feature file is the source of truth: change it first, then translate again.


*** Settings ***
Documentation     Feature: Remote charging
Resource          ../../resources/steps.resource
Suite Setup       Bench Suite Setup
Test Setup        the bench is in factory state


*** Test Cases ***
Charging start charges towards the target
    [Tags]    req:REQ-CHG-001    e2e    positive    regression
    [Setup]    NONE
    [Template]    Charging start charges towards the target (outline)
    # soc
    50
    65
    80
    95
    100

Charging stop stops charging on all nodes
    [Tags]    req:REQ-CHG-002    req:REQ-ECU-002    e2e    positive    regression
    [Setup]    NONE
    [Template]    Charging stop stops charging on all nodes (outline)
    # soc
    50
    65
    80
    95
    100

Charging completes when the target is reached
    [Documentation]    The lowest valid target (50 %) is the closest one to the factory state of charge (42 %), so it is
    ...    reached in the shortest possible time: 8 % x 3 s per % = about 24 s.
    [Tags]    req:REQ-CHG-004    e2e    positive    regression
    When the user requests charging start with target "50" %
    Then the command completes
    And within 30 seconds the Body ECU reports charging "COMPLETE"
    And within 10 seconds the backend reports charging "COMPLETE"


*** Keywords ***
Charging start charges towards the target (outline)
    [Documentation]    Scenario Outline body; one call per row of the Examples table.
    ...    Each row runs the Background first, as an independent Gherkin example would.
    [Arguments]    ${soc}
    Given the bench is in factory state
    When the user requests charging start with target "${soc}" %
    Then the command completes
    And charging is reported "CHARGING" by the backend, the gateway and the Body ECU within 10s
    And the backend reports a charging target of "${soc}" %
    And within 10 seconds the state of charge has increased by at least 1 %

Charging stop stops charging on all nodes (outline)
    [Documentation]    Scenario Outline body; one call per row of the Examples table.
    ...    Each row runs the Background first, as an independent Gherkin example would.
    [Arguments]    ${soc}
    Given the bench is in factory state
    Given charging is running with target "${soc}" %
    When the user sends the "/charging/stop" command
    Then the command completes
    And charging is reported "IDLE" by the backend, the gateway and the Body ECU within 10s

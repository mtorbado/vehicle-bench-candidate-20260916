*** Comments ***
Translated from features/REQ-ADB/gateway_adb.feature, scenarios tagged @e2e (skill from-gherkin-to-robot).
The .feature file is the source of truth: change it first, then translate again.


*** Settings ***
Documentation     Feature: Gateway diagnostics over ADB
Resource          ../../resources/steps.resource
Suite Setup       Bench Suite Setup
Test Setup        the bench is in factory state
Test Tags         adb


*** Test Cases ***
VHAL mirror follows the Body ECU for doors, climate and chargings
    [Tags]    req:REQ-ADB-002    e2e    positive    regression
    When the user sends the "/vehicle/unlock" command
    Then the doors are reported as unlocked by the backend, the gateway and the Body ECU within 10s
    When the user requests climate start at "21.5" °C
    Then climate is reported active by the backend, the gateway and the Body ECU within 10s
    And the set point is "21.5" °C on the backend, the gateway and the Body ECU within 10s
    When the user requests charging start with target "80" %
    Then charging is reported "CHARGING" by the backend, the gateway and the Body ECU within 10s

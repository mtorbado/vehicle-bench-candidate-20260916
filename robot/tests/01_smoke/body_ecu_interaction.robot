*** Comments ***
Translated from features/REQ-ECU/body_ecu_interaction.feature, scenarios tagged @smoke (skill from-gherkin-to-robot).
The .feature file is the source of truth: change it first, then translate again.


*** Settings ***
Documentation     Feature: Gateway / Body ECU interaction
...               Verifies the supplier claim KI-217 ("slow heartbeats are cosmetic").
Resource          ../../resources/steps.resource
Suite Setup       Bench Suite Setup
Test Setup        the bench is in factory state


*** Test Cases ***
Body ECU answers state requests
    [Tags]    smoke    positive    grpc    regression
    When the tester reads the Body ECU state
    Then the Body ECU state contains "doors_locked"

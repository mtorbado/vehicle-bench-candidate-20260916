*** Comments ***
Translated from features/REQ-LCK/central_locking.feature, scenarios tagged @e2e (skill from-gherkin-to-robot).
The .feature file is the source of truth: change it first, then translate again.


*** Settings ***
Documentation     Feature: Central locking
Resource          ../../resources/steps.resource
Suite Setup       Bench Suite Setup
Test Setup        the bench is in factory state


*** Test Cases ***
Lock command locks the doors on all nodes
    [Tags]    req:REQ-LCK-001    e2e    positive    regression
    Given the doors are unlocked
    When the user sends the "/vehicle/lock" command
    Then the command completes
    And the doors are reported as locked by the backend, the gateway and the Body ECU within 10s

Unlock command unlocks the doors on all nodes
    [Tags]    req:REQ-LCK-002    e2e    positive    regression
    Given the doors are locked
    When the user sends the "/vehicle/unlock" command
    Then the command completes
    And the doors are reported as unlocked by the backend, the gateway and the Body ECU within 10s

Lock and unlock cycles never fail
    [Documentation]    Intermittent behaviour is measured, never retried until green: all cycles run,
    ...    failures are counted and reported together with what the doors physically did.
    [Tags]    req:REQ-LCK-003    e2e    positive    slow
    When the user runs "20" lock/unlock cycles
    Then the failed commands are listed with the Body ECU door state
    And no lock/unlock command has FAILED

Lock and unlock do not change climate or charging
    [Tags]    req:REQ-LCK-004    e2e    positive    regression
    Given climate pre-conditioning is running at "22.0" °C
    When the user sends the "/vehicle/unlock" command
    And the command reaches a terminal state
    And the user sends the "/vehicle/lock" command
    And the command reaches a terminal state
    Then the Body ECU climate and charging state are unchanged

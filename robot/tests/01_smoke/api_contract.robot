*** Comments ***
Translated from features/REQ-API/api_contract.feature, scenarios tagged @smoke (skill from-gherkin-to-robot).
The .feature file is the source of truth: change it first, then translate again.


*** Settings ***
Documentation     Feature: REST API contract of the backend
Resource          ../../resources/steps.resource
Suite Setup       Bench Suite Setup
Test Setup        the bench is in factory state
Test Tags         rest


*** Test Cases ***
Backend reports the expected vehicle
    [Tags]    req:REQ-API-005    smoke    positive    regression
    When the tester requests the "/vehicle/status"
    Then the backend reports the expected vehicle VIN

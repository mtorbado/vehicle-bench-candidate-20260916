*** Comments ***
Translated from features/REQ-ADB/gateway_adb.feature, scenarios tagged @smoke (skill from-gherkin-to-robot).
The .feature file is the source of truth: change it first, then translate again.


*** Settings ***
Documentation     Feature: Gateway diagnostics over ADB
Resource          ../../resources/steps.resource
Suite Setup       Bench Suite Setup
Test Setup        the bench is in factory state
Test Tags         adb


*** Test Cases ***
Gateway is booted and reachable over ADB
    [Tags]    req:REQ-ADB-001    smoke    positive    regression
    When the tester connects to the gateway over ADB
    Then the gateway property "ro.product.model" is "TCU-GW-2"
    And the gateway property "sys.boot_completed" is "1"
    And the gateway property "init.svc.telematics" is "running"

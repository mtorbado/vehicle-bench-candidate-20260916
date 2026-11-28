@adb
Feature: Gateway diagnostics over ADB

  Background:
    Given the bench is in factory state

  @req:REQ-ADB-001 @smoke @positive @regression
  Scenario: Gateway is booted and reachable over ADB
    When the tester connects to the gateway over ADB
    Then the gateway property "ro.product.model" is "TCU-GW-2"
    And the gateway property "sys.boot_completed" is "1"
    And the gateway property "init.svc.telematics" is "running"

  @req:REQ-ADB-002 @e2e @positive @regression
  Scenario: VHAL mirror follows the Body ECU for doors, climate and chargings
    When the user sends the "/vehicle/unlock" command
    Then the doors are reported as unlocked by the backend, the gateway and the Body ECU within 10s
    When the user requests climate start at "21.5" °C
    Then climate is reported active by the backend, the gateway and the Body ECU within 10s
    And the set point is "21.5" °C on the backend, the gateway and the Body ECU within 10s
    When the user requests charging start with target "80" %
    Then charging is reported "CHARGING" by the backend, the gateway and the Body ECU within 10s

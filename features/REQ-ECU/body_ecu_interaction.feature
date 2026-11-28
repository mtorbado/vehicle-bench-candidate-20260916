Feature: Gateway / Body ECU interaction
  Verifies the supplier claim KI-217 ("slow heartbeats are cosmetic").

  Background:
    Given the bench is in factory state

  @smoke @positive @grpc @regression
  Scenario: Body ECU answers state requests
    When the tester reads the Body ECU state
    Then the Body ECU state contains "doors_locked"

  @req:REQ-ECU-001 @diagnostics @positive @slow @logs
  Scenario: Heartbeat latency warnings stay below ten percent
    When the gateway heartbeat is observed for "120" seconds
    Then at least "30" heartbeats are observed
    And at most "10" % of them are latency warnings

  @req:REQ-ECU-002 @diagnostics @positive @logs @regression
  Scenario Outline: Gateway forwards every command exactly once
    When the user sends the "<endpoint>" command
    Then the command reaches a terminal state
    And the gateway forwards it to the Body ECU in exactly one gRPC call

    Examples:
      | endpoint        |
      | /vehicle/lock   |
      | /vehicle/unlock |
      | /climate/start  |
      | /climate/stop   |
      | /charging/start |
      | /charging/stop  |

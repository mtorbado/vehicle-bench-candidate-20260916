@logs
Feature: Logging and traceability

  Background:
    Given the bench is in factory state

  @req:REQ-LOG-001 @diagnostics @positive @regression
  Scenario Outline: Every remote command is traceable across nodes
    When the user sends the "<endpoint>" command
    Then the command reaches a terminal state
    And its request id appears in the backend, gateway and Body ECU logs
    And its request id appears in the gateway logcat

    Examples:
      | endpoint        |
      | /vehicle/lock   |
      | /vehicle/unlock |
      | /climate/start  |
      | /climate/stop   |
      | /charging/start |
      | /charging/stop  |

  @req:REQ-LOG-002 @diagnostics @positive @regression
  Scenario: Nominal flows produce no gateway errors
    When the user runs the nominal flows "/vehicle/unlock, /vehicle/lock, /climate/start, /climate/stop, /charging/start, /charging/stop"
    Then the gateway log contains no ERROR entries

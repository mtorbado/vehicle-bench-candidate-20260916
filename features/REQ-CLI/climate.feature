Feature: HVAC pre-conditioning

  Background:
    Given the bench is in factory state

  @req:REQ-CLI-001 @req:REQ-CLI-004 @req:REQ-ADB-002 @e2e @positive @regression
  Scenario Outline: Climate start applies the requested set point
    When the user requests climate start at "<temperature>" °C
    Then the command completes
    And climate is reported active by the backend, the gateway and the Body ECU within 10s
    And the set point is "<temperature>" °C on the backend, the gateway and the Body ECU within 10s

    Examples:
      | temperature |
      | 22.0        |
      | 22.5        |
      | 16.0        |
      | 28.0        |
      | 19.5        |

  @req:REQ-CLI-002 @api @negative @rest @regression
  Scenario Outline: Climate set point outside the allowed range is rejected
    When the user requests climate start at "<temperature>" °C
    Then the backend answers HTTP 422
    And no command reaches the vehicle

    Examples:
      | temperature |
      | 15.5        |
      | 28.5        |
      | 35.0        |
      | -5          |

  @req:REQ-CLI-003 @e2e @positive @regression
  Scenario: Climate stop stops pre-conditioning on all nodes
    Given climate pre-conditioning is running at "21.0" °C
    When the user sends the "/climate/stop" command
    Then the command completes
    And climate is reported inactive by the backend, the gateway and the Body ECU within 10s



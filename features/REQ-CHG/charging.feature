Feature: Remote charging

  Background:
    Given the bench is in factory state

  @req:REQ-CHG-001 @e2e @positive @regression
  Scenario Outline: Charging start charges towards the target
    When the user requests charging start with target "<soc>" %
    Then the command completes
    And charging is reported "CHARGING" by the backend, the gateway and the Body ECU within 10s
    And the backend reports a charging target of "<soc>" %
    And within 10 seconds the state of charge has increased by at least 1 %

    Examples:
      | soc |
      | 50  |
      | 65  |
      | 80  |
      | 95  |
      | 100 |

  @req:REQ-CHG-002 @req:REQ-ECU-002 @e2e @positive @regression
  Scenario Outline: Charging stop stops charging on all nodes
    Given charging is running with target "<soc>" %
    When the user sends the "/charging/stop" command
    Then the command completes
    And charging is reported "IDLE" by the backend, the gateway and the Body ECU within 10s

    Examples:
      | soc |
      | 50  |
      | 65  |
      | 80  |
      | 95  |
      | 100 |


  @req:REQ-CHG-003 @api @negative @rest @regression
  Scenario Outline: Charging target outside the allowed range is rejected
    Just below and just above the limits, far below, far above, zero and a negative value.

    When the user requests charging start with target "<soc>" %
    Then the backend answers HTTP 422
    And no command reaches the vehicle

    Examples:
      | soc  |
      | 49   |
      | 5    |
      | 0    |
      | -1   |
      | 101  |
      | 9999 |
  
  @req:REQ-CHG-004 @e2e @positive @regression
  Scenario: Charging completes when the target is reached
    The lowest valid target (50 %) is the closest one to the factory state of charge (42 %), so it is
    reached in the shortest possible time: 8 % x 3 s per % = about 24 s.

    When the user requests charging start with target "50" %
    Then the command completes
    And within 30 seconds the Body ECU reports charging "COMPLETE"
    And within 10 seconds the backend reports charging "COMPLETE"


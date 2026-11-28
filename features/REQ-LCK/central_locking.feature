Feature: Central locking

  Background:
    Given the bench is in factory state

  @req:REQ-LCK-001 @e2e @positive @regression
  Scenario: Lock command locks the doors on all nodes
    Given the doors are unlocked
    When the user sends the "/vehicle/lock" command
    Then the command completes
    And the doors are reported as locked by the backend, the gateway and the Body ECU within 10s

  @req:REQ-LCK-002 @e2e @positive @regression
  Scenario: Unlock command unlocks the doors on all nodes
    Given the doors are locked
    When the user sends the "/vehicle/unlock" command
    Then the command completes
    And the doors are reported as unlocked by the backend, the gateway and the Body ECU within 10s

  @req:REQ-LCK-003 @e2e @positive @slow
  Scenario: Lock and unlock cycles never fail
    Intermittent behaviour is measured, never retried until green: all cycles run,
    failures are counted and reported together with what the doors physically did.

    When the user runs "20" lock/unlock cycles
    Then the failed commands are listed with the Body ECU door state
    And no lock/unlock command has FAILED

  @req:REQ-LCK-004 @e2e @positive @regression
  Scenario: Lock and unlock do not change climate or charging
    Given climate pre-conditioning is running at "22.0" °C
    When the user sends the "/vehicle/unlock" command
    And the command reaches a terminal state
    And the user sends the "/vehicle/lock" command
    And the command reaches a terminal state
    Then the Body ECU climate and charging state are unchanged

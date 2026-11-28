@pcap
Feature: gRPC deadlines on the in-vehicle network

  @req:REQ-NET-001 @diagnostics @positive @regression
  Scenario: No SetDoorLock stream is cancelled by the gateway
    Given the lock/unlock capture of this build
    When the tester analyses the gRPC traffic in the capture
    Then the capture contains SetDoorLock calls
    And the gateway cancelled no gRPC stream

  @req:REQ-NET-001 @diagnostics @positive @regression
  Scenario: Golden reference has no cancelled streams
    Sanity check of the oracle itself: the capture accepted as correct must be clean.

    Given the golden reference lock/unlock capture
    When the tester analyses the gRPC traffic in the capture
    Then the gateway cancelled no gRPC stream

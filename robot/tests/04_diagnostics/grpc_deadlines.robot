*** Comments ***
Translated from features/REQ-NET/grpc_deadlines.feature, scenarios tagged @diagnostics (skill from-gherkin-to-robot).
The .feature file is the source of truth: change it first, then translate again.


*** Settings ***
Documentation     Feature: gRPC deadlines on the in-vehicle network
Resource          ../../resources/steps.resource
Suite Setup       Bench Suite Setup
Test Tags         pcap


*** Test Cases ***
No SetDoorLock stream is cancelled by the gateway
    [Tags]    req:REQ-NET-001    diagnostics    positive    regression
    Given the lock/unlock capture of this build
    When the tester analyses the gRPC traffic in the capture
    Then the capture contains SetDoorLock calls
    And the gateway cancelled no gRPC stream

Golden reference has no cancelled streams
    [Documentation]    Sanity check of the oracle itself: the capture accepted as correct must be clean.
    [Tags]    req:REQ-NET-001    diagnostics    positive    regression
    Given the golden reference lock/unlock capture
    When the tester analyses the gRPC traffic in the capture
    Then the gateway cancelled no gRPC stream

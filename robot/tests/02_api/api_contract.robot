*** Comments ***
Translated from features/REQ-API/api_contract.feature, scenarios tagged @api (skill from-gherkin-to-robot).
The .feature file is the source of truth: change it first, then translate again.


*** Settings ***
Documentation     Feature: REST API contract of the backend
Resource          ../../resources/steps.resource
Suite Setup       Bench Suite Setup
Test Setup        the bench is in factory state
Test Tags         rest


*** Test Cases ***
Protected endpoints reject requests without API key
    [Tags]    req:REQ-API-001    api    negative    regression
    [Setup]    NONE
    [Template]    Protected endpoints reject requests without API key (outline)
    # method    endpoint
    GET    /vehicle/status
    GET    /vehicle/commands
    GET    /vehicle/commands/00000000-0000-4000-8000-000000000000
    POST    /vehicle/lock
    POST    /vehicle/unlock
    POST    /climate/start
    POST    /climate/stop
    POST    /charging/start
    POST    /charging/stop

Command endpoint returns the accepted contract and reaches final status
    [Tags]    req:REQ-API-002    req:REQ-API-003    api    positive    regression
    [Setup]    NONE
    [Template]    Command endpoint returns the accepted contract and reaches final status (outline)
    # endpoint
    /vehicle/lock
    /vehicle/unlock
    /climate/start
    /climate/stop
    /charging/start
    /charging/stop

Unknown command id returns 404
    [Tags]    req:REQ-API-004    api    negative    regression
    When the tester requests a "/vehicle/commands/" id that does not exist
    Then the backend answers HTTP 404

Vehicle status contains all mandatory fields
    [Tags]    req:REQ-API-005    api    positive    regression
    When the tester reads the vehicle status from the backend
    Then the status contains the expected "vin"
    And the status contains "climate.active, climate.target_temp_c"
    And the status contains "charging.state, charging.soc_percent, charging.target_soc_percent"
    And the status contains "connectivity.ecu_online, connectivity.last_report_at, connectivity.report_age_s"

Vehicle status is fresh when the vehicle is connected
    [Tags]    req:REQ-API-005    api    positive    regression
    Given the vehicle is connected
    When the tester reads the vehicle status from the backend
    Then the status contains "connectivity.ecu_online" = true
    And the status contains "connectivity.report_age_s" below 10 seconds

OpenAPI document is published
    [Tags]    req:REQ-API-006    api    positive    regression
    When the tester downloads the OpenAPI document
    Then it is an OpenAPI 3 document
    And it documents the paths "/vehicle/lock, /vehicle/unlock, /climate/start, /climate/stop, /charging/start, /charging/stop, /vehicle/status, /vehicle/commands/{request_id}"


*** Keywords ***
Protected endpoints reject requests without API key (outline)
    [Documentation]    Scenario Outline body; one call per row of the Examples table.
    ...    Each row runs the Background first, as an independent Gherkin example would.
    [Arguments]    ${method}    ${endpoint}
    Given the bench is in factory state
    When the tester calls "${method}" "${endpoint}" without an API key
    Then the backend answers HTTP 401

Command endpoint returns the accepted contract and reaches final status (outline)
    [Documentation]    Scenario Outline body; one call per row of the Examples table.
    ...    Each row runs the Background first, as an independent Gherkin example would.
    [Arguments]    ${endpoint}
    Given the bench is in factory state
    When the user sends the "${endpoint}" command
    Then the command answers HTTP 200 within 500ms
    And the body contains the request_id
    And the body contains status = ACCEPTED
    And the body contains the submitted_at in correct format
    And within 5 seconds the command record reaches COMPLETED or FAILED
    And the command record contains a reason

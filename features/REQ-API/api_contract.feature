@rest
Feature: REST API contract of the backend

  Background:
    Given the bench is in factory state

  @req:REQ-API-001 @api @negative @regression
  Scenario Outline: Protected endpoints reject requests without API key
    When the tester calls "<method>" "<endpoint>" without an API key
    Then the backend answers HTTP 401

    Examples:
      | method | endpoint                                                  |
      | GET    | /vehicle/status                                           |
      | GET    | /vehicle/commands                                         |
      | GET    | /vehicle/commands/00000000-0000-4000-8000-000000000000    |
      | POST   | /vehicle/lock                                             |
      | POST   | /vehicle/unlock                                           |
      | POST   | /climate/start                                            |
      | POST   | /climate/stop                                             |
      | POST   | /charging/start                                           |
      | POST   | /charging/stop                                            |

  @req:REQ-API-002 @req:REQ-API-003 @api @positive @regression
  Scenario Outline: Command endpoint returns the accepted contract and reaches final status
    When the user sends the "<endpoint>" command
    Then the command answers HTTP 200 within 500ms
    And the body contains the request_id
    And the body contains status = ACCEPTED
    And the body contains the submitted_at in correct format
    And within 5 seconds the command record reaches COMPLETED or FAILED
    And the command record contains a reason

    Examples:
      | endpoint        |
      | /vehicle/lock   |
      | /vehicle/unlock |
      | /climate/start  |
      | /climate/stop   |
      | /charging/start |
      | /charging/stop  |

  @req:REQ-API-004 @api @negative @regression
  Scenario: Unknown command id returns 404
    When the tester requests a "/vehicle/commands/" id that does not exist
    Then the backend answers HTTP 404

  @req:REQ-API-005 @smoke @positive @regression
  Scenario: Backend reports the expected vehicle
    When the tester requests the "/vehicle/status"
    Then the backend reports the expected vehicle VIN

  @req:REQ-API-005 @api @positive @regression
  Scenario: Vehicle status contains all mandatory fields
    When the tester reads the vehicle status from the backend
    Then the status contains the expected "vin"
    And the status contains "climate.active, climate.target_temp_c"
    And the status contains "charging.state, charging.soc_percent, charging.target_soc_percent"
    And the status contains "connectivity.ecu_online, connectivity.last_report_at, connectivity.report_age_s"

  @req:REQ-API-005 @api @positive @regression
  Scenario: Vehicle status is fresh when the vehicle is connected
    Given the vehicle is connected
    When the tester reads the vehicle status from the backend
    Then the status contains "connectivity.ecu_online" = true
    And the status contains "connectivity.report_age_s" below 10 seconds

  @req:REQ-API-006 @api @positive @regression
  Scenario: OpenAPI document is published
    When the tester downloads the OpenAPI document
    Then it is an OpenAPI 3 document
    And it documents the paths "/vehicle/lock, /vehicle/unlock, /climate/start, /climate/stop, /charging/start, /charging/stop, /vehicle/status, /vehicle/commands/{request_id}"

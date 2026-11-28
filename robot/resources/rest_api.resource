*** Settings ***
Documentation     Interface keywords for the cloud backend REST API (CVB_API_1.8.3, docs/API_REFERENCE.md).
...               These keywords only talk HTTP and return what they get; deciding whether the result is
...               right is the job of the Gherkin ``Then`` steps in ``steps/``.
...
...               Sessions: ``backend`` sends the ``X-API-Key`` header on every request,
...               ``backend_nokey`` sends no key (REQ-API-001).
Library           RequestsLibrary
Library           Collections


*** Keywords ***
Open Backend Session
    [Documentation]    Creates the ``backend`` (with API key) and ``backend_nokey`` sessions on ``${BACKEND_URL}``.
    ${headers}=    Create Dictionary    X-API-Key=${API_KEY}
    Create Session    backend    ${BACKEND_URL}    headers=${headers}
    Create Session    backend_nokey    ${BACKEND_URL}

Backend GET
    [Documentation]    ``GET <path>`` on ``session``; returns the response whatever its status code.
    [Arguments]    ${path}    ${session}=backend
    ${resp}=    GET On Session    ${session}    ${path}    expected_status=any
    RETURN    ${resp}

Backend POST
    [Documentation]    ``POST <path>`` on ``session`` with an optional JSON ``body``; returns the response
    ...    whatever its status code.
    [Arguments]    ${path}    ${body}=${None}    ${session}=backend
    ${resp}=    POST On Session    ${session}    ${path}    json=${body}    expected_status=any
    RETURN    ${resp}

Reset Bench
    [Documentation]    ``POST /bench/reset`` (bench only): clears backend command records and returns the
    ...    vehicle to factory state. Then waits until the backend holds a state report sent by the vehicle
    ...    AFTER the reset (``connectivity.last_report_at`` later than the moment of the reset), so the
    ...    test never reads a status from before the reset. All containers share the host clock
    ...    (docs/LOG_FORMAT.md), so the test time and the backend timestamps are comparable.
    ${reset_at}=    Evaluate    datetime.datetime.now(datetime.timezone.utc)    modules=datetime
    ${resp}=    Backend POST    /bench/reset
    Should Be Equal As Integers    ${resp.status_code}    200    bench reset failed: ${resp.text}
    Wait Until Keyword Succeeds    ${STATE_REPORT_TIMEOUT}    ${POLL_INTERVAL}
    ...    Vehicle State Report Should Be Newer Than    ${reset_at}

Vehicle State Report Should Be Newer Than
    [Documentation]    The backend status comes from a vehicle state report (``source = telematics_report``)
    ...    whose ``connectivity.last_report_at`` is later than ``moment`` (a timezone-aware UTC datetime).
    [Arguments]    ${moment}
    ${status}=    Get Vehicle Status
    Should Be Equal    ${status}[source]    telematics_report    no state report from the vehicle yet
    ${last}=    Evaluate    $status.get('connectivity', {}).get('last_report_at')
    Should Not Be Equal    ${last}    ${None}    status has no connectivity.last_report_at
    ${newer}=    Evaluate    datetime.datetime.fromisoformat($last.replace('Z', '+00:00')) > $moment
    ...    modules=datetime
    Should Be True    ${newer}    last state report ${last} is not newer than ${moment}

Get Vehicle Status
    [Documentation]    Returns the JSON body of ``GET /vehicle/status`` (fails if it is not HTTP 200).
    ${resp}=    Backend GET    /vehicle/status
    Should Be Equal As Integers    ${resp.status_code}    200    GET /vehicle/status: ${resp.text}
    RETURN    ${resp.json()}

Request Id Of Accepted Command
    [Documentation]    Returns the ``request_id`` of a command response; fails unless the command was
    ...    accepted (HTTP 200, ``status = ACCEPTED``).
    [Arguments]    ${resp}
    Should Be Equal As Integers    ${resp.status_code}    200    command not accepted: ${resp.text}
    ${body}=    Set Variable    ${resp.json()}
    Should Be Equal    ${body}[status]    ACCEPTED    command not accepted: ${resp.text}
    RETURN    ${body}[request_id]

Get Command Record
    [Documentation]    Returns the JSON body of ``GET /vehicle/commands/{request_id}`` (fails if not HTTP 200).
    [Arguments]    ${request_id}
    ${resp}=    Backend GET    /vehicle/commands/${request_id}
    Should Be Equal As Integers    ${resp.status_code}    200    GET /vehicle/commands/${request_id}: ${resp.text}
    RETURN    ${resp.json()}

Command Should Be Terminal
    [Documentation]    Fails while the command is still ``ACCEPTED``; returns the record once it is
    ...    ``COMPLETED`` or ``FAILED``.
    [Arguments]    ${request_id}
    ${record}=    Get Command Record    ${request_id}
    Should Be True    $record['status'] in ('COMPLETED', 'FAILED')
    ...    command ${request_id} is still ${record}[status]
    RETURN    ${record}

Wait For Command Terminal State
    [Documentation]    Polls the command record until it leaves ``ACCEPTED`` and returns it; fails after
    ...    ``timeout`` (default: 5 s from REQ-API-003). The final status is logged.
    [Arguments]    ${request_id}    ${timeout}=${COMMAND_TERMINAL_TIMEOUT}
    ${record}=    Wait Until Keyword Succeeds    ${timeout}    ${POLL_INTERVAL}
    ...    Command Should Be Terminal    ${request_id}
    Log    ${record}[command] ${request_id} -> ${record}[status] (reason=${record}[reason])
    RETURN    ${record}

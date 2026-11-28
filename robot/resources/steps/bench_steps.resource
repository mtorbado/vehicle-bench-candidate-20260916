*** Settings ***
Documentation     Gherkin steps about the bench itself and plain reads of the backend.
Resource          ../rest_api.resource
Resource          ../logs.resource


*** Keywords ***
the bench is in factory state
    [Documentation]    Background of every feature. Factory reset through ``POST /bench/reset`` (backend
    ...    records, gateway and Body ECU state), then waits for the first state report after the reset.
    ...    Finally marks the end of the three log files, so the log steps of the test only read the lines
    ...    written by this test (the .dlt files keep growing across tests and restarts).
    Reset Bench
    Mark Log Positions

the tester requests the "${path}"
    [Documentation]    ``GET <path>`` on the backend. Stores the response in ``${LAST_RESPONSE}`` and, when the
    ...    body is JSON, the parsed body in ``${STATUS}`` for the ``Then`` steps.
    ${resp}=    Backend GET    ${path}
    Set Test Variable    ${LAST_RESPONSE}    ${resp}
    ${is_json}=    Evaluate    'json' in $resp.headers.get('content-type', '')
    IF    ${is_json}
        Set Test Variable    ${STATUS}    ${resp.json()}
    ELSE
        Set Test Variable    ${STATUS}    ${None}
    END

the backend reports the expected vehicle VIN
    [Documentation]    The last request (``the tester requests the "/vehicle/status"``) answered HTTP 200 and its
    ...    ``vin`` is the bench vehicle (``EXPECTED_VIN`` in the variable file).
    Should Be Equal As Integers    ${LAST_RESPONSE.status_code}    200
    ...    ${LAST_RESPONSE.request.path_url} -> ${LAST_RESPONSE.status_code} ${LAST_RESPONSE.text}
    Dictionary Should Contain Key    ${STATUS}    vin    no vin in ${LAST_RESPONSE.request.path_url}
    Should Be Equal    ${STATUS}[vin]    ${EXPECTED_VIN}    unexpected vehicle

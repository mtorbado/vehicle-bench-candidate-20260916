*** Settings ***
Documentation     Gherkin steps about the bench itself and plain reads of each interface
...               (backend over REST, gateway over ADB, Body ECU over gRPC).
Resource          ../rest_api.resource
Resource          ../adb.resource
Resource          ../body_ecu.resource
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

the tester connects to the gateway over ADB
    [Documentation]    ``adb connect`` to the gateway (``ADB_SERIAL``) and checks that it answers as an online device.
    ...    Fails here, with the adb message, if the gateway is not reachable (REQ-ADB-001).
    Connect Gateway

the gateway property "${name}" is "${expected}"
    [Documentation]    ``getprop <name>`` on the gateway equals ``expected`` (Android system property, e.g.
    ...    ``ro.product.model``).
    ${value}=    Get Gateway Property    ${name}
    Should Be Equal    ${value}    ${expected}    getprop ${name}

the tester reads the Body ECU state
    [Documentation]    ``GetBodyState`` on the Body ECU over gRPC; stores the result in ``${BODY_STATE}``. Fails here
    ...    if the Body ECU does not answer.
    ${state}=    Get Body State
    Set Test Variable    ${BODY_STATE}    ${state}

the Body ECU state contains "${field}"
    [Documentation]    The state read by ``the tester reads the Body ECU state`` has the field ``field``
    ...    (names as returned by ``Get Body State``, e.g. ``doors_locked``).
    Dictionary Should Contain Key    ${BODY_STATE}    ${field}    Body ECU state has no ${field}: ${BODY_STATE}

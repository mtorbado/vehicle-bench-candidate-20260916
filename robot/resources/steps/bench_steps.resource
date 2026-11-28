*** Settings ***
Documentation     Gherkin steps about the bench itself and plain reads of each interface
...               (backend over REST, gateway over ADB, Body ECU over gRPC).
Resource          ../rest_api.resource
Resource          ../adb.resource
Resource          ../body_ecu.resource
Resource          ../logs.resource
Library           String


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

the status contains the expected "${field}"
    [Documentation]    The status read by ``the tester requests the "/vehicle/status"`` has ``field`` and it equals
    ...    ``EXPECTED_<FIELD>`` of the variable file (``vin`` -> ``EXPECTED_VIN``).
    ${actual}=    Status Field    ${field}
    ${expected}=    Get Variable Value    ${EXPECTED_${field.upper()}}
    Should Not Be Equal    ${expected}    ${None}    no EXPECTED_${field.upper()} in the variable file
    Should Be Equal As Strings    ${actual}    ${expected}    status ${field}

the status contains "${fields:[^"]+}"
    [Documentation]    REQ-API-005: every field of the comma separated list of dotted paths (``climate.active``) is
    ...    present in the status. All fields are checked, and all missing ones are reported together.
    @{paths}=    Split String    ${fields}    ,
    FOR    ${path}    IN    @{paths}
        Run Keyword And Continue On Failure    Status Field    ${path.strip()}
    END

the status contains "${field:[^"]+}" = ${value:true|false}
    [Documentation]    The boolean status field ``field`` has the value ``value``.
    ${actual}=    Status Field    ${field}
    Should Be Equal As Strings    ${actual}    ${value.capitalize()}    status ${field}

the status contains "${field:[^"]+}" below ${limit:\d+} seconds
    [Documentation]    The numeric status field ``field`` (a time in seconds, e.g. ``connectivity.report_age_s``) is
    ...    lower than ``limit`` (REQ-API-005: below 10 s when the vehicle is connected).
    ${actual}=    Status Field    ${field}
    Should Be True    float($actual) < ${limit}    status ${field} = ${actual} s (limit ${limit} s)

the vehicle is connected
    [Documentation]    Precondition checked on the vehicle side, independent of the backend: the gateway telematics
    ...    service is running (``init.svc.telematics``) and its local health endpoint answers ``ok`` (over ADB).
    ${service}=    Get Gateway Property    init.svc.telematics
    Should Be Equal    ${service}    running    gateway telematics service is '${service}'
    ${health}=    Adb Shell    curl -s -m 3 http://127.0.0.1:8081/health
    Should Contain    ${health}    "ok"    gateway telematics health endpoint: ${health}

the tester downloads the OpenAPI document
    [Documentation]    ``GET /openapi.json`` (REQ-API-006); the parsed document is stored in ``${OPENAPI}``.
    ${resp}=    Backend GET    /openapi.json
    Should Be Equal As Integers    ${resp.status_code}    200    GET /openapi.json -> ${resp.status_code}
    Set Test Variable    ${OPENAPI}    ${resp.json()}

it is an OpenAPI 3 document
    [Documentation]    The ``openapi`` field of the document starts with ``3.``.
    Dictionary Should Contain Key    ${OPENAPI}    openapi    not an OpenAPI document
    Should Start With    ${OPENAPI}[openapi]    3.    OpenAPI version ${OPENAPI}[openapi]

it documents the paths "${paths}"
    [Documentation]    Every path of the comma separated list is documented in the OpenAPI ``paths``. All are checked,
    ...    and all missing ones are reported together.
    @{names}=    Split String    ${paths}    ,
    FOR    ${path}    IN    @{names}
        Run Keyword And Continue On Failure
        ...    Dictionary Should Contain Key    ${OPENAPI}[paths]    ${path.strip()}    path ${path.strip()} not documented
    END

Status Field
    [Documentation]    Helper, not a Gherkin step: value of a dotted path (``connectivity.report_age_s``) of the status
    ...    stored in ``${STATUS}``; fails if the field is missing.
    [Arguments]    ${path}
    ${value}=    Set Variable    ${STATUS}
    FOR    ${key}    IN    @{path.split('.')}
        ${is_dict}=    Evaluate    isinstance($value, dict)
        IF    not ${is_dict}    Fail    status field '${path}' not found
        Dictionary Should Contain Key    ${value}    ${key}    status field '${path}' not found
        ${value}=    Set Variable    ${value}[${key}]
    END
    RETURN    ${value}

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

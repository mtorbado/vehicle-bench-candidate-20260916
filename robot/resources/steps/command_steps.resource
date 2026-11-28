*** Settings ***
Documentation     Gherkin steps about remote commands sent to the backend.
...
...               ``When`` steps only SEND and remember: ``${LAST_RESPONSE}`` (HTTP response) and
...               ``${REQUEST_SENT_AT}`` (UTC time just before sending, to find what the vehicle did
...               afterwards). ``Then`` steps decide. This way the same ``When`` serves positive
...               (``the command completes``) and negative (``the backend answers HTTP 422``) scenarios.
Resource          ../rest_api.resource
Resource          ../adb.resource
Library           DateTime


*** Variables ***
@{COMMAND_ENDPOINTS}    /vehicle/lock    /vehicle/unlock    /climate/start    /climate/stop
...                     /charging/start    /charging/stop
# A valid UUID that no command ever had, to ask for a command id that does not exist (REQ-API-004).
${UNKNOWN_REQUEST_ID}    00000000-0000-4000-8000-000000000000


*** Keywords ***
the user sends the "${endpoint}" command
    [Documentation]    ``POST <endpoint>`` for one of the six command endpoints. ``/climate/start`` and
    ...    ``/charging/start`` are sent with the API defaults of the variable file
    ...    (``DEFAULT_CLIMATE_TEMP_C``, ``DEFAULT_CHARGING_TARGET_SOC``); the others have no body.
    List Should Contain Value    ${COMMAND_ENDPOINTS}    ${endpoint}    '${endpoint}' is not a command endpoint
    IF    '${endpoint}' == '/climate/start'
        the user requests climate start at "${DEFAULT_CLIMATE_TEMP_C}" °C
    ELSE IF    '${endpoint}' == '/charging/start'
        the user requests charging start with target "${DEFAULT_CHARGING_TARGET_SOC}" %
    ELSE
        Send And Remember    ${endpoint}
    END

the user requests climate start at "${temperature}" °C
    [Documentation]    ``POST /climate/start {"target_temp_c": <temperature>}``. The value is sent as a number
    ...    exactly as written in the scenario, also when it is out of range (negative scenarios).
    ${body}=    Create Dictionary    target_temp_c=${{float($temperature)}}
    Send And Remember    /climate/start    ${body}

the user requests charging start with target "${soc}" %
    [Documentation]    ``POST /charging/start {"target_soc_percent": <soc>}``, sent as written (also out of range).
    ...    Before sending, stores the state of charge reported by the backend in ``${SOC_BEFORE}``: right
    ...    after a reset the vehicle is idle, so this is the starting point to see the SOC increase.
    ${status}=    Get Vehicle Status
    Set Test Variable    ${SOC_BEFORE}    ${status}[charging][soc_percent]
    ${body}=    Create Dictionary    target_soc_percent=${{int($soc)}}
    Send And Remember    /charging/start    ${body}

the backend answers HTTP ${code:\d+}
    [Documentation]    Status code of the last response (``${LAST_RESPONSE}``).
    Should Be Equal As Integers    ${LAST_RESPONSE.status_code}    ${code}
    ...    ${LAST_RESPONSE.request.method} ${LAST_RESPONSE.request.path_url} -> ${LAST_RESPONSE.status_code} ${LAST_RESPONSE.text}

the command reaches a terminal state
    [Documentation]    The last command was accepted and reached ``COMPLETED`` or ``FAILED`` within 5 s
    ...    (REQ-API-003). Stores ``${LAST_REQUEST_ID}`` and the final record in ``${LAST_RECORD}``.
    ${id}=    Request Id Of Accepted Command    ${LAST_RESPONSE}
    Set Test Variable    ${LAST_REQUEST_ID}    ${id}
    ${record}=    Wait For Command Terminal State    ${id}
    Set Test Variable    ${LAST_RECORD}    ${record}

the command completes
    [Documentation]    Same as ``the command reaches a terminal state``, and the final status is ``COMPLETED``.
    the command reaches a terminal state
    Should Be Equal    ${LAST_RECORD}[status]    COMPLETED
    ...    ${LAST_RECORD}[command] ${LAST_REQUEST_ID} ended ${LAST_RECORD}[status] (reason=${LAST_RECORD}[reason])

no command reaches the vehicle
    [Documentation]    The gateway received no remote command since the last request was sent: its command
    ...    journal (read over ADB) has no entry with ``received_at`` later than ``${REQUEST_SENT_AT}``.
    ...    The backend forwards a command to the gateway before answering the HTTP request
    ...    (docs/ARCHITECTURE.md, 3.1), so by the time this step runs anything forwarded is already there.
    ${sent_epoch}=    Evaluate
    ...    datetime.datetime.fromisoformat($REQUEST_SENT_AT).replace(tzinfo=datetime.timezone.utc).timestamp()
    ...    modules=datetime
    ${journal}=    Read Command Journal
    ${received}=    Evaluate    [e for e in $journal if float(e.get('received_at', 0)) >= ${sent_epoch}]
    ${lines}=    Evaluate    "\\n".join(f"{e.get('command')} req={e.get('request_id')} state={e.get('state')}" for e in $received)
    Should Be Empty    ${received}    the vehicle received ${{len($received)}} command(s) after the request:\n${lines}

the tester calls "${method:GET|POST}" "${endpoint}" without an API key
    [Documentation]    Sends the request on the ``backend_nokey`` session (no ``X-API-Key`` header) and remembers the
    ...    response in ``${LAST_RESPONSE}`` (REQ-API-001). The ``Then`` step decides the expected code.
    ${resp}=    Run Keyword    Backend ${method}    ${endpoint}    session=backend_nokey
    Set Test Variable    ${LAST_RESPONSE}    ${resp}

the tester requests a "${collection}" id that does not exist
    [Documentation]    ``GET <collection><UNKNOWN_REQUEST_ID>``, e.g. ``/vehicle/commands/00000000-…``; the response is
    ...    remembered in ``${LAST_RESPONSE}`` (REQ-API-004).
    ${resp}=    Backend GET    ${collection}${UNKNOWN_REQUEST_ID}
    Set Test Variable    ${LAST_RESPONSE}    ${resp}

the command answers HTTP ${code:\d+} within ${max_ms:\d+}ms
    [Documentation]    REQ-API-002: status code and response time of the last command (``${LAST_RESPONSE}``). The time
    ...    is the one measured by the HTTP client, from sending the request to receiving the response headers.
    Should Be Equal As Integers    ${LAST_RESPONSE.status_code}    ${code}
    ...    ${LAST_RESPONSE.request.method} ${LAST_RESPONSE.request.path_url} -> ${LAST_RESPONSE.status_code} ${LAST_RESPONSE.text}
    ${elapsed_ms}=    Evaluate    round($LAST_RESPONSE.elapsed.total_seconds() * 1000)
    Should Be True    ${elapsed_ms} < ${max_ms}    response took ${elapsed_ms} ms (max ${max_ms} ms)

the body contains the request_id
    [Documentation]    The response body has a ``request_id`` in UUID format; stored in ``${LAST_REQUEST_ID}`` for the
    ...    next steps.
    ${body}=    Set Variable    ${LAST_RESPONSE.json()}
    Dictionary Should Contain Key    ${body}    request_id    no request_id in ${LAST_RESPONSE.text}
    Should Match Regexp    ${body}[request_id]
    ...    ^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$    request_id is not a UUID
    Set Test Variable    ${LAST_REQUEST_ID}    ${body}[request_id]

the body contains status = ${expected}
    [Documentation]    The ``status`` field of the response body equals ``expected`` (e.g. ``ACCEPTED``).
    ${body}=    Set Variable    ${LAST_RESPONSE.json()}
    Dictionary Should Contain Key    ${body}    status    no status in ${LAST_RESPONSE.text}
    Should Be Equal    ${body}[status]    ${expected}

the body contains the submitted_at in correct format
    [Documentation]    REQ-API-002: ``submitted_at`` is ISO 8601 UTC with millisecond precision and ``Z`` suffix,
    ...    e.g. ``2026-09-15T17:20:08.412Z``.
    ${body}=    Set Variable    ${LAST_RESPONSE.json()}
    Dictionary Should Contain Key    ${body}    submitted_at    no submitted_at in ${LAST_RESPONSE.text}
    Should Match Regexp    ${body}[submitted_at]    ^\\d{4}-\\d{2}-\\d{2}T\\d{2}:\\d{2}:\\d{2}\\.\\d{3}Z$
    ...    submitted_at ${body}[submitted_at] is not ISO 8601 UTC with milliseconds

within ${seconds:\d+} seconds the command record reaches COMPLETED or FAILED
    [Documentation]    REQ-API-003: polls ``GET /vehicle/commands/${LAST_REQUEST_ID}`` until it leaves ``ACCEPTED``;
    ...    fails after ``seconds``. Stores the final record in ``${LAST_RECORD}``.
    ${record}=    Wait For Command Terminal State    ${LAST_REQUEST_ID}    timeout=${seconds}s
    Set Test Variable    ${LAST_RECORD}    ${record}

the command record contains a reason
    [Documentation]    REQ-API-003: the final record read by the previous step has a non-empty ``reason``.
    Dictionary Should Contain Key    ${LAST_RECORD}    reason    no reason in ${LAST_RECORD}
    Should Not Be Empty    ${LAST_RECORD}[reason]
    ...    ${LAST_REQUEST_ID} reached ${LAST_RECORD}[status] without a reason

Send And Remember
    [Documentation]    Helper, not a Gherkin step: sends a command and stores ``${LAST_RESPONSE}`` and
    ...    ``${REQUEST_SENT_AT}``.
    [Arguments]    ${endpoint}    ${body}=${None}
    ${sent_at}=    Get Current Date    time_zone=UTC    result_format=%Y-%m-%dT%H:%M:%S.%f
    Set Test Variable    ${REQUEST_SENT_AT}    ${sent_at}
    ${resp}=    Backend POST    ${endpoint}    ${body}
    Set Test Variable    ${LAST_RESPONSE}    ${resp}

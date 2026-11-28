*** Settings ***
Documentation     Gherkin steps about remote commands sent to the backend.
...
...               ``When`` steps only SEND and remember: ``${LAST_RESPONSE}`` (HTTP response) and
...               ``${REQUEST_SENT_AT}`` (UTC time just before sending, to find what the vehicle did
...               afterwards). ``Then`` steps decide. This way the same ``When`` serves positive
...               (``the command completes``) and negative (``the backend answers HTTP 422``) scenarios.
Resource          ../rest_api.resource
Library           DateTime


*** Variables ***
@{COMMAND_ENDPOINTS}    /vehicle/lock    /vehicle/unlock    /climate/start    /climate/stop
...                     /charging/start    /charging/stop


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

Send And Remember
    [Documentation]    Helper, not a Gherkin step: sends a command and stores ``${LAST_RESPONSE}`` and
    ...    ``${REQUEST_SENT_AT}``.
    [Arguments]    ${endpoint}    ${body}=${None}
    ${sent_at}=    Get Current Date    time_zone=UTC    result_format=%Y-%m-%dT%H:%M:%S.%f
    Set Test Variable    ${REQUEST_SENT_AT}    ${sent_at}
    ${resp}=    Backend POST    ${endpoint}    ${body}
    Set Test Variable    ${LAST_RESPONSE}    ${resp}

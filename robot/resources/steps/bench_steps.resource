*** Settings ***
Documentation     Gherkin steps about the bench itself and plain reads of the backend.
Resource          ../rest_api.resource


*** Keywords ***
the bench is in factory state
    [Documentation]    Background of every feature. Factory reset through ``POST /bench/reset`` (backend
    ...    records, gateway and Body ECU state), then waits for the first state report after the reset.
    ...    Log marking (to read only the log lines of this test) is added with the logs resource.
    Reset Bench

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

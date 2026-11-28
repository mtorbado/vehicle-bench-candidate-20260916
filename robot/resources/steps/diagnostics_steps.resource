*** Settings ***
Documentation     Gherkin steps about diagnostics: traceability of a command in the logs of the three nodes and in
...               logcat, errors in the gateway log, forwarding to the Body ECU, heartbeat supervision and gRPC
...               traffic in network captures.
...
...               Log steps read only the lines written since the Background step marked the logs
...               (``the bench is in factory state``), so each test sees only its own lines.
Resource          ../logs.resource
Resource          ../pcap.resource
Resource          ../adb.resource
Resource          command_steps.resource
Library           Collections


*** Variables ***
# Log lines are written a few ms after the event they describe; 2 s covers the slowest of the three writers.
${LOG_FLUSH_TIMEOUT}    2s
# REQ-ECU-002: the gateway forwards a queued command to the Body ECU within 1 s.
${FORWARD_TIMEOUT}    1s


*** Keywords ***
its request id appears in the backend, gateway and Body ECU logs
    [Documentation]    REQ-LOG-001: ``req=${LAST_REQUEST_ID}`` appears in the logs of the three nodes (since the mark).
    ...    All nodes are checked and all missing ones are reported together.
    FOR    ${node}    IN    backend    tcu    body_ecu
        Run Keyword And Continue On Failure    Wait Until Keyword Succeeds    ${LOG_FLUSH_TIMEOUT}    ${POLL_INTERVAL}
        ...    Log Should Have Request    ${node}    ${LAST_REQUEST_ID}
    END

its request id appears in the gateway logcat
    [Documentation]    REQ-LOG-001: the request id appears in the Android log of the gateway, tag ``TelematicsSvc``.
    ${out}=    Get Logcat Lines    TelematicsSvc    ${LAST_REQUEST_ID}
    Should Contain    ${out}    ${LAST_REQUEST_ID}    req ${LAST_REQUEST_ID} not in logcat TelematicsSvc

the user runs the nominal flows "${endpoints}"
    [Documentation]    REQ-LOG-002: sends each command endpoint of the comma separated list and waits for its terminal
    ...    state. A command that does not reach a terminal state is recorded in ``${FLOWS_NOT_TERMINAL}`` but does not stop
    ...    the flows: this step only produces the traffic; the ``Then`` step judges the gateway log.
    @{not_terminal}=    Create List
    @{names}=    Split String    ${endpoints}    ,
    FOR    ${name}    IN    @{names}
        ${endpoint}=    Strip String    ${name}
        the user sends the "${endpoint}" command
        ${id}=    Request Id Of Accepted Command    ${LAST_RESPONSE}
        ${ok}    ${record}=    Run Keyword And Ignore Error    Wait For Command Terminal State    ${id}
        IF    '${ok}' != 'PASS'    Append To List    ${not_terminal}    ${endpoint} req=${id}
    END
    Set Test Variable    ${FLOWS_NOT_TERMINAL}    ${not_terminal}
    IF    ${not_terminal}    Log    commands without terminal state: ${not_terminal}    level=WARN

the gateway log contains no ERROR entries
    [Documentation]    REQ-LOG-002: no ``ERROR`` line in the gateway log (``tcu``) since the mark; all of them are listed.
    ${errors}=    Get Log Records    tcu    level=ERROR
    ${lines}=    Evaluate    "\\n".join(r["raw"] for r in $errors)
    Should Be Empty    ${errors}    ${{len($errors)}} ERROR lines in the gateway log:\n${lines}

the gateway forwards it to the Body ECU in exactly one gRPC call
    [Documentation]    REQ-ECU-002: the gateway log has exactly one outgoing gRPC call (``GRPC … ->``) with
    ...    ``req=${LAST_REQUEST_ID}``. Waits up to 1 s (the forwarding time of the requirement) for it to appear.
    ${ok}    ${calls}=    Run Keyword And Ignore Error    Wait Until Keyword Succeeds    ${FORWARD_TIMEOUT}    ${POLL_INTERVAL}
    ...    Grpc Calls For Request Should Exist    ${LAST_REQUEST_ID}
    ${calls}=    Get Log Records    tcu    ctx=GRPC    contains=->    request_id=${LAST_REQUEST_ID}
    ${n}=    Get Length    ${calls}
    ${lines}=    Evaluate    "\\n".join(r["raw"] for r in $calls) or "none"
    Should Be Equal As Integers    ${n}    1    req ${LAST_REQUEST_ID}: ${n} gRPC calls to the Body ECU:\n${lines}

the gateway heartbeat is observed for "${seconds}" seconds
    [Documentation]    REQ-ECU-001: marks the logs, waits ``seconds`` and collects the heartbeat lines of the gateway
    ...    (``HB``): ``heartbeat ok`` (DEBUG), ``heartbeat latency above threshold`` (WARN), ``heartbeat failed`` (ERROR).
    ...    Stores ``${HB_OK}``, ``${HB_WARN}``, ``${HB_FAILED}`` (lists of records). Nothing is retried: it is a sample.
    Mark Log Positions
    Sleep    ${seconds}s    reason=collect heartbeat samples (one every 2 s)
    ${ok}=    Get Log Records    tcu    ctx=HB    contains=heartbeat ok
    ${warn}=    Get Log Records    tcu    ctx=HB    contains=latency above threshold
    ${failed}=    Get Log Records    tcu    ctx=HB    contains=heartbeat failed
    Set Test Variable    ${HB_OK}    ${ok}
    Set Test Variable    ${HB_WARN}    ${warn}
    Set Test Variable    ${HB_FAILED}    ${failed}
    ${total}=    Evaluate    len($ok) + len($warn) + len($failed)
    Set Test Variable    ${HB_TOTAL}    ${total}
    ${latencies}=    Evaluate    sorted(int(r["fields"]["latency_ms"]) for r in $warn)
    Log    heartbeats=${total} ok=${{len($ok)}} warn=${{len($warn)}} failed=${{len($failed)}} warn latencies (ms)=${latencies}
    ...    level=WARN

at least "${minimum}" heartbeats are observed
    [Documentation]    The sample is big enough to judge the ratio (guards against a gateway that stopped logging).
    Should Be True    ${HB_TOTAL} >= ${minimum}    only ${HB_TOTAL} heartbeats observed, expected at least ${minimum}

at most "${percent}" % of them are latency warnings
    [Documentation]    REQ-ECU-001: latency warnings (above 100 ms) on at most ``percent`` % of the heartbeats observed.
    ${ratio}=    Evaluate    100.0 * len($HB_WARN) / $HB_TOTAL
    Should Be True    ${ratio} <= ${percent}
    ...    ${{len($HB_WARN)}} of ${HB_TOTAL} heartbeats (${ratio}%) above 100 ms, limit ${percent}%

the lock/unlock capture of this build
    [Documentation]    Selects the S01 capture of this build (``BUILD_PCAP_S01``; overridable with your own capture).
    Set Test Variable    ${PCAP}    ${BUILD_PCAP_S01}

the golden reference lock/unlock capture
    [Documentation]    Selects the S01 capture of the golden bench (``REFERENCE_PCAP_S01``).
    Set Test Variable    ${PCAP}    ${REFERENCE_PCAP_S01}

the tester analyses the gRPC traffic in the capture
    [Documentation]    Extracts from ``${PCAP}`` the ``SetDoorLock`` calls (``${GRPC_CALLS}``) and the ``RST_STREAM`` frames
    ...    sent by the gateway (``${GATEWAY_RST}``), one line per frame with frame number and time (needs tshark).
    ${calls}=    Get Grpc Calls    ${PCAP}    SetDoorLock
    ${rst}=    Get Rst Streams Sent By    ${PCAP}    ${GATEWAY_IP}
    Set Test Variable    ${GRPC_CALLS}    ${calls}
    Set Test Variable    ${GATEWAY_RST}    ${rst}
    Log    ${PCAP}: ${{len($calls)}} SetDoorLock calls, ${{len($rst)}} RST_STREAM sent by the gateway

the capture contains SetDoorLock calls
    [Documentation]    Sanity check of the analysis: the capture has at least one ``SetDoorLock`` call.
    Should Not Be Empty    ${GRPC_CALLS}    no SetDoorLock call in ${PCAP}

the gateway cancelled no gRPC stream
    [Documentation]    REQ-NET-001: no ``RST_STREAM`` sent by the gateway in the capture; all of them are listed
    ...    (frame, time, stream, error code).
    ${lines}=    Evaluate    "\\n".join($GATEWAY_RST)
    Should Be Empty    ${GATEWAY_RST}
    ...    ${{len($GATEWAY_RST)}} gRPC streams cancelled by the gateway in ${PCAP} (frame, t, stream, error):\n${lines}

Log Should Have Request
    [Documentation]    Helper, not a Gherkin step: the ``node`` log has at least one line with ``req=<request_id>``.
    [Arguments]    ${node}    ${request_id}
    ${records}=    Get Log Records    ${node}    request_id=${request_id}
    Should Not Be Empty    ${records}    req=${request_id} not in the ${node} log

Grpc Calls For Request Should Exist
    [Documentation]    Helper, not a Gherkin step: at least one outgoing gRPC call with ``req=<request_id>`` in the gateway log.
    [Arguments]    ${request_id}
    ${calls}=    Get Log Records    tcu    ctx=GRPC    contains=->    request_id=${request_id}
    Should Not Be Empty    ${calls}

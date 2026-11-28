*** Settings ***
Documentation     Interface keywords for network captures (PCAP) with ``tshark`` (docs/NETWORK_TRACES.md).
...               These keywords only extract fields from a capture file and return them; deciding whether the
...               traffic is right is the job of the Gherkin ``Then`` steps in ``steps/``.
...
...               gRPC runs over HTTP/2 without TLS on TCP 50051, which Wireshark does not recognise on its own:
...               every call decodes that port as HTTP/2 (``-d tcp.port==50051,http2``), as the doc says.
...               ``tshark`` must be on the PATH: it is in the toolbox container and must be installed in CI;
...               it is not needed by suites that do not read captures.
Library           Process
Library           String


*** Keywords ***
Run Tshark
    [Documentation]    Runs ``tshark`` on ``pcap`` with the display filter ``display_filter`` and returns one line per
    ...    matching frame, with the requested ``fields`` separated by tabs (``-T fields -e <field> ...``).
    ...    Fails if the file does not exist or tshark exits with an error.
    [Arguments]    ${pcap}    ${display_filter}    @{fields}
    File Should Exist For Tshark    ${pcap}
    @{field_args}=    Evaluate    [arg for field in $fields for arg in ('-e', field)]
    ${result}=    Run Process    tshark    -r    ${pcap}    -d    tcp.port\=\=${GRPC_PORT},http2
    ...    -Y    ${display_filter}    -T    fields    @{field_args}    timeout=${TSHARK_TIMEOUT}
    Should Be Equal As Integers    ${result.rc}    0    tshark failed on ${pcap}: ${result.stderr}
    @{lines}=    Split To Lines    ${result.stdout}
    RETURN    ${lines}

Get Grpc Calls
    [Documentation]    gRPC requests to ``method`` (e.g. ``SetDoorLock``) in the capture: one line per request with
    ...    frame number, relative time (s), source IP and HTTP/2 stream id.
    [Arguments]    ${pcap}    ${method}
    ${lines}=    Run Tshark    ${pcap}    http2.headers.path contains "${method}"
    ...    frame.number    frame.time_relative    ip.src    http2.streamid
    RETURN    ${lines}

Get Rst Streams Sent By
    [Documentation]    HTTP/2 ``RST_STREAM`` frames (``http2.type == 3``: a stream cancelled before it finished) sent
    ...    by ``ip`` (e.g. the gateway, ``${GATEWAY_IP}``): one line per frame with frame number, relative time (s),
    ...    stream id and error code.
    [Arguments]    ${pcap}    ${ip}
    ${lines}=    Run Tshark    ${pcap}    http2.type == 3 && ip.src == ${ip}
    ...    frame.number    frame.time_relative    http2.streamid    http2.rst_stream.error
    RETURN    ${lines}

File Should Exist For Tshark
    [Documentation]    Clear failure when a capture is missing (tshark's own message is less obvious).
    [Arguments]    ${pcap}
    ${exists}=    Evaluate    os.path.isfile($pcap)    modules=os
    Should Be True    ${exists}    capture not found: ${pcap}

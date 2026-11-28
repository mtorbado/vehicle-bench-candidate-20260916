*** Settings ***
Documentation     Interface keywords for the Body ECU (BCM-4) over gRPC: the physical truth of doors, HVAC and
...               charging (docs/API_REFERENCE.md, "Body ECU gRPC"). Read only: tests change the vehicle through
...               the cloud API.
...
...               The gRPC client is the Python library ``BodyEcuLibrary.py`` (Robot Framework has no standard
...               gRPC library). It provides ``Get Body State``, which returns a flat dictionary with
...               temperatures already converted from the raw signal to degC.
Library           ../libraries/BodyEcuLibrary.py    ${BODY_ECU_ADDR}    ${PROTO_PATH}    ${GRPC_TIMEOUT_S}


*** Keywords ***
Body Ecu Field Should Be
    [Documentation]    Fails unless ``field`` of ``Get Body State`` equals ``expected`` (numbers compared as
    ...    numbers, so ``22`` equals ``22.0``; everything else as text, case-insensitive).
    [Arguments]    ${field}    ${expected}
    ${state}=    Get Body State
    ${same}=    Values Match    ${state}[${field}]    ${expected}
    Should Be True    ${same}    Body ECU ${field} = ${state}[${field}], expected ${expected}

Values Match
    [Documentation]    True if ``a`` and ``b`` are the same value: numerically when both are numbers
    ...    (``28`` = ``28.0``), otherwise as case-insensitive text (``True`` = ``true``, ``IDLE`` = ``idle``).
    [Arguments]    ${a}    ${b}
    ${same}=    Evaluate
    ...    (lambda x, y: float(x) == float(y) if all(str(v).replace('.', '', 1).lstrip('-').isdigit() for v in (x, y)) else str(x).lower() == str(y).lower())($a, $b)
    RETURN    ${same}

*** Settings ***
Documentation     Gherkin steps about the vehicle state seen by the three nodes at the same time:
...               the backend (``/vehicle/status``, REST), the gateway VHAL mirror (``props.json``, ADB) and the
...               Body ECU (``GetBodyState``, gRPC, the physical truth).
...
...               "reported by the backend, the gateway and the Body ECU within N s" means: within N seconds there
...               is one moment in which the three nodes show the expected value. If it never happens, the failure
...               message shows what each node said in the last attempt.
Resource          ../rest_api.resource
Resource          ../adb.resource
Resource          ../body_ecu.resource
Resource          command_steps.resource


*** Variables ***
# How each observable value is called on each node: backend status path | VHAL property | Body ECU field.
&{DOORS}           backend=doors.locked             vhal=DOOR_LOCK               ecu=doors_locked
&{CLIMATE_ON}      backend=climate.active           vhal=HVAC_POWER_ON           ecu=climate_active
&{SET_POINT}       backend=climate.target_temp_c    vhal=HVAC_TEMPERATURE_SET    ecu=target_temp_c
&{CHARGING}        backend=charging.state           vhal=EV_CHARGE_STATE         ecu=charging_state
# Booleans: the VHAL mirror uses 1/0 (Android vehicle properties), backend and Body ECU use true/false.
&{BOOL_VHAL}       True=1    False=0
&{LOCKED}          locked=True    unlocked=False
&{ACTIVE}          active=True    inactive=False
# REQ-CLI-001: the Body ECU confirms a climate start within 10 s.
${CLIMATE_CONFIRM_TIMEOUT}    10s
# REQ-CHG-001 / REQ-LCK-001: the Body ECU confirms charging start or a door change within 10 s.
${ECU_CONFIRM_TIMEOUT}    10s
# REQ-LCK-003: door actuation takes up to 1 s. After a FAILED door command we wait 1.5 s before reading the physical
# door state, so a late actuation is seen ("executed but reported FAILED" vs "not executed").
${DOOR_SETTLE_TIME}    1.5s
# Time given to a side effect to show up on the Body ECU before comparing its state (REQ-LCK-004): door actuation
# takes up to 1 s (REQ-LCK-003), 2 s covers it with margin.
${SIDE_EFFECT_WAIT}    2s


*** Keywords ***
the doors are reported as ${state:locked|unlocked} by the backend, the gateway and the Body ECU within ${seconds:\d+}s
    [Documentation]    REQ-LCK-001/002: ``doors.locked`` (backend), ``DOOR_LOCK`` (VHAL) and ``doors_locked`` (Body ECU).
    ${value}=    Set Variable    ${LOCKED}[${state}]
    All Nodes Should Report Within    ${seconds}    ${DOORS}    ${value}    ${BOOL_VHAL}[${value}]    ${value}

climate is reported ${state:active|inactive} by the backend, the gateway and the Body ECU within ${seconds:\d+}s
    [Documentation]    REQ-CLI-001/003: ``climate.active`` (backend), ``HVAC_POWER_ON`` (VHAL), ``climate_active`` (Body ECU).
    ${value}=    Set Variable    ${ACTIVE}[${state}]
    All Nodes Should Report Within    ${seconds}    ${CLIMATE_ON}    ${value}    ${BOOL_VHAL}[${value}]    ${value}

the set point is "${temperature}" °C on the backend, the gateway and the Body ECU within ${seconds:\d+}s
    [Documentation]    REQ-CLI-001/004, REQ-ADB-002: ``climate.target_temp_c`` (backend), ``HVAC_TEMPERATURE_SET``
    ...    (VHAL) and the Body ECU set point (raw signal converted to degC), compared as numbers.
    All Nodes Should Report Within    ${seconds}    ${SET_POINT}    ${temperature}    ${temperature}    ${temperature}

charging is reported "${state}" by the backend, the gateway and the Body ECU within ${seconds:\d+}s
    [Documentation]    REQ-CHG-001/002: ``charging.state`` (backend), ``EV_CHARGE_STATE`` (VHAL), ``charging_state``
    ...    (Body ECU). The three use the same names: IDLE, CHARGING, COMPLETE, FAULT.
    All Nodes Should Report Within    ${seconds}    ${CHARGING}    ${state}    ${state}    ${state}

the backend shows the same set point as the Body ECU within ${seconds:\d+}s
    [Documentation]    REQ-CLI-004: within ``seconds`` there is one attempt in which ``climate.target_temp_c`` of
    ...    ``/vehicle/status`` equals the Body ECU set point (raw signal converted to degC). It does not assume
    ...    which value the vehicle applied: it only checks that the backend shows the vehicle's value.
    Wait Until Keyword Succeeds    ${seconds}s    ${POLL_INTERVAL}    Backend Set Point Should Equal Body Ecu

Backend Set Point Should Equal Body Ecu
    [Documentation]    Helper, not a Gherkin step: one attempt of the step above.
    ${status}=    Get Vehicle Status
    ${ecu}=    Get Body State
    ${same}=    Values Match    ${status}[climate][target_temp_c]    ${ecu}[target_temp_c]
    Should Be True    ${same}
    ...    backend climate.target_temp_c=${status}[climate][target_temp_c], Body ECU target_temp_c=${ecu}[target_temp_c] (raw ${ecu}[target_temp_raw])

climate pre-conditioning is running at "${temperature}" °C
    [Documentation]    Precondition: starts climate at ``temperature`` through the API, the command completes and the
    ...    Body ECU confirms ``climate_active`` within 10 s (REQ-CLI-001). Stores the Body ECU state at that
    ...    moment in ``${BODY_BEFORE}``, so later steps can check what changed.
    the user requests climate start at "${temperature}" °C
    the command completes
    Wait Until Keyword Succeeds    ${CLIMATE_CONFIRM_TIMEOUT}    ${POLL_INTERVAL}
    ...    Body Ecu Field Should Be    climate_active    True
    ${state}=    Get Body State
    Set Test Variable    ${BODY_BEFORE}    ${state}

the doors are ${state:locked|unlocked}
    [Documentation]    Precondition: sends ``/vehicle/lock`` or ``/vehicle/unlock``, waits for the command to reach a
    ...    terminal state and for the Body ECU to report the doors in ``state`` (10 s). The physical state is what
    ...    matters here, so a command reported FAILED but executed by the Body ECU still satisfies it.
    ${endpoint}=    Set Variable If    '${state}' == 'locked'    /vehicle/lock    /vehicle/unlock
    the user sends the "${endpoint}" command
    the command reaches a terminal state
    Wait Until Keyword Succeeds    ${ECU_CONFIRM_TIMEOUT}    ${POLL_INTERVAL}
    ...    Body Ecu Field Should Be    doors_locked    ${LOCKED}[${state}]

charging is running with target "${soc}" %
    [Documentation]    Precondition: charging start with ``soc`` through the API, the command completes and the Body ECU
    ...    reports ``CHARGING`` within 10 s (REQ-CHG-001).
    the user requests charging start with target "${soc}" %
    the command completes
    Wait Until Keyword Succeeds    ${ECU_CONFIRM_TIMEOUT}    ${POLL_INTERVAL}
    ...    Body Ecu Field Should Be    charging_state    CHARGING

the backend reports a charging target of "${soc}" %
    [Documentation]    REQ-CHG-001: ``charging.target_soc_percent`` of ``/vehicle/status`` echoes the requested target,
    ...    within one state report convergence (10 s).
    Wait Until Keyword Succeeds    ${STATE_REPORT_TIMEOUT}    ${POLL_INTERVAL}
    ...    Backend Status Should Be    charging.target_soc_percent    ${soc}

within ${seconds:\d+} seconds the state of charge has increased by at least 1 %
    [Documentation]    REQ-CHG-001: ``charging.soc_percent`` of ``/vehicle/status`` reaches at least ``${SOC_BEFORE}`` + 1
    ...    within ``seconds``. ``${SOC_BEFORE}`` is the SOC read just before the charging start request.
    Wait Until Keyword Succeeds    ${seconds}s    ${POLL_INTERVAL}    Backend Soc Should Be At Least    ${{int($SOC_BEFORE) + 1}}

within ${seconds:\d+} seconds the Body ECU reports charging "${state}"
    [Documentation]    REQ-CHG-004: polls ``charging_state`` of the Body ECU until it equals ``state``.
    Wait Until Keyword Succeeds    ${seconds}s    ${POLL_INTERVAL}    Body Ecu Field Should Be    charging_state    ${state}

within ${seconds:\d+} seconds the backend reports charging "${state}"
    [Documentation]    REQ-CHG-004: polls ``charging.state`` of ``/vehicle/status`` until it equals ``state``.
    Wait Until Keyword Succeeds    ${seconds}s    ${POLL_INTERVAL}    Backend Status Should Be    charging.state    ${state}

the user runs "${cycles}" lock/unlock cycles
    [Documentation]    REQ-LCK-003, measured (never retried): runs every cycle (unlock, then lock), whatever happens.
    ...    For each command not ``COMPLETED`` (FAILED, or no terminal state in 5 s) it waits ``DOOR_SETTLE_TIME`` and
    ...    records the request, status, reason and the physical door state of the Body ECU, to tell "not executed"
    ...    from "executed but reported FAILED". Stores ``${FAILED_COMMANDS}`` (list of lines) and ``${TOTAL_COMMANDS}``.
    @{failed}=    Create List
    FOR    ${cycle}    IN RANGE    1    ${{int($cycles) + 1}}
        FOR    ${endpoint}    ${expected_locked}    IN    /vehicle/unlock    False    /vehicle/lock    True
            the user sends the "${endpoint}" command
            ${id}=    Request Id Of Accepted Command    ${LAST_RESPONSE}
            ${ok}    ${record}=    Run Keyword And Ignore Error    Wait For Command Terminal State    ${id}
            IF    '${ok}' == 'PASS'
                ${status}=    Set Variable    ${record}[status]
                ${reason}=    Set Variable    ${record}[reason]
            ELSE
                ${status}=    Set Variable    NOT_TERMINAL
                ${reason}=    Set Variable    still ACCEPTED after ${COMMAND_TERMINAL_TIMEOUT}
            END
            IF    '${status}' != 'COMPLETED'
                Sleep    ${DOOR_SETTLE_TIME}    reason=let the actuator finish before reading the physical door state
                ${ecu}=    Get Body State
                ${executed}=    Evaluate    $ecu['doors_locked'] == ($expected_locked == 'True')
                Append To List    ${failed}
                ...    cycle ${cycle} ${endpoint} req=${id} status=${status} reason=${reason} body_ecu_doors_locked=${ecu}[doors_locked] executed_anyway=${executed}
            END
        END
    END
    Set Test Variable    ${FAILED_COMMANDS}    ${failed}
    Set Test Variable    ${TOTAL_COMMANDS}    ${{int($cycles) * 2}}

the failed commands are listed with the Body ECU door state
    [Documentation]    Logs (as WARN, visible in the report) how many of the commands of the cycles were not
    ...    ``COMPLETED`` and, for each, the request id, status, reason and what the doors physically did.
    ${n}=    Get Length    ${FAILED_COMMANDS}
    ${lines}=    Evaluate    "\\n".join($FAILED_COMMANDS) or "none"
    Log    ${n} of ${TOTAL_COMMANDS} lock/unlock commands not COMPLETED:\n${lines}    level=WARN

no lock/unlock command has FAILED
    [Documentation]    REQ-LCK-003: 0 of the commands of the cycles ended other than ``COMPLETED``.
    ${n}=    Get Length    ${FAILED_COMMANDS}
    Should Be Equal As Integers    ${n}    0    ${n} of ${TOTAL_COMMANDS} lock/unlock commands not COMPLETED

the Body ECU climate and charging state are unchanged
    [Documentation]    REQ-LCK-004: after ``SIDE_EFFECT_WAIT`` the Body ECU climate and charging fields equal the snapshot
    ...    ``${BODY_BEFORE}`` taken by ``climate pre-conditioning is running at``. All fields are compared and all
    ...    differences are reported together.
    Sleep    ${SIDE_EFFECT_WAIT}    reason=let any side effect of the door commands reach the Body ECU state
    ${after}=    Get Body State
    FOR    ${field}    IN    climate_active    target_temp_c    charging_state    target_soc_percent
        Run Keyword And Continue On Failure    Should Be Equal As Strings    ${after}[${field}]    ${BODY_BEFORE}[${field}]
        ...    ${field} changed by lock/unlock: before ${BODY_BEFORE}[${field}], after ${after}[${field}]
    END

Backend Status Should Be
    [Documentation]    Helper, not a Gherkin step: one field (dotted path) of ``/vehicle/status`` equals ``expected``.
    [Arguments]    ${path}    ${expected}
    ${status}=    Get Vehicle Status
    ${actual}=    Evaluate    functools.reduce(lambda d, k: d[k], $path.split('.'), $status)    modules=functools
    ${same}=    Values Match    ${actual}    ${expected}
    Should Be True    ${same}    backend ${path} = ${actual}, expected ${expected}

Backend Soc Should Be At Least
    [Documentation]    Helper, not a Gherkin step: ``charging.soc_percent`` of ``/vehicle/status`` is at least ``minimum``.
    [Arguments]    ${minimum}
    ${status}=    Get Vehicle Status
    Should Be True    ${status}[charging][soc_percent] >= ${minimum}
    ...    backend SOC ${status}[charging][soc_percent] %, expected at least ${minimum} % (SOC before ${SOC_BEFORE} %)

All Nodes Should Report Within
    [Documentation]    Helper, not a Gherkin step: polls the three nodes until, in the same attempt, the backend shows
    ...    ``backend_value``, the VHAL mirror ``vhal_value`` and the Body ECU ``ecu_value`` for the names in
    ...    ``names`` (a dictionary with keys ``backend``, ``vhal``, ``ecu``). Fails after ``seconds``.
    [Arguments]    ${seconds}    ${names}    ${backend_value}    ${vhal_value}    ${ecu_value}
    Wait Until Keyword Succeeds    ${seconds}s    ${POLL_INTERVAL}
    ...    All Nodes Should Report    ${names}    ${backend_value}    ${vhal_value}    ${ecu_value}

All Nodes Should Report
    [Documentation]    Helper, not a Gherkin step: one attempt of ``All Nodes Should Report Within``. Reads the three
    ...    nodes and fails with what each one said if any of them differs.
    [Arguments]    ${names}    ${backend_value}    ${vhal_value}    ${ecu_value}
    ${status}=    Get Vehicle Status
    ${backend}=    Evaluate    functools.reduce(lambda d, k: d[k], $names['backend'].split('.'), $status)
    ...    modules=functools
    ${vhal_props}=    Read Vhal Properties
    ${vhal}=    Set Variable    ${vhal_props}[${names}[vhal]]
    ${ecu_state}=    Get Body State
    ${ecu}=    Set Variable    ${ecu_state}[${names}[ecu]]
    ${ok_backend}=    Values Match    ${backend}    ${backend_value}
    ${ok_vhal}=    Values Match    ${vhal}    ${vhal_value}
    ${ok_ecu}=    Values Match    ${ecu}    ${ecu_value}
    Should Be True    ${ok_backend} and ${ok_vhal} and ${ok_ecu}
    ...    nodes disagree: backend ${names}[backend]=${backend} (expected ${backend_value}), VHAL ${names}[vhal]=${vhal} (expected ${vhal_value}), Body ECU ${names}[ecu]=${ecu} (expected ${ecu_value})

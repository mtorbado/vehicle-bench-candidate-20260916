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

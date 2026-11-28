*** Settings ***
Documentation     Interface keywords for the gateway ECU (TCU-GW-2) over ADB (docs/ADB_GUIDE.md).
...               These keywords only read from the gateway and return what they get; deciding whether the
...               result is right is the job of the Gherkin ``Then`` steps in ``steps/``.
...
...               The connection is opened lazily, the first time a keyword needs it, so suites that only use
...               REST still run on a machine without ``adb``.
...               The gateway shell does not forward exit codes to the adb client (docs/ADB_GUIDE.md, "Notes"),
...               so ``Adb Shell`` prints ``$?`` after the command and checks it itself.
Library           Process
Library           String
Library           Collections


*** Variables ***
${GATEWAY_CONNECTED}    ${False}


*** Keywords ***
Connect Gateway
    [Documentation]    ``adb connect ${ADB_SERIAL}`` and checks that the device answers in ``device`` state.
    ...    Does nothing if this suite is already connected.
    IF    ${GATEWAY_CONNECTED}    RETURN
    ${result}=    Run Process    adb    connect    ${ADB_SERIAL}    timeout=${ADB_COMMAND_TIMEOUT}
    Should Be Equal As Integers    ${result.rc}    0    adb connect failed: ${result.stdout} ${result.stderr}
    ${state}=    Run Process    adb    -s    ${ADB_SERIAL}    get-state    timeout=${ADB_COMMAND_TIMEOUT}
    Should Be Equal    ${state.stdout.strip()}    device
    ...    gateway ${ADB_SERIAL} is not online: ${result.stdout} ${state.stdout} ${state.stderr}
    Set Suite Variable    ${GATEWAY_CONNECTED}    ${True}

Adb Shell
    [Documentation]    Runs ``command`` in the gateway shell and returns its output (without trailing newlines).
    ...    Fails if adb itself fails or if the command exits with a non-zero code.
    [Arguments]    ${command}
    Connect Gateway
    # "\=" keeps the "=" literal: Run Process would read "...__rc=$?" as a named option and reject it.
    ${result}=    Run Process    adb    -s    ${ADB_SERIAL}    shell    ${command}; echo __rc\=$?
    ...    timeout=${ADB_COMMAND_TIMEOUT}
    Should Be Equal As Integers    ${result.rc}    0    adb shell failed: ${result.stderr}
    ${output}    ${rc}=    Split String From Right    ${result.stdout.rstrip()}    __rc\=    1
    Should Be Equal As Integers    ${rc}    0    '${command}' exited with ${rc}: ${output}
    RETURN    ${output.rstrip()}

Get Gateway Property
    [Documentation]    Returns ``getprop <name>`` (Android system property), e.g. ``ro.product.model``.
    [Arguments]    ${name}
    ${value}=    Adb Shell    getprop ${name}
    RETURN    ${value.strip()}

Read Vhal Properties
    [Documentation]    Returns the gateway VHAL mirror (``/data/vendor/vhal/props.json``) as a dictionary:
    ...    what the head unit shows (``DOOR_LOCK``, ``HVAC_POWER_ON``, ``HVAC_TEMPERATURE_SET``, ``EV_CHARGE_STATE``...).
    ${raw}=    Adb Shell    cat /data/vendor/vhal/props.json
    ${props}=    Evaluate    json.loads($raw)    modules=json
    RETURN    ${props}

Read Command Journal
    [Documentation]    Returns the most recent remote commands the gateway received (the last ``JOURNAL_TAIL_LINES``
    ...    lines of ``/data/misc/telematics/command_journal.jsonl``) as a list of dictionaries, oldest first.
    ...    One command can appear several times (received, then finished); ``received_at`` is a Unix time
    ...    in seconds on the shared host clock. Empty list if the file does not exist yet.
    ...    Only the tail is read: the journal is append-only and keeps growing until ``docker compose down``, and on this
    ...    gateway a large output through ``Adb Shell`` hangs until ``ADB_COMMAND_TIMEOUT`` (measured: ``cat`` of the
    ...    641-line, 110 KB journal failed after 20 s, ``tail -n 200`` answered in 0.1 s).
    ${raw}=    Adb Shell    tail -n ${JOURNAL_TAIL_LINES} /data/misc/telematics/command_journal.jsonl 2>/dev/null || true
    ${entries}=    Evaluate    [json.loads(line) for line in $raw.splitlines() if line.strip().startswith('{')]
    ...    modules=json
    RETURN    ${entries}

Get Logcat
    [Documentation]    Returns the Android log buffer (``logcat -d``) filtered with ``filterspec``,
    ...    e.g. ``TelematicsSvc:I *:S`` (only the telematics service, level Info and above).
    [Arguments]    ${filterspec}=${EMPTY}
    ${out}=    Adb Shell    logcat -d ${filterspec}
    RETURN    ${out}

Get Logcat Lines
    [Documentation]    Returns the lines of the Android log buffer (``logcat -d``) with tag ``tag`` that contain ``text``,
    ...    filtered on the gateway with ``grep -F`` (empty if none). Prefer it to ``Get Logcat`` with a filterspec: on
    ...    this gateway ``logcat -d <filterspec>`` through ``Adb Shell`` hangs until ``ADB_COMMAND_TIMEOUT`` (20 s),
    ...    while ``logcat -d | grep`` answers in about 0.1 s (measured in the toolbox).
    [Arguments]    ${tag}    ${text}
    ${out}=    Adb Shell    logcat -d | grep -F '${tag}' | grep -F '${text}' || true
    RETURN    ${out}

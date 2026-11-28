*** Settings ***
Documentation     Interface keywords for the DLT-like logs of the three nodes (docs/LOG_FORMAT.md):
...               ``tcu`` (gateway), ``body_ecu`` and ``backend``, in ``${TRACES_DIR}/logs/*.dlt``.
...
...               The parser is the Python library ``DltLogLibrary.py``. It provides:
...               - ``Mark Log Positions``: remember where each file ends now (done in the Background step);
...               - ``Get Log Records    <node>    level= ctx= contains= request_id=``: lines written since the mark;
...               - ``Get Request Trace    <request_id>``: lines of the three nodes for one request, in time order;
...               - ``Wait Until Log Contains    <node>    <text>    timeout=``.
...               Deciding whether the lines are right is the job of the Gherkin ``Then`` steps in ``steps/``.
Library           ../libraries/DltLogLibrary.py    ${TRACES_DIR}

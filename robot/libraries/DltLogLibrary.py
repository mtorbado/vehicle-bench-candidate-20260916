"""Robot Framework library to read the DLT-like text logs of the bench (docs/LOG_FORMAT.md).

The three nodes write one line per event to ``<TRACES_DIR>/logs/{tcu,body_ecu,backend}.dlt``:

    <timestamp_utc> <uptime_s> <ECU> <APP> <CTX> <LEVEL> <counter> <payload>
    2026-09-15T17:20:08.412101Z 000079.592 TCU1 TCU  GRPC ERROR 0x0097 SetDoorLock failed req=42f8e7ab-... detail=...

The files are append-only across restarts, so a test first calls ``Mark Log Positions`` and later reads only what
was written after the mark. The payload is a message followed by ``key=value`` tokens; ``req=<request_id>`` carries
the backend request id through the three nodes.

Note: docs/LOG_FORMAT.md says ``detail=`` is always the last token, but real lines also have tokens after it
(``result=OK detail=actuated elapsed_ms=394``), so a value runs until the next `` key=`` token.
"""
import os
import re
import time

from robot.api.deco import keyword, library

LOG_FILES = {"tcu": "tcu.dlt", "body_ecu": "body_ecu.dlt", "backend": "backend.dlt"}
LINE_RE = re.compile(
    r"^(?P<ts>\S+)\s+(?P<uptime>\S+)\s+(?P<ecu>\S+)\s+(?P<app>\S+)\s+(?P<ctx>\S+)\s+"
    r"(?P<level>FATAL|ERROR|WARN|INFO|DEBUG|VERBOSE)\s+(?P<counter>0x[0-9A-Fa-f]{4})\s?(?P<payload>.*)$")
TOKEN_RE = re.compile(r"(?:^|\s)([A-Za-z_][\w.]*)=")


def parse_payload(payload: str):
    """Splits a payload into (message, {key: value}). A value runs until the next ' key=' token."""
    matches = list(TOKEN_RE.finditer(payload))
    if not matches:
        return payload.strip(), {}
    message = payload[:matches[0].start()].strip()
    fields = {}
    for i, m in enumerate(matches):
        end = matches[i + 1].start() if i + 1 < len(matches) else len(payload)
        fields[m.group(1)] = payload[m.end():end].strip()
    return message, fields


def parse_line(line: str):
    """Returns a record (dict) for a DLT line, or None for a line that does not follow the format."""
    m = LINE_RE.match(line.rstrip("\n"))
    if not m:
        return None
    rec = m.groupdict()
    rec["message"], rec["fields"] = parse_payload(rec.pop("payload"))
    rec["raw"] = line.rstrip("\n")
    return rec


@library(scope="GLOBAL")
class DltLogLibrary:
    """Reads the bench logs. Argument: the traces folder (the logs are in its ``logs/`` subfolder)."""

    def __init__(self, traces_dir: str = "traces"):
        self._dir = os.path.join(traces_dir, "logs")
        self._marks = {node: 0 for node in LOG_FILES}

    def _path(self, node: str) -> str:
        if node not in LOG_FILES:
            raise ValueError(f"unknown log '{node}', expected one of {', '.join(LOG_FILES)}")
        return os.path.join(self._dir, LOG_FILES[node])

    @keyword("Mark Log Positions")
    def mark_log_positions(self):
        """Remembers the current end of the three log files; later reads only return lines written after it."""
        for node in LOG_FILES:
            path = self._path(node)
            self._marks[node] = os.path.getsize(path) if os.path.exists(path) else 0

    @keyword("Get Log Records")
    def get_log_records(self, node: str, level: str = None, ctx: str = None, contains: str = None,
                        request_id: str = None) -> list:
        """Records of ``node`` (``tcu``, ``body_ecu`` or ``backend``) written since the last mark, oldest first.

        Optional filters: ``level`` (e.g. ``ERROR``), ``ctx`` (e.g. ``GRPC``), ``contains`` (text anywhere in the line)
        and ``request_id`` (value of the ``req=`` token). Each record is a dictionary with ``ts``, ``ecu``, ``app``,
        ``ctx``, ``level``, ``counter``, ``message``, ``fields`` (the ``key=value`` tokens) and ``raw`` (the line).
        """
        path = self._path(node)
        if not os.path.exists(path):
            raise AssertionError(f"log file not found: {path}")
        start = self._marks[node]
        if os.path.getsize(path) < start:      # file truncated or replaced since the mark
            start = 0
        with open(path, "r", encoding="utf-8", errors="replace") as fh:
            fh.seek(start)
            records = [r for r in map(parse_line, fh) if r]
        if level:
            records = [r for r in records if r["level"] == level.upper()]
        if ctx:
            records = [r for r in records if r["ctx"] == ctx]
        if contains:
            records = [r for r in records if contains in r["raw"]]
        if request_id:
            records = [r for r in records if r["fields"].get("req") == request_id]
        return records

    @keyword("Get Request Trace")
    def get_request_trace(self, request_id: str) -> list:
        """All records of the three nodes with ``req=<request_id>`` since the last mark, in time order."""
        records = []
        for node in LOG_FILES:
            records += self.get_log_records(node, request_id=request_id)
        return sorted(records, key=lambda r: r["ts"])

    @keyword("Wait Until Log Contains")
    def wait_until_log_contains(self, node: str, text: str, timeout: float = 10.0, request_id: str = None) -> list:
        """Polls the ``node`` log (since the mark) until a line containing ``text`` appears and returns the
        matching records; fails after ``timeout`` seconds. Log lines are flushed a few ms after the event."""
        deadline = time.monotonic() + float(timeout)
        while True:
            found = self.get_log_records(node, contains=text, request_id=request_id)
            if found:
                return found
            if time.monotonic() > deadline:
                raise AssertionError(f"'{text}' not found in the {node} log within {timeout} s")
            time.sleep(0.5)

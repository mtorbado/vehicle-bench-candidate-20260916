#!/usr/bin/env python3
"""Update the Reproducibility field and the run history of every RCA from Robot Framework runs.

Usage (from the repository root):
    python3 -I .claude/skills/record-rca/scripts/update_rca_reproducibility.py results/output.xml [more output.xml ...]
    python3 -I ... --rca-dir docs/rca --dry-run results/output.xml

How an RCA is linked to tests: its header table has a row

    | Detected by | `02_api/climate.robot` › `Climate set point outside the allowed range is rejected` |

(several tests separated by "<br>"). For every such test found in an output.xml the script appends one row to the
RCA run history (between the markers below) and recomputes the Reproducibility row of the header table:

    <!-- run-history:start -->
    | Run (runner clock) | Where | Test | Result | Failed rows |
    |---|---|---|---|---|
    <!-- run-history:end -->

A run is identified by the `generated` timestamp of output.xml, so feeding the same file twice adds nothing.
Only the Python standard library is used.
"""
import argparse
import pathlib
import re
import sys
import xml.etree.ElementTree as ET

DETECTED_RE = re.compile(r"^\|\s*Detected by\s*\|(.*)\|\s*$", re.MULTILINE)
TEST_REF_RE = re.compile(r"`([^`]+\.robot)`\s*›\s*`([^`]+)`")
REPRO_RE = re.compile(r"^\|\s*Reproducibility\s*\|.*\|\s*$", re.MULTILINE)
START, END = "<!-- run-history:start -->", "<!-- run-history:end -->"
HEADER = "| Run (runner clock) | Where | Test | Result | Failed rows |\n|---|---|---|---|---|"
WHERE = None  # set from --where; default: "toolbox" if the suites ran from /work, else "host"


def runs_in(output_xml: pathlib.Path):
    """Yields (run_id, where, suite_path, test_name, status, failed_rows, total_rows) for every test."""
    root = ET.parse(output_xml).getroot()
    run_id = root.get("generated", "")[:19]
    for suite in root.iter("suite"):
        source = suite.get("source") or ""
        if not source.endswith(".robot"):
            continue
        where = WHERE or ("toolbox" if source.startswith("/work/") else "host")
        rel = source.split("robot/tests/")[-1]
        for test in suite.findall("test"):
            status = test.find("status").get("status")
            # Scenario Outline tests (from-gherkin-to-robot): one "<title> (outline)" keyword per Examples row.
            rows = [kw for kw in test.findall("kw") if (kw.get("name") or "").endswith("(outline)")]
            failed = sum(1 for kw in rows if kw.find("status").get("status") == "FAIL") if rows else None
            yield run_id, where, rel, test.get("name"), status, failed, (len(rows) if rows else None)


def history_rows(text: str):
    if START not in text:
        return []
    block = text.split(START, 1)[1].split(END, 1)[0]
    return [line for line in block.splitlines() if line.startswith("| ") and not line.startswith("| Run")]


def reproducibility(rows):
    """One run counts once (several linked tests can run in the same run): FAIL if any of them failed."""
    runs = {}
    for r in rows:
        cells = r.split("|")
        run_id, result = cells[1].strip(), cells[4].strip()
        runs[run_id] = "FAIL" if result == "FAIL" or runs.get(run_id) == "FAIL" else result
    if not runs:
        return "not run yet"
    n, fails = len(runs), sum(1 for v in runs.values() if v == "FAIL")
    kind = "always" if fails == n else ("not reproduced" if fails == 0 else "intermittent")
    last = max(runs)
    return f"{kind}: failed in {fails} of {n} runs (last run {last}: {runs[last]})"


def update(rca: pathlib.Path, runs, dry_run: bool) -> int:
    text = rca.read_text(encoding="utf-8")
    m = DETECTED_RE.search(text)
    if not m:
        return 0
    wanted = {(suite, name) for suite, name in TEST_REF_RE.findall(m.group(1))}
    rows = history_rows(text)
    known = {(r.split("|")[1].strip(), r.split("|")[3].strip()) for r in rows}
    added = []
    for run_id, where, suite, name, status, failed, total in runs:
        if (suite, name) not in wanted:
            continue
        test_cell = f"`{suite}` › {name}"
        if (run_id, test_cell) in known:
            continue
        rows_cell = f"{failed} of {total}" if total else "-"
        added.append(f"| {run_id} | {where} | {test_cell} | {status} | {rows_cell} |")
        known.add((run_id, test_cell))
    rows = sorted(rows + added, key=lambda r: r.split("|")[1].strip())
    current = REPRO_RE.search(text)
    if not added and current and current.group(0) == f"| Reproducibility | {reproducibility(rows)} |":
        return 0
    block = f"{START}\n{HEADER}\n" + "\n".join(rows) + f"\n{END}"
    if START in text:
        text = text.split(START, 1)[0] + block + text.split(END, 1)[1]
    else:
        text = text.rstrip("\n") + "\n\n## 9. Run history\n\nAppended by `update_rca_reproducibility.py` " \
               "(skill `record-rca`); do not edit by hand.\n\n" + block + "\n"
    text = REPRO_RE.sub(f"| Reproducibility | {reproducibility(rows)} |", text, count=1)
    if not dry_run:
        rca.write_text(text, encoding="utf-8")
    print(f"{rca}: +{len(added)} run(s) -> {reproducibility(rows)}")
    return len(added)


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("outputs", nargs="+", type=pathlib.Path, help="Robot output.xml file(s)")
    ap.add_argument("--rca-dir", type=pathlib.Path, default=pathlib.Path("docs/rca"))
    ap.add_argument("--dry-run", action="store_true", help="print what would change, write nothing")
    ap.add_argument("--where", help="where the run happened (e.g. ci); default: toolbox if run from /work, else host")
    args = ap.parse_args()
    global WHERE
    WHERE = args.where
    runs = [r for out in args.outputs for r in runs_in(out)]
    total = sum(update(rca, runs, args.dry_run) for rca in sorted(args.rca_dir.glob("RCA-*.md")))
    if total == 0:
        print("no RCA updated (no new run of a test listed in 'Detected by')")
    return 0


if __name__ == "__main__":
    sys.exit(main())

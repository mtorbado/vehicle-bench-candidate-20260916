"""Traceability matrix of docs/TEST_STRATEGY.md §5: requirement -> test cases, with result and RCA.

    .venv/bin/python -I docs/scripts/traceability_matrix.py results/output.xml > /tmp/matrix.md

Sources, so that the matrix always matches the repository:
- requirements: the REQ-xxx rows of docs/REQUIREMENTS.md;
- test cases: the `req:` tags of robot/tests (parsed with Robot Framework, nothing is run);
- result: the status of each test in the given output.xml (the reference run);
- "Requirement met?": "no" if an RCA lists the requirement in its "Requirement(s) violated" row, else "yes";
- RCA: the RCAs whose "Detected by" row lists the test, on every row. So a red test always shows the RCA that makes it
  red, also when that RCA is about another requirement checked by the same test (e.g. REQ-API-002 red because of the
  /charging/stop row of RCA-004, while REQ-API-002 itself is met).
"""
import collections
import pathlib
import re
import sys
import xml.etree.ElementTree as ET

from robot.api import TestSuiteBuilder

ROOT = pathlib.Path(__file__).resolve().parents[2]
REF_RE = re.compile(r"`([^`]+\.robot)`\s*›\s*`([^`]+)`")


def requirements():
    text = (ROOT / "docs/REQUIREMENTS.md").read_text()
    return [l.split("|")[1].strip() for l in text.splitlines() if re.match(r"\| REQ-", l)]


def tests_by_requirement():
    by = collections.defaultdict(list)
    base = (ROOT / "robot/tests").resolve()

    def walk(suite):
        for t in suite.tests:
            rel = pathlib.Path(t.source).resolve().relative_to(base).as_posix()
            for tag in t.tags:
                if tag.startswith("req:"):
                    by[tag[4:]].append((rel, t.name))
        for child in suite.suites:
            walk(child)

    walk(TestSuiteBuilder().build(str(ROOT / "robot/tests")))
    return by


def rcas():
    """(violated requirements, detected-by tests) per RCA id."""
    out = {}
    for f in sorted((ROOT / "docs/rca").glob("RCA-*.md")):
        text = f.read_text()
        violated = re.search(r"^\| Requirement\(s\) violated \|([^\n]*)\|", text, re.M).group(1)
        detected = re.search(r"^\| Detected by \|([^\n]*)\|", text, re.M)
        out[f.name[:7]] = (set(re.findall(r"REQ-[A-Z]+-\d+", violated)),
                           set(REF_RE.findall(detected.group(1))) if detected else set())
    return out


def results(output_xml):
    if not output_xml:
        return {}
    return {t.get("name"): t.find("status").get("status") for t in ET.parse(output_xml).iter("test")}


def main():
    res = results(sys.argv[1] if len(sys.argv) > 1 else None)
    by, rca = tests_by_requirement(), rcas()
    print("| Requirement | Test case (suite › test) | Result | Requirement met? | RCA |")
    print("|---|---|---|---|---|")
    for req in requirements():
        violated_by = sorted(r for r, (viol, _) in rca.items() if req in viol)
        met = "no" if violated_by else "yes"
        tests = by.get(req, [])
        if not tests:
            print(f"| {req} | **not covered** | - | - | - |")
            continue
        for i, (suite, name) in enumerate(tests):
            detected = sorted(r for r, (_, refs) in rca.items() if (suite, name) in refs)
            print(f"| {req if i == 0 else ''} | `{suite}` › {name} | {res.get(name, 'not run')} | {met} | "
                  f"{', '.join(detected) or '-'} |")


if __name__ == "__main__":
    main()

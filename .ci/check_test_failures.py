#!/usr/bin/env python3
"""Decide whether a failed test run is fine: usage: check_test_failures.py LOG.

Passes only when every test file that failed ran to its end, and all of its
failing tests are listed in known_test_failures.txt. Crashes, timeouts and
anything the log doesn't explain count as new failures.
"""
import os
import pathlib
import re
import sys

KNOWN = pathlib.Path(__file__).with_name("known_test_failures.txt")


def check(log, known):
    """Return (problems, known failures seen)."""
    log = re.sub(r"\x1b\[[0-9;]*[A-Za-z]", "", log).replace("\r", "\n")
    head, found, tail = log.partition("Summary of Failures:")
    if not found:
        return ["The tests stopped before the end."], set()
    problems, seen, listed = [], set(), {}
    # Each test file ends with a list of its failures, without the time they took.
    for m in re.finditer(r"^\[ +(?:FAILED|ERROR) +\] (\S+_spec\.lua):\d+: (.*?)( \([\d.]+ ms\))?\s*$", head, re.M):
        if not m[3]:
            listed.setdefault(m[1], set()).add(f"{m[1]}: {m[2]}")
    rows = re.findall(r"^\s*\d+/\d+ \S+:(\w+) / (\S+)\s+([A-Z]\S*)\s+(.*)$", tail, re.M)
    if not rows:
        problems.append("No failed test file in the summary.")
    for suite, name, status, detail in rows:
        failures = listed.pop(f"spec/{suite}/unit/{name}_spec.lua", set())
        if status != "FAIL" or not detail.rstrip().endswith("exit status 1") or not failures:
            problems.append(f"{suite} / {name}: {status} {' '.join(detail.split())}")
        problems += sorted(failures - known)
        seen |= failures & known
    for failures in listed.values():
        problems += sorted(failures)
    counted = sum(int(n) for n in re.findall(r"^(?:Fail|Timeout|Unexpected Pass):\s+(\d+)", tail, re.M))
    if counted != len(rows):
        problems.append(f"{counted} test files failed, but {len(rows)} are in the summary.")
    return problems, seen


def main():
    known = {l for l in KNOWN.read_text(encoding="utf-8").splitlines() if l and l[0] != "#"}
    with open(sys.argv[1], encoding="utf-8", errors="replace") as f:
        problems, seen = check(f.read(), known)
    out = []
    if problems:
        out += ["## New test failures", ""] + [f"- {p}" for p in problems] + [""]
    out += [f"## Known test failures ({len(seen)})", ""] + [f"- {p}" for p in sorted(seen)]
    gone = sorted(known - seen)
    if gone:
        out += ["", "## Known failures that didn't fail this time", ""] + [f"- {p}" for p in gone]
    text = "\n".join(out) + "\n"
    print(text)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as f:
            f.write(text)
    sys.exit(1 if problems else 0)


if __name__ == "__main__":
    main()

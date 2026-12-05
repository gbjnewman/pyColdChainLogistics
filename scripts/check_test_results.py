#!/usr/bin/env python3
"""Require fresh, complete Factorio Test reports and publish their results."""
import json
import os
from pathlib import Path

SUITES = (
    ("Space Age", "factorio-test-data-dir", 30),
    ("Base game", "factorio-test-no-space-age-data-dir", 4),
    ("Standalone PyIndustry", "factorio-test-pyindustry-data-dir", 4),
)


def validate(report, minimum):
    if not isinstance(report, dict):
        raise ValueError("Invalid test report")
    tests, summary = report.get("tests"), report.get("summary")
    if not isinstance(tests, list) or not isinstance(summary, dict):
        raise ValueError("Missing test results or final run summary")
    if any(not isinstance(test, dict) or not isinstance(test.get("path"), str)
           or not test["path"] for test in tests):
        raise ValueError("Invalid individual test result")
    problems = []
    if report.get("modName") != "pyColdChainLogistics":
        problems.append("Wrong mod under test")
    if summary.get("status") != "passed":
        problems.append(f"Run status: {summary.get('status')}")
    if len(tests) < minimum:
        problems.append(f"Only {len(tests)} tests reported; expected at least {minimum}")
    if len({test["path"] for test in tests}) != len(tests):
        problems.append("Duplicate test paths")
    for key in ("passed", "ran"):
        if type(summary.get(key)) is not int or summary[key] != len(tests):
            problems.append(f"Inconsistent {key} count: {summary.get(key)}")
    for key in ("failed", "skipped", "todo", "describeBlockErrors"):
        if type(summary.get(key)) is not int or summary[key] != 0:
            problems.append(f"{key}: {summary.get(key)} (expected zero)")
    for test in tests:
        if test.get("result") != "passed":
            problems.append(f"{test.get('result')}: {test['path']}")
    return problems


def main():
    lines = ["## Factorio test results"]
    failed = False
    for label, directory, minimum in SUITES:
        lines += ["", f"### {label}", ""]
        try:
            report = json.loads((Path(directory) / "test-results.json").read_text(encoding="utf-8"))
            problems = validate(report, minimum)
            tests = report["tests"]
            lines.append(f"**{'FAIL' if problems else 'PASS'}** — "
                         f"{sum(t.get('result') == 'passed' for t in tests)}/{len(tests)} passed.")
            lines += ["", "| Result | Test |", "| --- | --- |"]
            for test in tests:
                name = test["path"].replace("|", "\\|").replace("\n", " ")
                lines.append(f"| {test.get('result', 'missing')} | {name} |")
        except (OSError, ValueError) as error:
            problems = [str(error)]
        for problem in problems:
            failed = True
            print(f"FAIL {label}: {problem}")
            lines.append(f"- **FAIL:** {problem}")
        if not problems:
            print(f"PASS {label}: {len(tests)} completed tests")
    if "GITHUB_STEP_SUMMARY" in os.environ:
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a", encoding="utf-8") as summary:
            summary.write("\n".join(lines) + "\n")
    return int(failed)


if __name__ == "__main__":
    raise SystemExit(main())

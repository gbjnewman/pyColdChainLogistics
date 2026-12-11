#!/usr/bin/env python3
"""Require fresh, complete Factorio Test reports and publish their results."""
import json
import os
from pathlib import Path

MANIFEST = Path(__file__).with_name("expected_test_paths.json")
SUITES = (
    ("Space Age", "factorio-test-data-dir"),
    ("Base game", "factorio-test-no-space-age-data-dir"),
    ("Standalone PyIndustry", "factorio-test-pyindustry-data-dir"),
    ("Transport Drones", "factorio-test-transport-drones-data-dir"),
)


def load_manifest(path=MANIFEST):
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict) or set(data) != {directory for _, directory in SUITES}:
        raise ValueError("Manifest must name exactly the configured test suites")
    for directory, names in data.items():
        if (not isinstance(names, list) or not names
                or any(not isinstance(name, str) or not name.strip() for name in names)
                or len(names) != len(set(names))):
            raise ValueError(f"Invalid expected test paths for {directory}")
    return {directory: set(names) for directory, names in data.items()}


def validate(report, expected):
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
    actual = {test["path"] for test in tests}
    for path in sorted(expected - actual):
        problems.append(f"Missing expected test: {path}")
    for path in sorted(actual - expected):
        problems.append(f"Unexpected test: {path}")
    if len(actual) != len(tests):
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
    try:
        manifest = load_manifest()
    except (OSError, ValueError) as error:
        print(f"FAIL test manifest: {error}")
        return 1
    for label, directory in SUITES:
        lines += ["", f"### {label}", ""]
        try:
            report = json.loads((Path(directory) / "test-results.json").read_text(encoding="utf-8"))
            problems = validate(report, manifest[directory])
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

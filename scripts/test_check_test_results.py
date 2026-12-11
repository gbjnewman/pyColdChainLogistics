"""Failure cases that must never produce a green CI result."""
from copy import deepcopy
import json
from pathlib import Path
import tempfile
import unittest

from check_test_results import load_manifest, validate

EXPECTED = {"first", "second"}


def report():
    return {
        "modName": "pyColdChainLogistics",
        "summary": {"status": "passed", "ran": 2, "passed": 2, "failed": 0,
                    "skipped": 0, "todo": 0, "describeBlockErrors": 0},
        "tests": [{"path": "first", "result": "passed"},
                  {"path": "second", "result": "passed"}],
    }


class TestResults(unittest.TestCase):
    def test_complete_report_passes(self):
        self.assertEqual(validate(report(), EXPECTED), [])

    def test_missing_final_summary_is_rejected(self):
        data = report()
        del data["summary"]
        with self.assertRaises(ValueError):
            validate(data, EXPECTED)

    def test_incomplete_or_wrong_suite_is_rejected(self):
        self.assertTrue(validate(report(), EXPECTED | {"third"}))
        data = report()
        data["modName"] = "other"
        self.assertTrue(validate(data, EXPECTED))

    def test_renamed_test_with_unchanged_count_is_rejected(self):
        data = report()
        data["tests"][1]["path"] = "replacement"
        self.assertEqual(validate(data, EXPECTED), [
            "Missing expected test: second", "Unexpected test: replacement",
        ])

    def test_extra_passing_test_is_rejected(self):
        data = report()
        data["tests"].append({"path": "third", "result": "passed"})
        data["summary"]["ran"] = data["summary"]["passed"] = 3
        self.assertEqual(validate(data, EXPECTED), ["Unexpected test: third"])

    def test_missing_test_with_consistent_summary_is_rejected(self):
        data = report()
        data["tests"].pop()
        data["summary"]["ran"] = data["summary"]["passed"] = 1
        self.assertEqual(validate(data, EXPECTED), ["Missing expected test: second"])

    def test_order_is_irrelevant(self):
        data = report()
        data["tests"].reverse()
        self.assertEqual(validate(data, EXPECTED), [])

    def test_manifest_rejects_invalid_configuration_and_paths(self):
        good = {key: sorted(names) for key, names in load_manifest().items()}
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / "manifest.json"
            for bad in ({}, {**good, "extra": ["test"]},
                        {**good, "factorio-test-data-dir": []},
                        {**good, "factorio-test-data-dir": ["x", "x"]},
                        {**good, "factorio-test-data-dir": [""]},
                        {**good, "factorio-test-data-dir": [1]}):
                with self.subTest(bad=bad):
                    path.write_text(json.dumps(bad), encoding="utf-8")
                    with self.assertRaises(ValueError):
                        load_manifest(path)
            path.write_text(json.dumps(good), encoding="utf-8")
            self.assertEqual(load_manifest(path), load_manifest())

    def test_each_nonpassing_result_is_rejected(self):
        for result in ("failed", "error", "skipped", "todo", None):
            with self.subTest(result=result):
                data = report()
                data["tests"][0]["result"] = result
                self.assertTrue(validate(data, EXPECTED))

    def test_summary_cannot_hide_failure_or_cancellation(self):
        for key, value in (("status", "cancelled"), ("status", "failed"),
                           ("passed", 1), ("ran", 1), ("skipped", 1), ("todo", 1),
                           ("failed", 1), ("describeBlockErrors", 1)):
            with self.subTest(key=key, value=value):
                data = report()
                data["summary"][key] = value
                self.assertTrue(validate(data, EXPECTED))

    def test_empty_and_duplicate_tests_are_rejected(self):
        data = report()
        data["tests"] = []
        self.assertTrue(validate(data, EXPECTED))
        data = report()
        data["tests"][1] = deepcopy(data["tests"][0])
        self.assertTrue(validate(data, EXPECTED))


if __name__ == "__main__":
    unittest.main()

"""Failure cases that must never produce a green CI result."""
from copy import deepcopy
import unittest

from check_test_results import validate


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
        self.assertEqual(validate(report(), 2), [])

    def test_missing_final_summary_is_rejected(self):
        data = report()
        del data["summary"]
        with self.assertRaises(ValueError):
            validate(data, 2)

    def test_incomplete_or_wrong_suite_is_rejected(self):
        self.assertTrue(validate(report(), 3))
        data = report()
        data["modName"] = "other"
        self.assertTrue(validate(data, 2))

    def test_each_nonpassing_result_is_rejected(self):
        for result in ("failed", "error", "skipped", "todo", None):
            with self.subTest(result=result):
                data = report()
                data["tests"][0]["result"] = result
                self.assertTrue(validate(data, 2))

    def test_summary_cannot_hide_failure_or_cancellation(self):
        for key, value in (("status", "cancelled"), ("status", "failed"),
                           ("passed", 1), ("ran", 1), ("skipped", 1), ("todo", 1),
                           ("failed", 1), ("describeBlockErrors", 1)):
            with self.subTest(key=key, value=value):
                data = report()
                data["summary"][key] = value
                self.assertTrue(validate(data, 2))

    def test_empty_and_duplicate_tests_are_rejected(self):
        data = report()
        data["tests"] = []
        self.assertTrue(validate(data, 2))
        data = report()
        data["tests"][1] = deepcopy(data["tests"][0])
        self.assertTrue(validate(data, 2))


if __name__ == "__main__":
    unittest.main()

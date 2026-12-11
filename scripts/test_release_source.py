"""Release source and CI gate tests using disposable Git repositories."""
from copy import deepcopy
import hashlib
import io
import json
from pathlib import Path
import tempfile
import unittest
from unittest.mock import patch
import zipfile

import release


class ReleaseSourceTests(unittest.TestCase):
    def setUp(self):
        self.work = tempfile.TemporaryDirectory()
        self.addCleanup(self.work.cleanup)
        self.root = Path(self.work.name)
        self.output = self.root / "build" / "release"
        self.git("init", "-q")
        self.git("config", "user.name", "Release fixture")
        self.git("config", "user.email", "fixture@example.invalid")
        self.git("config", "core.autocrlf", "false")
        for name in release.ROOT_FILES:
            (self.root / name).write_bytes(b"fixture\n")
        (self.root / "info.json").write_text(json.dumps({"name": "pyColdChainLogistics", "version": "1.0.0"}), encoding="utf-8")
        (self.root / "changelog.txt").write_text("---\nVersion: 1.0.0\nDate: 2026-12-11\n  Changes:\n    - Fixture\n", encoding="utf-8")
        (self.root / ".gitignore").write_text("build/\n", encoding="utf-8")
        (self.root / ".gitattributes").write_text("data.lua text eol=crlf\n", encoding="utf-8")
        (self.root / "data.lua").write_bytes(b"fixture\r\n")
        self.git("add", "--all")
        self.git("commit", "-qm", "Fixture")
        self.commit = self.git("rev-parse", "HEAD").decode("ascii").strip()

    def git(self, *args):
        return release.git(self.root, *args)

    def prepare(self):
        return release.prepare(root=self.root, output=self.output, ref=self.commit)

    def test_clean_checkout_packages_committed_bytes_and_records_checksum(self):
        # The clean working-tree copy differs from the blob due to CRLF conversion.
        self.assertEqual((self.root / "data.lua").read_bytes(), b"fixture\r\n")
        self.assertEqual(self.git("status", "--porcelain"), b"")
        self.output.mkdir(parents=True)
        (self.output / "ignored.txt").write_text("generated", encoding="utf-8")
        with patch.object(release, "verify_ci") as verify:
            archive = self.prepare()
            verify.assert_called_once_with(self.commit)
        with zipfile.ZipFile(archive) as bundle:
            self.assertEqual(bundle.read("pyColdChainLogistics_1.0.0/data.lua"), b"fixture\n")
            self.assertEqual(len(bundle.namelist()), len(release.ROOT_FILES))
        checksum = hashlib.sha256(archive.read_bytes()).hexdigest()
        self.assertEqual((self.output / "release-source.txt").read_text(encoding="utf-8"),
                         f"Source commit: {self.commit}\nSHA-256: {checksum}  {archive.name}\n")

    def test_unstaged_change_rejected_before_ci(self):
        (self.root / "data.lua").write_bytes(b"changed\n")
        self.assert_dirty_rejected()

    def test_staged_change_rejected_before_ci(self):
        (self.root / "data.lua").write_bytes(b"changed\n")
        self.git("add", "data.lua")
        self.assert_dirty_rejected()

    def test_untracked_file_rejected_before_ci(self):
        (self.root / "new-file.txt").write_bytes(b"untracked")
        self.assert_dirty_rejected()

    def assert_dirty_rejected(self):
        with patch.object(release, "verify_ci") as verify:
            with self.assertRaisesRegex(ValueError, "clean checkout"):
                self.prepare()
            verify.assert_not_called()
        self.assertFalse(self.output.exists())

    def test_wrong_ref_is_rejected(self):
        self.git("commit", "--allow-empty", "-qm", "Different commit")
        with patch.object(release, "verify_ci") as verify:
            with self.assertRaisesRegex(ValueError, "match the checked-out HEAD"):
                self.prepare()
            verify.assert_not_called()

    def test_ci_failure_prevents_archive(self):
        with patch.object(release, "verify_ci", side_effect=ValueError("CI pending")):
            with self.assertRaisesRegex(ValueError, "CI pending"):
                self.prepare()
        self.assertFalse(self.output.exists())

    def test_recheck_after_ci(self):
        def mutate(_commit):
            (self.root / "new-file.txt").write_bytes(b"untracked")
        with patch.object(release, "verify_ci", side_effect=mutate):
            with self.assertRaisesRegex(ValueError, "clean checkout"):
                self.prepare()
        self.assertFalse(self.output.exists())

    def test_nonregular_runtime_blob_rejected(self):
        oid = self.git("rev-parse", "HEAD:data.lua").decode("ascii").strip()
        self.git("update-index", "--add", "--cacheinfo", f"120000,{oid},script/link.lua")
        self.git("commit", "-qm", "Nonregular runtime entry")
        commit = self.git("rev-parse", "HEAD").decode("ascii").strip()
        with self.assertRaisesRegex(ValueError, "Non-regular committed runtime file"):
            release.committed_files(self.root, commit)


class ReleaseChecksTests(unittest.TestCase):
    commit = "a" * 40

    def report(self):
        checks = [{"name": name, "app": {"id": 15368}, "head_sha": self.commit,
                   "status": "completed", "conclusion": "success"}
                  for name in sorted(release.REQUIRED_CHECKS)]
        return {"total_count": len(checks), "check_runs": checks}

    def test_all_required_checks_pass(self):
        release.validate_checks(self.report(), self.commit)

    def test_missing_duplicate_and_incomplete_checks_fail(self):
        for mode in ("missing", "duplicate", "incomplete"):
            with self.subTest(mode=mode):
                report = self.report()
                if mode == "missing":
                    report["check_runs"].pop()
                    report["total_count"] -= 1
                elif mode == "duplicate":
                    report["check_runs"].append(deepcopy(report["check_runs"][0]))
                    report["total_count"] += 1
                else:
                    report["total_count"] += 1
                with self.assertRaises(ValueError):
                    release.validate_checks(report, self.commit)

    def test_non_success_wrong_sha_and_wrong_app_fail(self):
        for changes in ({"status": "in_progress", "conclusion": None},
                        {"conclusion": "failure"}, {"conclusion": "skipped"},
                        {"conclusion": "neutral"}, {"conclusion": "cancelled"},
                        {"head_sha": "b" * 40}, {"app": {"id": 1}}):
            with self.subTest(changes=changes):
                report = self.report()
                report["check_runs"][0].update(changes)
                with self.assertRaises(ValueError):
                    release.validate_checks(report, self.commit)

    def test_verify_ci_queries_exact_commit(self):
        with patch.object(release, "urlopen", return_value=io.BytesIO(json.dumps(self.report()).encode())) as fetch:
            release.verify_ci(self.commit)
            request = fetch.call_args.args[0]
            self.assertEqual(request.full_url,
                             f"https://api.github.com/repos/{release.REPOSITORY}/commits/{self.commit}/check-runs?filter=latest&per_page=100")

    def test_network_failure_propagates(self):
        with patch.object(release, "urlopen", side_effect=OSError("network unavailable")):
            with self.assertRaisesRegex(OSError, "network unavailable"):
                release.verify_ci(self.commit)


if __name__ == "__main__":
    unittest.main()

"""Test local release packaging, metadata and thermal translations."""

import hashlib
import json
from pathlib import Path
import re
import tempfile
import unittest
from unittest.mock import Mock
import zipfile

import release


class ReleaseTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.work = tempfile.TemporaryDirectory()
        cls.output = Path(cls.work.name)
        cls.commit = release.source_commit(release.ROOT, "HEAD")
        cls.files = release.committed_files(release.ROOT, cls.commit)
        cls.info = json.loads(release.git(release.ROOT, "cat-file", "blob", cls.files["info.json"]))
        cls.version = cls.info["version"]
        cls.name = cls.info["name"]
        cls.changelog = release.git(release.ROOT, "cat-file", "blob", cls.files["changelog.txt"]).decode("utf-8")
        # Exercise real packaging on this commit without requiring its own
        # not-yet-finished CI job to have succeeded.
        cls.archive = release._build_archive(release.ROOT, cls.output, cls.version, cls.commit)

    @classmethod
    def tearDownClass(cls):
        cls.work.cleanup()

    def test_archive_contents_and_reproducibility(self):
        folder = f"{self.name}_{self.version}/"
        with zipfile.ZipFile(self.archive) as bundle:
            self.assertIsNone(bundle.testzip())
            paths = [member.removeprefix(folder) for member in bundle.namelist()]
            self.assertTrue(all(member.startswith(folder) for member in bundle.namelist()))
            self.assertTrue(release.ROOT_FILES.issubset(paths))
            self.assertIn("tests/preservation.lua", paths)
            self.assertFalse(any(p.startswith("test-fixtures/")
                                 or (p.startswith("tests/") and p.endswith("/info.json"))
                                 for p in paths))
            self.assertTrue(all(p in release.ROOT_FILES or p.split("/")[0] in release.RUNTIME_DIRS
                                for p in paths))
            self.assertEqual(paths, sorted(self.files))
            for member, path in zip(bundle.namelist(), paths):
                self.assertEqual(bundle.read(member),
                                 release.git(release.ROOT, "cat-file", "blob", self.files[path]))

        before = self.archive.read_bytes()
        release._build_archive(release.ROOT, self.output, self.version, self.commit)
        self.assertEqual(self.archive.read_bytes(), before)
        self.assertTrue((self.output / "release-notes.md").read_text(encoding="utf-8").strip())

    def test_version_must_match_metadata(self):
        with self.assertRaisesRegex(ValueError, "does not match info.json"):
            release.release_info(self.info, self.changelog, "999.999.999")

    def test_changelog_must_match_metadata(self):
        with self.assertRaisesRegex(ValueError, "newest changelog"):
            release.release_info(self.info, self.changelog.replace(
                f"Version: {self.version}", "Version: 999.999.999", 1))

    def test_required_thermal_files_and_locale_placeholders(self):
        folder = f"{self.name}_{self.version}/"
        required = {
            "shared/thermal.lua", "script/thermal-state.lua",
            "script/thermal-unlocks.lua", "script/legacy-recipe-access.lua",
            "prototypes/thermal.lua", "graphics/icons/cooling-unit.png",
            *(f"graphics/icons/thermal-mk{i}.png" for i in range(1, 5)),
        }
        with zipfile.ZipFile(self.archive) as bundle:
            self.assertTrue({folder + name for name in required} <= set(bundle.namelist()))

            def cold_strings(path):
                contents = bundle.read(folder + path).decode("utf-8")
                section = contents.split("[cold-chain]", 1)[1].split("\n[", 1)[0]
                lines = [line.split("=", 1) for line in section.splitlines()
                         if line.strip() and not line.startswith(";")]
                self.assertEqual(len(lines), len({key for key, _ in lines}), path)
                return {key: sorted(re.findall(r"__\d+__", value)) for key, value in lines}

            english = cold_strings("locale/en/base.cfg")
            required_keys = {
                "refrigerated-variant", "freezing-variant", "refrigeration", "freezing",
                "cooling-unit", "cooling-unit-description", "refrigeration-description",
                "freezing-description", "freezing-warehouse", "freezing-unlock",
                "temperature", "heating-required", "conditional-unlock", "conditional-recipe",
                "loader-description",
            }
            self.assertTrue(required_keys <= english.keys())
            for relative in sorted(self.files):
                if relative.startswith("locale/") and relative.endswith("/base.cfg"):
                    with self.subTest(locale=relative):
                        self.assertEqual(cold_strings(relative), english)



class PublishTests(unittest.TestCase):
    def setUp(self):
        work = tempfile.TemporaryDirectory()
        self.addCleanup(work.cleanup)
        self.archive = Path(work.name) / "pyColdChainLogistics_1.4.0.zip"
        self.archive.write_bytes(b"test archive")
        self.http = Mock()
        self.http.get.return_value = self.response({"releases": []})

    @staticmethod
    def response(payload, status=200):
        return Mock(ok=status < 400, status_code=status, json=Mock(return_value=payload))

    def test_upload_new_version(self):
        self.http.post.side_effect = [
            self.response({"upload_url": "https://example.invalid/upload"}),
            self.response({"success": True}),
        ]
        release.publish_archive(self.archive, "1.4.0", "test-key", self.http)
        init, finish = self.http.post.call_args_list
        self.assertEqual(init.args[0], "https://mods.factorio.com/api/v2/mods/releases/init_upload")
        self.assertEqual(init.kwargs["headers"], {"Authorization": "Bearer test-key"})
        self.assertEqual(init.kwargs["data"], {"mod": "pyColdChainLogistics"})
        self.assertEqual(finish.args[0], "https://example.invalid/upload")
        self.assertNotIn("headers", finish.kwargs)
        self.assertEqual(finish.kwargs["files"]["file"].name, str(self.archive))

    def test_recover_identical_upload_without_reupload(self):
        checksum = hashlib.sha1(self.archive.read_bytes(), usedforsecurity=False).hexdigest()
        self.http.get.return_value = self.response({
            "releases": [{"version": "1.4.0", "sha1": checksum}],
        })
        release.publish_archive(self.archive, "1.4.0", None, self.http)
        self.http.post.assert_not_called()

    def test_reject_conflicting_or_older_version(self):
        for version, checksum, message in [
            ("1.4.0", "different", "different ZIP bytes"),
            ("1.4.1", "different", "newer Mod Portal version"),
        ]:
            with self.subTest(version=version):
                self.http.get.return_value = self.response({
                    "releases": [{"version": version, "sha1": checksum}],
                })
                with self.assertRaisesRegex(ValueError, message):
                    release.publish_archive(self.archive, "1.4.0", "test-key", self.http)
                self.http.post.assert_not_called()

    def test_failed_upload_is_not_success(self):
        self.http.post.side_effect = [
            self.response({"upload_url": "https://example.invalid/upload"}),
            self.response({"error": "InvalidModUpload", "message": "Invalid ZIP"}, 400),
        ]
        with self.assertRaisesRegex(ValueError, "InvalidModUpload"):
            release.publish_archive(self.archive, "1.4.0", "test-key", self.http)


if __name__ == "__main__":
    unittest.main()

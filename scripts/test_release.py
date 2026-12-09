"""Test local release packaging, metadata and thermal translations."""

import json
from pathlib import Path
import re
import tempfile
import unittest
import zipfile

import release


class ReleaseTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.work = tempfile.TemporaryDirectory()
        cls.output = Path(cls.work.name)
        cls.info = json.loads((release.ROOT / "info.json").read_text(encoding="utf-8"))
        cls.version = cls.info["version"]
        cls.name = cls.info["name"]
        cls.changelog = (release.ROOT / "changelog.txt").read_text(encoding="utf-8")
        cls.archive = release.prepare(output=cls.output, expected_version=cls.version)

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
            for member, path in zip(bundle.namelist(), paths):
                self.assertEqual(bundle.read(member), (release.ROOT / path).read_bytes())

        before = self.archive.read_bytes()
        release.prepare(output=self.output, expected_version=self.version)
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
            for path in sorted((release.ROOT / "locale").glob("*/base.cfg")):
                relative = path.relative_to(release.ROOT).as_posix()
                with self.subTest(locale=relative):
                    self.assertEqual(cold_strings(relative), english)


if __name__ == "__main__":
    unittest.main()

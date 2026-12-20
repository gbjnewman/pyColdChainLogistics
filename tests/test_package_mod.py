from __future__ import annotations

import json
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))

from package_mod import PackageError, build_package, read_mod_info, resolve_package_files


def create_fixture(root: Path) -> None:
    (root / "locale/en").mkdir(parents=True)
    (root / "compat").mkdir()
    (root / "info.json").write_text(
        json.dumps(
            {
                "name": "Example-Mod",
                "version": "1.2.3",
                "title": "Example Mod",
                "author": "pybren",
                "factorio_version": "2.1",
                "dependencies": ["base >= 2.1"],
                "description": "An example mod.",
            }
        ),
        encoding="utf-8",
    )
    (root / "changelog.txt").write_text(
        "-" * 99 + "\n"
        "Version: 1.2.3\n"
        "Date: 14. 12. 2026\n"
        "\n"
        "  Changes:\n"
        "    - Initial test fixture.\n",
        encoding="utf-8",
    )
    (root / "locale/en/base.cfg").write_text("[mod-name]\nExample-Mod=Example Mod\n", encoding="utf-8")
    (root / "control.lua").write_text("-- runtime\n", encoding="utf-8")
    (root / "runtime").mkdir()
    (root / "runtime/example.lua").write_text("return {}\n", encoding="utf-8")
    (root / "compat/example.lua").write_text("return {}\n", encoding="utf-8")
    (root / "tests").mkdir()
    (root / "tests/not-for-game.txt").write_text("development only\n", encoding="utf-8")
    (root / ".modfiles").write_text(
        "info.json\n"
        "changelog.txt\n"
        "?control.lua\n"
        "?locale/**/*.cfg\n"
        "?runtime/**/*.lua\n"
        "?compat/**/*.lua\n",
        encoding="utf-8",
    )


class PackageTests(unittest.TestCase):
    def test_builds_factorio_zip_with_one_versioned_root(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            create_fixture(root)
            output = root / "out"

            archive_path = build_package(root, output)

            self.assertEqual(archive_path.name, "Example-Mod_1.2.3.zip")
            with zipfile.ZipFile(archive_path) as archive:
                names = set(archive.namelist())
                self.assertIn("Example-Mod_1.2.3/info.json", names)
                self.assertIn("Example-Mod_1.2.3/control.lua", names)
                self.assertIn("Example-Mod_1.2.3/runtime/example.lua", names)
                self.assertIn("Example-Mod_1.2.3/compat/example.lua", names)
                self.assertIn("Example-Mod_1.2.3/locale/en/base.cfg", names)
                self.assertFalse(any("/tests/" in name for name in names))
                self.assertEqual(archive.testzip(), None)

    def test_optional_patterns_may_match_nothing(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            create_fixture(root)
            (root / ".modfiles").write_text(
                "info.json\nchangelog.txt\n?settings.lua\n",
                encoding="utf-8",
            )
            self.assertEqual(len(resolve_package_files(root)), 2)

    def test_required_pattern_must_match(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            create_fixture(root)
            (root / ".modfiles").write_text(
                "info.json\nchangelog.txt\nmissing.lua\n",
                encoding="utf-8",
            )
            with self.assertRaisesRegex(PackageError, "matched no files"):
                resolve_package_files(root)

    def test_parent_directory_pattern_is_rejected(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            create_fixture(root)
            (root / ".modfiles").write_text(
                "info.json\nchangelog.txt\n../outside.txt\n",
                encoding="utf-8",
            )
            with self.assertRaisesRegex(PackageError, "Unsafe"):
                resolve_package_files(root)

    def test_changelog_version_must_match_metadata(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            create_fixture(root)
            (root / "changelog.txt").write_text(
                "-" * 99 + "\nVersion: 1.2.2\nDate: 14. 12. 2026\n",
                encoding="utf-8",
            )
            with self.assertRaisesRegex(PackageError, "must match"):
                build_package(root, root / "out")

    def test_metadata_requires_factorio_base_dependency(self) -> None:
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            create_fixture(root)
            info = json.loads((root / "info.json").read_text(encoding="utf-8"))
            info["dependencies"] = []
            (root / "info.json").write_text(json.dumps(info), encoding="utf-8")
            with self.assertRaisesRegex(PackageError, "base dependency"):
                read_mod_info(root)


if __name__ == "__main__":
    unittest.main()

#!/usr/bin/env python3
"""Build and validate a Factorio mod ZIP from the repository's .modfiles allowlist."""

from __future__ import annotations

import argparse
import json
import re
import sys
import zipfile
from pathlib import Path, PurePosixPath

ROOT = Path(__file__).resolve().parents[1]
VERSION_RE = re.compile(r"^\d+\.\d+\.\d+$")
MOD_NAME_RE = re.compile(r"^[A-Za-z0-9][A-Za-z0-9_-]*$")
CHANGELOG_SEPARATOR = "-" * 99


class PackageError(Exception):
    """A packaging or validation error suitable for display to a developer."""


def read_mod_info(root: Path = ROOT) -> dict:
    path = root / "info.json"
    try:
        info = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeError, json.JSONDecodeError) as error:
        raise PackageError(f"Cannot read info.json: {error}") from error

    if not isinstance(info, dict):
        raise PackageError("info.json must contain a JSON object")

    required_text = ("name", "version", "title", "author", "factorio_version", "description")
    for field in required_text:
        if not isinstance(info.get(field), str) or not info[field].strip():
            raise PackageError(f"info.json is missing a non-empty {field!r}")

    if not MOD_NAME_RE.fullmatch(info["name"]):
        raise PackageError("info.json name must contain only letters, numbers, '_' or '-'")

    if not VERSION_RE.fullmatch(info["version"]):
        raise PackageError(f"Invalid mod version: {info['version']!r}")

    if not re.fullmatch(r"\d+\.\d+", info["factorio_version"]):
        raise PackageError(f"Invalid Factorio version: {info['factorio_version']!r}")

    dependencies = info.get("dependencies")
    if not isinstance(dependencies, list) or any(not isinstance(item, str) for item in dependencies):
        raise PackageError("info.json dependencies must be a list of strings")
    if not any(item == "base" or item.startswith("base ") for item in dependencies):
        raise PackageError('info.json must declare a base dependency, e.g. "base >= 2.1"')

    return info


def read_file_patterns(root: Path = ROOT) -> list[tuple[bool, str]]:
    manifest = root / ".modfiles"
    try:
        lines = manifest.read_text(encoding="utf-8").splitlines()
    except (OSError, UnicodeError) as error:
        raise PackageError(f"Cannot read .modfiles: {error}") from error

    patterns: list[tuple[bool, str]] = []
    for line_number, raw_line in enumerate(lines, 1):
        line = raw_line.strip()
        if not line or line.startswith("#"):
            continue

        optional = line.startswith("?")
        pattern = line[1:].strip() if optional else line
        path = PurePosixPath(pattern)

        if not pattern or path.is_absolute() or ".." in path.parts or "\\" in pattern:
            raise PackageError(f"Unsafe or empty .modfiles pattern on line {line_number}: {raw_line!r}")

        patterns.append((optional, pattern))

    if not patterns:
        raise PackageError(".modfiles contains no file patterns")

    return patterns


def resolve_package_files(root: Path = ROOT) -> list[Path]:
    root = root.resolve()
    selected: set[Path] = set()

    for optional, pattern in read_file_patterns(root):
        try:
            matches = sorted(root.glob(pattern))
        except (OSError, ValueError) as error:
            raise PackageError(f"Invalid .modfiles pattern {pattern!r}: {error}") from error

        files: list[Path] = []
        for match in matches:
            if match.is_symlink():
                raise PackageError(f"Symbolic links are not allowed in the package: {match.relative_to(root)}")
            if not match.is_file():
                continue
            resolved = match.resolve()
            try:
                resolved.relative_to(root)
            except ValueError as error:
                raise PackageError(f"Package path escapes the repository: {match}") from error
            files.append(match)

        if not files and not optional:
            raise PackageError(f".modfiles pattern matched no files: {pattern}")

        selected.update(files)

    for required in ("info.json", "changelog.txt"):
        if root / required not in selected:
            raise PackageError(f".modfiles must include {required}")

    return sorted(selected, key=lambda path: path.relative_to(root).as_posix())


def validate_changelog(root: Path, version: str) -> None:
    try:
        lines = (root / "changelog.txt").read_text(encoding="utf-8").splitlines()
    except (OSError, UnicodeError) as error:
        raise PackageError(f"Cannot read changelog.txt: {error}") from error

    if len(lines) < 3 or lines[0] != CHANGELOG_SEPARATOR:
        raise PackageError("changelog.txt must begin with exactly 99 dashes")

    match = re.fullmatch(r"Version: (\d+\.\d+\.\d+)", lines[1])
    if not match or match.group(1) != version:
        raise PackageError("The newest changelog Version must match info.json version")

    if not lines[2].startswith("Date: ") or not lines[2][6:].strip():
        raise PackageError("The newest changelog section must have a non-empty Date line")


def build_package(root: Path = ROOT, output_dir: Path | None = None) -> Path:
    root = root.resolve()
    info = read_mod_info(root)
    validate_changelog(root, info["version"])
    package_files = resolve_package_files(root)

    if output_dir is None:
        output_dir = root / "dist"
    output_dir.mkdir(parents=True, exist_ok=True)

    folder_name = f"{info['name']}_{info['version']}"
    archive_path = output_dir / f"{folder_name}.zip"

    try:
        with zipfile.ZipFile(archive_path, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as archive:
            for path in package_files:
                relative = path.relative_to(root).as_posix()
                member = f"{folder_name}/{relative}"
                # Fixed timestamps make identical source trees produce identical ZIP contents.
                entry = zipfile.ZipInfo(member, date_time=(1980, 1, 1, 0, 0, 0))
                entry.compress_type = zipfile.ZIP_DEFLATED
                entry.create_system = 3
                entry.external_attr = 0o100644 << 16
                archive.writestr(entry, path.read_bytes())

        validate_archive(archive_path, info)
    except (OSError, zipfile.BadZipFile) as error:
        raise PackageError(f"Could not build or validate the mod ZIP: {error}") from error

    return archive_path


def validate_archive(archive_path: Path, source_info: dict | None = None) -> None:
    try:
        with zipfile.ZipFile(archive_path, "r") as archive:
            corrupt_member = archive.testzip()
            if corrupt_member:
                raise PackageError(f"ZIP contains a corrupt member: {corrupt_member}")

            names = archive.namelist()
            if not names:
                raise PackageError("ZIP is empty")

            roots = {name.split("/", 1)[0] for name in names}
            if len(roots) != 1:
                raise PackageError("ZIP must contain exactly one top-level mod folder")

            folder_name = roots.pop()
            if not folder_name or any(name.startswith("/") or ".." in PurePosixPath(name).parts for name in names):
                raise PackageError("ZIP contains an unsafe member path")

            info_member = f"{folder_name}/info.json"
            if info_member not in names:
                raise PackageError("ZIP is missing its root info.json")

            packaged_info = json.loads(archive.read(info_member).decode("utf-8"))
            if not isinstance(packaged_info, dict):
                raise PackageError("Packaged info.json is not a JSON object")

            expected_folder = f"{packaged_info.get('name')}_{packaged_info.get('version')}"
            if folder_name != expected_folder or archive_path.name != f"{expected_folder}.zip":
                raise PackageError("ZIP filename and top-level folder must match info.json name and version")

            if source_info is not None and packaged_info != source_info:
                raise PackageError("Packaged info.json differs from the source info.json")

            if f"{folder_name}/changelog.txt" not in names:
                raise PackageError("ZIP is missing changelog.txt")

    except (OSError, UnicodeError, json.JSONDecodeError, zipfile.BadZipFile) as error:
        raise PackageError(f"Cannot validate ZIP {archive_path}: {error}") from error


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output-dir", type=Path, default=ROOT / "dist")
    args = parser.parse_args()

    try:
        info = read_mod_info(ROOT)
        archive = build_package(ROOT, args.output_dir.resolve())
        print(f"PASS: {info['name']} {info['version']} (Factorio {info['factorio_version']})")
        print(f"PASS: package structure and ZIP integrity ({archive})")
    except (OSError, PackageError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        return 1

    return 0


if __name__ == "__main__":
    raise SystemExit(main())

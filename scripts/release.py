#!/usr/bin/env python3
"""Build and validate the Factorio release archive locally."""

import argparse
from datetime import date
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import tempfile
from urllib.request import Request, urlopen
import zipfile


ROOT = Path(__file__).resolve().parents[1]
OUTPUT = ROOT / "build" / "release"
ROOT_FILES = {
    "info.json", "changelog.txt", "LICENSE.txt", "thumbnail.png",
    "settings.lua", "data.lua", "data-final-fixes.lua", "control.lua",
}
# The runtime loads tests only when the optional test fixtures are enabled.
RUNTIME_DIRS = {"compatibility", "graphics", "locale", "migrations", "script", "shared", "prototypes", "tests"}
VERSION_PATTERN = re.compile(r"(?:0|[1-9][0-9]*)(?:\.(?:0|[1-9][0-9]*)){2}")
REPOSITORY = "gbjnewman/pyColdChainLogistics"
# Match the protected main branch's nine required GitHub Actions contexts.
REQUIRED_CHECKS = {
    "Core Regression", "Pyanodons Compatibility", "PyHardMode Compatibility",
    "AAI Loaders — Base — Lubricated", "AAI Loaders — Base — Expensive",
    "AAI Loaders — Base — Graphics Only", "AAI Loaders — Space Age — Expensive",
    "AAI Loaders — Full Py — Lubricated", "AAI Loaders — PyHardMode — Lubricated",
}


def git(root, *args):
    return subprocess.check_output(["git", *args], cwd=root)


def source_commit(root, ref):
    if not ref:
        raise ValueError("Select the intended release ref explicitly")
    commit = git(root, "rev-parse", "--verify", "--end-of-options", ref + "^{commit}").decode("ascii").strip()
    if commit != git(root, "rev-parse", "HEAD").decode("ascii").strip():
        raise ValueError("Release ref must match the checked-out HEAD")
    if git(root, "status", "--porcelain=v1", "--untracked-files=all", "--ignore-submodules=none"):
        raise ValueError("Release requires a clean checkout (tracked, staged and untracked files)")
    return commit


def committed_files(root, commit):
    files = {}
    for entry in git(root, "ls-tree", "-rz", "--full-tree", commit).split(b"\0"):
        if not entry:
            continue
        metadata, raw_path = entry.split(b"\t", 1)
        mode, kind, oid = metadata.decode("ascii").split()
        path = raw_path.decode("utf-8")
        if path not in ROOT_FILES and path.split("/")[0] not in RUNTIME_DIRS:
            continue
        if kind != "blob" or mode not in {"100644", "100755"}:
            raise ValueError(f"Non-regular committed runtime file: {path}")
        files[path] = oid
    if not ROOT_FILES.issubset(files):
        raise ValueError("Required runtime files are missing from the release commit")
    return files


def validate_checks(report, commit):
    if not isinstance(report, dict) or not isinstance(report.get("check_runs"), list):
        raise ValueError("Invalid GitHub check response")
    checks = report["check_runs"]
    if type(report.get("total_count")) is not int or report["total_count"] != len(checks):
        raise ValueError("Incomplete GitHub check response")
    found = set()
    for check in checks:
        if not isinstance(check, dict) or not isinstance(check.get("name"), str):
            raise ValueError("Invalid GitHub check record")
        name = check["name"]
        app = check.get("app")
        if name not in REQUIRED_CHECKS or not isinstance(app, dict) or app.get("id") != 15368:
            continue
        if name in found:
            raise ValueError(f"Ambiguous GitHub Actions check: {name}")
        if (check.get("head_sha") != commit or check.get("status") != "completed"
                or check.get("conclusion") != "success"):
            raise ValueError(f"Required check is not successful for the release commit: {name}")
        found.add(name)
    missing = REQUIRED_CHECKS - found
    if missing:
        raise ValueError("Missing required GitHub Actions checks: " + ", ".join(sorted(missing)))


def verify_ci(commit):
    request = Request(
        f"https://api.github.com/repos/{REPOSITORY}/commits/{commit}/check-runs?filter=latest&per_page=100",
        headers={"Accept": "application/vnd.github+json", "User-Agent": "pyColdChainLogistics-release"},
    )
    with urlopen(request, timeout=15) as response:
        validate_checks(json.load(response), commit)
    print(f"Verified {len(REQUIRED_CHECKS)} successful GitHub Actions checks for {commit}")


def release_info(info, changelog, expected_version=None):
    name = info["name"]
    version = info["version"]
    if name != "pyColdChainLogistics" or not VERSION_PATTERN.fullmatch(version):
        raise ValueError("Invalid mod name or version in info.json")
    if expected_version is not None and expected_version != version:
        raise ValueError(f"Requested version {expected_version} does not match info.json ({version})")

    # Use the first, newest Factorio changelog entry as the GitHub release notes.
    sections = re.split(r"(?m)^-{3,}\s*$", changelog.strip())
    entries = [section.strip() for section in sections if section.strip()]
    lines = entries[0].splitlines() if entries else []
    if len(lines) < 4 or lines[0] != f"Version: {version}" or not lines[1].startswith("Date: "):
        raise ValueError(f"The newest changelog entry must describe version {version}")
    date.fromisoformat(lines[1][len("Date: "):])
    if not any(line.startswith("    - ") for line in lines[2:]):
        raise ValueError("The release changelog does not contain any changes")

    notes = []
    for line in lines[2:]:
        if line.startswith("  ") and not line.startswith("    "):
            notes.append("### " + line.strip().rstrip(":"))
            notes.append("")
        elif line.startswith("    - "):
            notes.append(line.strip())
        elif line.strip():
            notes.append("  " + line.strip())
    return name, version, "\n".join(notes) + "\n"


def _build_archive(root, output, expected_version, commit):
    """Package committed blobs; CI unit tests exercise this without network access."""
    files = committed_files(root, commit)
    def read(path):
        return git(root, "cat-file", "blob", files[path])

    info = json.loads(read("info.json").decode("utf-8"))
    changelog = read("changelog.txt").decode("utf-8")
    name, version, notes = release_info(info, changelog, expected_version)
    paths = sorted(files)
    output.mkdir(parents=True, exist_ok=True)
    folder = f"{name}_{version}"
    archive = output / f"{folder}.zip"
    # Do not replace a previously valid archive with a partially written ZIP.
    # Stable ordering, timestamps, permissions and committed bytes make builds
    # independent of checkout line-ending conversions.
    with tempfile.TemporaryDirectory(dir=output) as temporary:
        candidate = Path(temporary) / archive.name
        with zipfile.ZipFile(candidate, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=9) as bundle:
            for path in paths:
                member = zipfile.ZipInfo(f"{folder}/{path}", (1980, 1, 1, 0, 0, 0))
                member.create_system = 3
                member.external_attr = 0o100644 << 16
                bundle.writestr(member, read(path), compress_type=zipfile.ZIP_DEFLATED, compresslevel=9)
        with zipfile.ZipFile(candidate) as bundle:
            if bundle.testzip() is not None or bundle.namelist() != [f"{folder}/{p}" for p in paths]:
                raise ValueError("Release archive failed validation")
        checksum = hashlib.sha256(candidate.read_bytes()).hexdigest()
        provenance = f"Source commit: {commit}\nSHA-256: {checksum}  {archive.name}\n"
        candidate.replace(archive)
        (output / "release-notes.md").write_text(notes, encoding="utf-8")
        (output / "release-source.txt").write_text(provenance, encoding="utf-8")
    print(f"Prepared {archive.name} ({len(paths)} files, {archive.stat().st_size:,} bytes)")
    print(provenance, end="")
    return archive


def prepare(root=ROOT, output=OUTPUT, expected_version=None, *, ref):
    commit = source_commit(root, ref)
    if (root / "scripts" / "migration-pending").is_file():
        raise ValueError("Cold-chain overhaul migration is pending; complete P4 before preparing a release")
    verify_ci(commit)
    # Resolve once, then recheck the checkout after the network request.
    source_commit(root, commit)
    return _build_archive(root, output, expected_version, commit)



def portal_json(response, stage):
    try:
        payload = response.json()
    except ValueError as error:
        raise ValueError(f"{stage}: HTTP {response.status_code}, invalid JSON") from error
    if not isinstance(payload, dict):
        raise ValueError(f"{stage}: invalid response")
    if not response.ok or "error" in payload:
        raise ValueError(f"{stage}: HTTP {response.status_code}: "
                         f"{payload.get('error', '')} {payload.get('message', '')}".strip())
    return payload


def publish_archive(archive, version, api_key, http):
    """Upload once, or recover publication if the portal already has these bytes."""
    portal = "https://mods.factorio.com"
    name = "pyColdChainLogistics"
    releases = portal_json(http.get(f"{portal}/api/mods/{name}", timeout=30),
                           "Read Mod Portal releases")["releases"]
    checksum = hashlib.sha1(archive.read_bytes(), usedforsecurity=False).hexdigest()
    for existing in releases:
        if existing["version"] == version:
            if existing["sha1"] != checksum:
                raise ValueError(f"Mod Portal version {version} exists with different ZIP bytes; "
                                 "refusing to overwrite it or tag this source")
            print(f"Mod Portal already has the identical {version} ZIP")
            return
    if any(tuple(map(int, entry["version"].split("."))) > tuple(map(int, version.split(".")))
           for entry in releases):
        raise ValueError(f"A newer Mod Portal version exists; refusing to publish {version}")
    if not api_key:
        raise ValueError("Set FACTORIO_MOD_PORTAL_UPLOAD_API_KEY with Upload Mods permission")
    upload = portal_json(http.post(
        f"{portal}/api/v2/mods/releases/init_upload",
        headers={"Authorization": f"Bearer {api_key}"}, data={"mod": name}, timeout=30),
        "Initialise Mod Portal upload")["upload_url"]
    if not upload.startswith("https://"):
        raise ValueError("Mod Portal returned a non-HTTPS upload URL")
    with archive.open("rb") as file:
        result = portal_json(http.post(upload, files={"file": file}, timeout=120),
                             "Upload Mod Portal ZIP")
    if result.get("success") is not True:
        raise ValueError("Mod Portal did not confirm upload success")
    print(f"Published {archive.name} to the Mod Portal")


def publish(ref, version):
    # The manual builder remains standard-library only.
    import requests

    archive = prepare(expected_version=version, ref=ref)
    version = archive.stem.rsplit("_", 1)[1]
    try:
        publish_archive(archive, version, os.environ.get("FACTORIO_MOD_PORTAL_UPLOAD_API_KEY"),
                        requests)
    except requests.RequestException as error:
        # Request errors can include a signed upload URL; never log that URL.
        raise ValueError(f"Mod Portal request failed: {type(error).__name__}") from None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest="command", required=True)
    package = sub.add_parser("prepare", help="Build and validate a local ZIP; never publishes")
    package.add_argument("--ref", required=True, help="Explicit release commit or ref matching HEAD")
    package.add_argument("--version", help="Require this exact version in info.json")
    upload = sub.add_parser("publish", help="Build, validate and upload to the Mod Portal")
    upload.add_argument("--ref", required=True, help="Explicit release commit or ref matching HEAD")
    upload.add_argument("--version", required=True, help="Require this exact version in info.json")
    args = parser.parse_args()
    try:
        if args.command == "publish":
            publish(args.ref, args.version)
        else:
            prepare(expected_version=args.version, ref=args.ref)
    except (ValueError, KeyError, OSError, zipfile.BadZipFile, subprocess.CalledProcessError) as error:
        parser.exit(1, f"Release failed: {error}\n")


if __name__ == "__main__":
    main()

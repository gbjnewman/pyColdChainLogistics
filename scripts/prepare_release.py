#!/usr/bin/env python3
"""Calculate the next mod version and write its Factorio changelog entry."""

import argparse
from datetime import date
import json
import os
from pathlib import Path
import re
import subprocess

import requests

from release import PORTAL, ROOT, ROOT_FILES, RUNTIME_DIRS, VERSION_PATTERN, portal_response, release_info


SEPARATOR = "-" * 99
CATEGORIES = ("Features", "Changes", "Optimizations", "Bugfixes")


def git(root, *args):
    return subprocess.check_output(["git", *args], cwd=root, text=True, encoding="utf-8").strip()


def version_parts(version):
    if not VERSION_PATTERN.fullmatch(version):
        raise ValueError(f"Invalid version: {version}")
    return tuple(map(int, version.split(".")))


def next_version(version, bump):
    major, minor, patch = version_parts(version)
    parts = {
        "major": (major + 1, 0, 0),
        "minor": (major, minor + 1, 0),
        "patch": (major, minor, patch + 1),
    }[bump]
    return ".".join(map(str, parts))


def latest_portal_version(name):
    try:
        data = portal_response(requests.get(f"{PORTAL}/api/mods/{name}", timeout=30),
                               "Mod Portal version check")
    except requests.RequestException:
        raise ValueError("Could not check the published version; no files changed") from None
    versions = [entry["version"] for entry in data["releases"]]
    if not versions:
        raise ValueError("No previous Mod Portal release found")
    return max(versions, key=version_parts)


def previous_release_commit(root, version):
    tag = f"refs/tags/v{version}"
    if git(root, "tag", "--list", f"v{version}"):
        commit = git(root, "rev-parse", f"{tag}^{{commit}}")
        if subprocess.run(["git", "merge-base", "--is-ancestor", commit, "HEAD"],
                          cwd=root).returncode != 0:
            raise ValueError(f"Release tag v{version} is not in main's history")
        if json.loads(git(root, "show", f"{commit}:info.json"))["version"] != version:
            raise ValueError(f"Release tag v{version} does not match its info.json")
        return commit

    # Older/manual releases have no tag. Find where the current published
    # version was introduced, not the most recent edit to info.json.
    baseline = None
    for commit in git(root, "log", "--first-parent", "--format=%H", "--", "info.json").splitlines():
        if json.loads(git(root, "show", f"{commit}:info.json"))["version"] == version:
            baseline = commit
        elif baseline is not None:
            break
    if baseline is None:
        raise ValueError(f"Cannot find source history for published version {version}")
    print(f"No tag v{version}; using its version-introduction commit {baseline[:12]}")
    return baseline


def runtime_change(root, commit):
    paths = git(root, "diff", "--no-renames", "--name-only", f"{commit}^1", commit).splitlines()
    if any(path in ROOT_FILES - {"info.json", "changelog.txt", "LICENSE.txt"}
           or path.split("/")[0] in RUNTIME_DIRS - {"tests"} for path in paths):
        return True
    if "info.json" in paths:
        before = json.loads(git(root, "show", f"{commit}^1:info.json"))
        after = json.loads(git(root, "show", f"{commit}:info.json"))
        before.pop("version", None)
        after.pop("version", None)
        return before != after
    return False


def changelog_item(subject):
    # Squash-merged PR titles are the first-parent commit subjects.
    subject = re.sub(r"\s+\(#\d+\)$", "", " ".join(subject.split()))
    conventional = re.match(r"^(feat|fix|perf|refactor|docs|test|chore|ci|build)(?:\([^)]*\))?!?:\s*(.+)$",
                            subject, re.IGNORECASE)
    if conventional:
        kind, subject = conventional.groups()
        category = {"feat": "Features", "fix": "Bugfixes", "perf": "Optimizations"}.get(
            kind.lower(), "Changes")
    elif re.match(r"^(fix|correct|prevent|resolve|restore|repair)\b", subject, re.IGNORECASE):
        category = "Bugfixes"
    elif re.match(r"^(add|introduce|support|enable|implement)\b", subject, re.IGNORECASE):
        category = "Features"
    elif re.match(r"^(optimi[sz]e|speed up|improve performance|reduce overhead)\b",
                  subject, re.IGNORECASE):
        category = "Optimizations"
    else:
        category = "Changes"
    if not subject:
        raise ValueError("Empty release change description")
    subject = subject[0].upper() + subject[1:]
    return category, subject if subject.endswith((".", "!", "?")) else subject + "."


def changes_since(root, baseline):
    changes = {category: [] for category in CATEGORIES}
    commits = git(root, "log", "--first-parent", "--reverse", "--format=%H",
                  f"{baseline}..HEAD").splitlines()
    for commit in commits:
        if not runtime_change(root, commit):
            continue
        message = git(root, "show", "-s", "--format=%B", commit)
        lines = message.splitlines()
        subject = lines[0].strip() if lines else ""
        # GitHub merge commits put the pull request's actual title in the
        # first body line. Use it instead of the generated "Merge pull request"
        # subject so release notes remain player-facing with either merge style.
        if re.match(r"^Merge pull request #\d+ from \S+", subject):
            subject = next((line.strip() for line in lines[1:] if line.strip()), subject)
        category, item = changelog_item(subject)
        if item not in changes[category]:
            changes[category].append(item)
    return changes


def first_changelog_version(changelog):
    entries = [
        section.strip()
        for section in re.split(r"(?m)^-{3,}\s*$", changelog.strip())
        if section.strip()
    ]
    if not entries:
        return None
    first_line = entries[0].splitlines()[0] if entries[0].splitlines() else ""
    match = re.fullmatch(r"Version: (.+)", first_line)
    return match.group(1) if match else None


def detect_release_state(current, published, changelog, tag_exists, pending_merged_release=False):
    if first_changelog_version(changelog) != current:
        return None

    current_parts = version_parts(current)
    published_parts = version_parts(published)

    if current_parts < published_parts:
        return None

    if current_parts > published_parts or not tag_exists or pending_merged_release:
        return "pending"

    return None


def prepare_next(root, bump, published, release_date):
    info_path = root / "info.json"
    changelog_path = root / "changelog.txt"
    info = json.loads(info_path.read_text(encoding="utf-8"))
    changelog = changelog_path.read_text(encoding="utf-8")
    _, current, _ = release_info(info, changelog)

    if version_parts(current) > version_parts(published):
        if first_changelog_version(changelog) != current:
            raise ValueError(
                f"Repository version {current} is ahead of the portal, but the newest "
                "changelog entry does not match; refusing to publish an incomplete release"
            )
        print(f"Version {current} is already prepared (portal: {published}); resuming it.")
        return current
    if version_parts(current) < version_parts(published):
        raise ValueError(f"Repository version {current} is older than the published version {published}")

    baseline = previous_release_commit(root, published)
    changes = changes_since(root, baseline)
    if not any(changes.values()):
        raise ValueError("No player-facing changes since the previous release")
    version = next_version(current, bump)
    lines = [SEPARATOR, f"Version: {version}", f"Date: {release_date.isoformat()}"]
    for category in CATEGORIES:
        if changes[category]:
            lines.append(f"  {category}:")
            lines.extend(f"    - {item}" for item in changes[category])
    new_changelog = "\n".join(lines) + "\n" + changelog
    info["version"] = version
    release_info(info, new_changelog, version)

    info_path.write_text(json.dumps(info, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    changelog_path.write_text(new_changelog, encoding="utf-8")
    print(f"Prepared {version} from {published}")
    print("\n".join(lines))
    return version


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bump", choices=("patch", "minor", "major"))
    parser.add_argument(
        "--pending-merged-release",
        action="store_true",
        help="resume a release already merged to main but not fully published",
    )
    args = parser.parse_args()
    try:
        info = json.loads((ROOT / "info.json").read_text(encoding="utf-8"))
        current = info["version"]
        changelog = (ROOT / "changelog.txt").read_text(encoding="utf-8")
        published = latest_portal_version(info["name"])
        tag_exists = bool(git(ROOT, "tag", "--list", f"v{current}"))
        state = detect_release_state(
            current,
            published,
            changelog,
            tag_exists,
            pending_merged_release=args.pending_merged_release,
        )
        if state:
            version = current
            print(f"Release state: {state} ({version})")
        else:
            version = prepare_next(ROOT, args.bump, published, date.today())
            state = "prepared"

        output = os.environ.get("GITHUB_OUTPUT")
        if output:
            with open(output, "a", encoding="utf-8") as stream:
                stream.write(f"version={version}\n")
                stream.write(f"state={state}\n")
                stream.write(f"branch=release/v{version}\n")
    except (ValueError, KeyError, OSError, subprocess.CalledProcessError) as error:
        parser.exit(1, f"Release preparation failed: {error}\n")

if __name__ == "__main__":
    main()

"""Release packaging and upload checks; no test contacts the Mod Portal."""

import hashlib
import json
import os
from pathlib import Path
import tempfile
import unittest
from unittest.mock import Mock, patch
import zipfile

import requests

import release


def response(payload, status=200):
    result = Mock()
    result.status_code = status
    result.ok = status < 400
    result.json.return_value = payload
    return result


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

    def test_workflow_validates_portal_upload_before_pr_creation_and_merge(self):
        workflow = (release.ROOT / ".github" / "workflows" / "publish-release.yml").read_text(
            encoding="utf-8"
        )
        preflight = workflow.index("python scripts/release.py validate-upload")
        package = workflow.index("name: Build and audit the candidate ZIP")
        pull_request = workflow.index("name: Create or recover the release pull request")
        merge = workflow.index("name: Merge the tested release into protected main")
        self.assertLess(package, preflight)
        self.assertLess(preflight, pull_request)
        self.assertLess(preflight, merge)

    def test_workflow_creates_fresh_pr_when_previous_release_pr_is_closed(self):
        workflow = (release.ROOT / ".github" / "workflows" / "publish-release.yml").read_text(
            encoding="utf-8"
        )
        start = workflow.index("name: Create or recover the release pull request")
        end = workflow.index("name: Mark the required Factorio status pending", start)
        step = workflow[start:end]

        open_lookup = step.index('gh pr list --state open --head "$RELEASE_BRANCH"')
        merged_guard = step.index(
            'gh pr list --state merged --head "$RELEASE_BRANCH"', open_lookup
        )
        create_pr = step.index("gh pr create", open_lookup)
        fetch_pr = step.index('PR_DATA="$(gh pr view "$PR_NUMBER"', create_pr)
        candidate_sha_check = step.index(
            '"$(jq -r \'.headRefOid\' <<< "$PR_DATA")" != "$RELEASE_SHA"', fetch_pr
        )

        self.assertNotIn("gh pr reopen", step)
        self.assertLess(open_lookup, merged_guard)
        self.assertLess(merged_guard, create_pr)
        self.assertLess(create_pr, fetch_pr)
        self.assertLess(fetch_pr, candidate_sha_check)

    @patch.dict(os.environ, {release.KEY_NAME: "test-key"})
    @patch("requests.post")
    @patch("requests.get")
    def test_upload_existing_version(self, get, post):
        get.return_value = response({"releases": [{
            "version": self.version, "sha1": hashlib.sha1(self.archive.read_bytes()).hexdigest(),
        }]})
        release.upload(self.archive, self.version)
        post.assert_not_called()

    @patch("requests.post")
    @patch("requests.get")
    def test_reject_different_zip_for_existing_version(self, get, post):
        get.return_value = response({"releases": [{"version": self.version, "sha1": "different"}]})
        with self.assertRaisesRegex(ValueError, "already exists with a different ZIP"):
            release.upload(self.archive, self.version)
        post.assert_not_called()

    @patch("requests.post")
    @patch("requests.get")
    def test_reject_older_version(self, get, post):
        major = int(self.version.split(".")[0]) + 1
        get.return_value = response({"releases": [{"version": f"{major}.0.0", "sha1": "different"}]})
        with self.assertRaisesRegex(ValueError, "newer version"):
            release.upload(self.archive, self.version)
        post.assert_not_called()

    @patch.dict(os.environ, {release.KEY_NAME: ""})
    @patch("requests.post")
    @patch("requests.get")
    def test_missing_key_stops_upload(self, get, post):
        get.return_value = response({"releases": []})
        with self.assertRaisesRegex(ValueError, "Missing FACTORIO"):
            release.upload(self.archive, self.version)
        post.assert_not_called()

    @patch.dict(os.environ, {release.KEY_NAME: "test-key"})
    @patch("requests.post")
    @patch("requests.get")
    def test_upload_exact_artifact(self, get, post):
        get.return_value = response({"releases": []})
        url = "https://mods.factorio.com/upload/test"

        def send(endpoint, **kwargs):
            if endpoint.endswith("/init_upload"):
                self.assertEqual(kwargs["headers"]["Authorization"], "Bearer test-key")
                self.assertEqual(kwargs["files"]["mod"], (None, self.name))
                return response({"upload_url": url})
            self.assertEqual(endpoint, url)
            self.assertNotIn("headers", kwargs)
            filename, stream, content_type = kwargs["files"]["file"]
            self.assertEqual(filename, self.archive.name)
            self.assertEqual(content_type, "application/zip")
            self.assertEqual(stream.read(), self.archive.read_bytes())
            return response({"success": True})

        post.side_effect = send
        release.upload(self.archive, self.version)
        self.assertEqual(post.call_count, 2)

    @patch.dict(os.environ, {release.KEY_NAME: "test-key"})
    @patch("requests.post")
    @patch("requests.get")
    def test_validate_upload_checks_permission_without_upload(self, get, post):
        get.return_value = response({"releases": []})
        post.return_value = response({"upload_url": "https://mods.factorio.com/upload/test"})

        release.validate_upload(self.archive, self.version)

        get.assert_called_once_with(f"{release.PORTAL}/api/mods/{self.name}", timeout=30)
        post.assert_called_once_with(
            f"{release.PORTAL}/api/v2/mods/releases/init_upload",
            headers={"Authorization": "Bearer test-key"},
            files={"mod": (None, self.name)},
            timeout=30,
            allow_redirects=False,
        )

    @patch.dict(os.environ, {release.KEY_NAME: ""})
    @patch("requests.post")
    @patch("requests.get")
    def test_validate_upload_requires_key_when_new_upload_is_needed(self, get, post):
        get.return_value = response({"releases": []})

        with self.assertRaisesRegex(ValueError, "Missing FACTORIO_MOD_PORTAL_UPLOAD_API_KEY"):
            release.validate_upload(self.archive, self.version)
        post.assert_not_called()

    @patch.dict(os.environ, {release.KEY_NAME: "test-key"})
    @patch("requests.post")
    @patch("requests.get")
    def test_validate_upload_rejects_insufficient_permission(self, get, post):
        get.return_value = response({"releases": []})
        post.return_value = response({"error": "Forbidden"}, 403)

        with self.assertRaisesRegex(ValueError, "Initialise upload failed.*Forbidden"):
            release.validate_upload(self.archive, self.version)

    @patch.dict(os.environ, {release.KEY_NAME: "test-key"})
    @patch("requests.post")
    @patch("requests.get")
    def test_validate_upload_rejects_invalid_upload_url(self, get, post):
        get.return_value = response({"releases": []})
        post.return_value = response({"upload_url": "http://example.invalid/upload/test"})

        with self.assertRaisesRegex(ValueError, "invalid upload URL"):
            release.validate_upload(self.archive, self.version)

    @patch.dict(os.environ, {release.KEY_NAME: "test-key"})
    @patch("requests.post")
    @patch("requests.get")
    def test_validate_upload_hides_transport_details(self, get, post):
        get.return_value = response({"releases": []})
        post.side_effect = requests.Timeout("temporary upload URL and secret")

        with self.assertRaisesRegex(ValueError, "^Mod Portal request failed"):
            release.validate_upload(self.archive, self.version)

    @patch.dict(os.environ, {release.KEY_NAME: ""})
    @patch("requests.post")
    @patch("requests.get")
    def test_validate_upload_does_not_require_key_for_identical_published_release(self, get, post):
        get.return_value = response({"releases": [{
            "version": self.version,
            "sha1": hashlib.sha1(self.archive.read_bytes()).hexdigest(),
        }]})

        release.validate_upload(self.archive, self.version)

        post.assert_not_called()

    @patch.dict(os.environ, {release.KEY_NAME: "test-key"})
    @patch("requests.post")
    @patch("requests.get")
    def test_upload_error_stops_release(self, get, post):
        get.return_value = response({"releases": []})
        post.side_effect = [
            response({"upload_url": "https://mods.factorio.com/upload/test"}),
            response({"error": "InvalidModUpload"}, 400),
        ]
        with self.assertRaisesRegex(ValueError, "InvalidModUpload"):
            release.upload(self.archive, self.version)

    @patch.dict(os.environ, {release.KEY_NAME: "test-key"})
    @patch("requests.post")
    @patch("requests.get")
    def test_transport_failure_does_not_print_upload_url(self, get, post):
        get.return_value = response({"releases": []})
        post.side_effect = [
            response({"upload_url": "https://mods.factorio.com/upload/test"}),
            requests.Timeout("temporary upload URL"),
        ]
        with self.assertRaisesRegex(ValueError, "^Mod Portal request failed"):
            release.upload(self.archive, self.version)

    def test_publisher_verifies_required_status_by_github_actions_app_identity(self):
        workflow = (release.ROOT / ".github" / "workflows" / "release.yml").read_text(
            encoding="utf-8"
        )
        start = workflow.index("required_status_record=$(gh api")
        end = workflow.index("aai_run=$(gh run view", start)
        status_check = workflow[start:end]

        self.assertIn(".avatar_url // empty", status_check)
        self.assertIn(r"https://avatars\\.githubusercontent\\.com/in/([0-9]+)", status_check)
        self.assertIn('"15368"', status_check)
        self.assertNotIn(".creator.login", status_check)

    def test_publish_workflow_waits_for_github_mergeability_before_merging(self):
        workflow = (release.ROOT / ".github" / "workflows" / "publish-release.yml").read_text(
            encoding="utf-8"
        )
        start = workflow.index("name: Merge the tested release into protected main")
        end = workflow.index("\n  publish:", start)
        merge_step = workflow[start:end]

        wait = merge_step.index("for attempt in $(seq 1 60)")
        ready = merge_step.index('if [[ "$merge_state" == "CLEAN" || "$merge_state" == "HAS_HOOKS" ]]')
        merge = merge_step.index('gh pr merge "$PR_NUMBER"')
        self.assertLess(wait, ready)
        self.assertLess(ready, merge)
        self.assertIn("mergeStateStatus", merge_step)
        self.assertIn("sleep 10", merge_step)
        self.assertIn('gh pr view "$PR_NUMBER" --json mergeStateStatus,statusCheckRollup', merge_step)

if __name__ == "__main__":
    unittest.main()

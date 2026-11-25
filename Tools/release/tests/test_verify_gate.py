"""The verification gate between Tools/verify.sh and upload-testflight.sh, in the sandbox repo.

What these hold: an upload needs a record for exactly HEAD, from a default or --full run on a clean tree, in the
git common dir (so a record written in one worktree is seen from another); no record, a record for an older
commit, a dirty tree, an unreadable record, a --quick record and a record with a failed stage each refuse before
anything is archived; --skip-verify with a reason goes on with a warning and logs the reason, commit and date,
and without a reason is refused; --dry-run says what the check would say and logs nothing."""
import subprocess
import unittest

from release_fixtures import COMMIT_ALL, Sandbox


class GateTests(unittest.TestCase):
    def setUp(self):
        self.box = Sandbox()
        self.box.record_by_default = False   # these tests decide whether there's a record
        self.addCleanup(self.box.cleanup)

    def upload(self, *args, **env):
        return self.box.script("upload-testflight.sh", "ios", *args, **env)

    def skip_log(self):
        return self.box.root / ".git/starhop-verify/skips.log"

    def assertRefusedBeforeArchive(self, result, *words):
        self.assertNotEqual(result.returncode, 0, result.stdout)
        for word in words:
            self.assertIn(word, result.stderr)
        self.assertEqual([c for c in self.box.calls() if c.startswith("xcodebuild")], [], "archived anyway")
        self.assertFalse((self.box.root / "build/release").exists())

    def test_a_default_record_for_head_lets_the_upload_go_on(self):
        self.box.write_record()
        result = self.upload()
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("verify gate: verified: default run", result.stdout)
        self.assertFalse(self.skip_log().exists())

    def test_a_full_record_counts_too(self):
        self.box.write_record(mode="full")
        self.assertEqual(self.upload().returncode, 0)

    def test_no_record_refuses_before_the_archive(self):
        result = self.upload()
        self.assertRefusedBeforeArchive(result, "no record for", "Tools/verify.sh", "--skip-verify")

    def test_a_record_for_an_older_commit_is_stale(self):
        self.box.write_record()
        self.box.git("commit", "-q", "--allow-empty", "-m", "two")
        self.box.git("push", "-q", "origin", "main")
        result = self.upload()
        self.assertRefusedBeforeArchive(result, "no record for", "the newest is for")

    def test_the_record_is_for_the_commit_not_the_checkout(self):
        # A record for the first commit still opens the first commit after main moved on.
        first = self.box.git("rev-parse", "HEAD")
        self.box.write_record(first)
        self.box.git("commit", "-q", "--allow-empty", "-m", "two")
        self.box.git("push", "-q", "origin", "main")
        self.box.git("checkout", "-q", first)
        self.assertEqual(self.upload().returncode, 0)

    def test_a_dirty_tree_is_not_covered_by_its_commits_record(self):
        self.box.write_record()
        (self.box.root / "HANDOFF.md").write_text("edited\n")
        result = self.upload("--allow-dirty")
        self.assertRefusedBeforeArchive(result, "uncommitted changes", "--skip-verify")

    def test_a_quick_record_never_counts(self):
        self.box.write_record(mode="quick")
        self.assertRefusedBeforeArchive(self.upload(), "isn't a default or --full run")

    def test_a_record_with_a_failed_stage_never_counts(self):
        self.box.write_record(stages="stage xcodegen pass 1s\nstage ios-build FAIL 4s\n")
        self.assertRefusedBeforeArchive(self.upload(), "has a stage that didn't pass")

    def test_an_empty_or_misnamed_record_never_counts(self):
        head = self.box.git("rev-parse", "HEAD")
        self.box.write_record(stages="")
        self.assertRefusedBeforeArchive(self.upload(), "unreadable")
        self.box.write_record()
        other = self.box.record_file("0" * 40)
        other.write_text(self.box.record_file(head).read_text())   # a copy under another commit's name
        self.box.record_file(head).unlink()
        self.assertRefusedBeforeArchive(self.upload())

    def test_a_record_written_in_another_worktree_is_seen(self):
        # The uploads run from build/release-wt, a worktree of the same repo: the record is in the common dir.
        self.box.git("push", "-q", "origin", "main")
        wt = self.box.root / "build/release-wt"
        self.box.git("worktree", "add", "-q", "--detach", str(wt), "HEAD")
        head = self.box.git("rev-parse", "HEAD")
        self.box.write_record(head)   # written through the main checkout
        self.assertTrue(self.box.record_file(head).exists())
        out = subprocess.run(
            ["bash", "-c", 'ROOT="$1"; source "$1/Tools/release/verify-gate.sh"; gate_check "$2" 1 && echo "$GATE_STATUS"',
             "bash", str(wt), head], capture_output=True, text=True, env=self.box.env())
        self.assertEqual(out.stdout.strip(), "ok", out.stderr)
        self.assertFalse((wt / ".git").is_dir(), "the worktree has its own .git dir")

    def test_skip_verify_goes_on_warns_and_logs(self):
        result = self.upload("--skip-verify", "hotfix for the crash; Nick asked")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("WARNING: skipping the verification gate", result.stderr)
        head = self.box.git("rev-parse", "HEAD")
        lines = self.skip_log().read_text().splitlines()
        self.assertEqual(len(lines), 1)
        date, commit, reason = lines[0].split(" ", 2)
        self.assertRegex(date, r"^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ$")
        self.assertEqual(commit, head)
        self.assertEqual(reason, "hotfix for the crash; Nick asked")

    def test_skip_verify_log_appends(self):
        self.upload("--skip-verify", "one")
        self.upload("--skip-verify", "two", BUILD_NUMBER="9")
        self.assertEqual([l.split(" ", 2)[2] for l in self.skip_log().read_text().splitlines()], ["one", "two"])

    def test_skip_verify_needs_a_reason(self):
        result = self.box.script("upload-testflight.sh", "ios", "--skip-verify")
        self.assertRefusedBeforeArchive(result, "needs the reason")
        self.assertFalse(self.skip_log().exists())

    def test_skip_verify_is_not_logged_when_there_is_a_record(self):
        self.box.write_record()
        result = self.upload("--skip-verify", "not needed")
        self.assertEqual(result.returncode, 0)
        self.assertIn("isn't needed", result.stdout)
        self.assertFalse(self.skip_log().exists())

    def test_dry_run_says_what_the_check_would_say_and_logs_nothing(self):
        result = self.upload("--dry-run")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("verify gate: WOULD REFUSE: no record for", result.stdout)
        result = self.upload("--dry-run", "--skip-verify", "why")
        self.assertEqual(result.returncode, 0)
        self.assertIn("WOULD GO ON with --skip-verify", result.stdout)
        self.assertFalse(self.skip_log().exists())
        self.box.write_record()
        result = self.upload("--dry-run")
        self.assertIn("verify gate: verified", result.stdout)

    def test_a_dry_run_on_a_dirty_tree_says_it_would_refuse(self):
        self.box.write_record()
        (self.box.root / "HANDOFF.md").write_text("edited\n")
        result = self.upload("--dry-run")
        self.assertEqual(result.returncode, 0)
        self.assertIn("WOULD REFUSE: the tree has uncommitted changes", result.stdout)


if __name__ == "__main__":
    unittest.main()

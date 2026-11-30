"""The real archive.sh and upload-testflight.sh, run in a sandbox repo against stub xcodebuild, xcrun and asc.

What these hold: nothing is built before the app record is found; every export is internal testing only and
read back before it can be validated or uploaded; the export signs through the Apple Account first and the
key second; the guards refuse uncommitted changes and commits that aren't on origin/main; a dry run touches
nothing; a run keeps the version, build number, commit and folder it started with, and stops if HEAD or a
file changes under it (only a warning with --allow-branch or --allow-dirty); untracked files under App/ and
Packages/ that git doesn't ignore count as changes, and other untracked or ignored files don't; a stop after
one platform went up gives the command for the rest; an archive is reused only if it's of this exact clean
commit and nothing changed while it was made; archive.sh only takes the values of the run that started it.
The stubs record what they were asked, so the commands that really reached them are read here."""
import os
import plistlib
import shutil
import unittest
import zipfile

from release_fixtures import APP_ID, BUNDLE_ID, COMMIT_ALL, Sandbox


class FlowTests(unittest.TestCase):
    def setUp(self):
        self.box = Sandbox()
        self.addCleanup(self.box.cleanup)

    def build_dir(self, build="1"):
        return self.box.root / "build/release" / f"0.1.0-{build}"

    def export_options(self, platform="ios"):
        return plistlib.loads((self.build_dir() / platform / "ExportOptions-app-store.plist").read_bytes())

    def exported_info(self):
        with zipfile.ZipFile(self.build_dir() / "ios/app-store/Starhop.ipa") as z:
            return plistlib.loads(z.read("Payload/Starhop.app/Info.plist"))

    def calls_with(self, text):
        return [c for c in self.box.calls() if text in c]

    def index_of(self, text):
        calls = self.box.calls()
        for i, call in enumerate(calls):
            if text in call:
                return i
        self.fail(f"no call with {text!r} in {calls}")

    # --- archive.sh ---------------------------------------------------------------------------

    def test_archive_makes_both_platforms_internal_only(self):
        result = self.box.script("archive.sh")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        calls = self.box.calls()
        self.assertEqual(calls[0], "asc check")
        self.assertIs(self.export_options("ios").get("testFlightInternalTestingOnly"), True)
        self.assertIs(self.export_options("macos").get("testFlightInternalTestingOnly"), True)
        info = self.exported_info()
        self.assertIs(info.get("TFInternalTestingOnly"), True)
        self.assertEqual((info["CFBundleIdentifier"], info["CFBundleVersion"]), (BUNDLE_ID, "1"))
        self.assertTrue((self.build_dir() / "macos/app-store/Starhop.pkg").is_file())
        self.assertTrue((self.build_dir() / "ios/Starhop-ios-0.1.0-1-dSYMs.zip").is_file())
        archives = self.calls_with("xcodebuild archive ")
        self.assertEqual(len(archives), 2)
        self.assertIn("-destination generic/platform=iOS ", archives[0])
        self.assertIn("-destination generic/platform=macOS ", archives[1])
        for call in archives:
            for part in ("Starhop.xcodeproj", "-scheme Starhop ", "-configuration Release", "COMPILER_INDEX_STORE_ENABLE=NO",
                         "build/DerivedData-release ", "-allowProvisioningUpdates",
                         "-allowProvisioningDeviceRegistration", "MARKETING_VERSION=0.1.0",
                         "CURRENT_PROJECT_VERSION=1"):
                self.assertIn(part, call + " ")
        self.assertEqual(self.calls_with("xcodegen generate"), ["xcodegen generate --spec project.yml --quiet"])
        self.assertIn(f"app record {APP_ID}", (self.build_dir() / "build-info.txt").read_text())
        self.assertFalse(any("tvOS" in c or "appletvos" in c for c in calls))

    def test_no_app_record_stops_before_anything_is_built(self):
        result = self.box.script("archive.sh", STUB_NO_APP="1")
        self.assertEqual(result.returncode, 1)
        self.assertIn(f"no app record for {BUNDLE_ID}", result.stderr)
        self.assertIn("Nothing was archived or uploaded", result.stderr)
        self.assertEqual(self.box.calls(), ["asc check"])
        self.assertEqual(self.box.release_dirs(), [])

    def test_a_failed_check_stops_before_anything_is_built(self):
        result = self.box.script("archive.sh", STUB_CHECK_FAILS="1")
        self.assertEqual(result.returncode, 1)
        self.assertIn("asc.py check failed", result.stderr)
        self.assertEqual(self.box.calls(), ["asc check"])

    def test_the_export_signs_through_the_apple_account_first(self):
        result = self.box.script("archive.sh", "ios")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        exports = self.calls_with("-exportArchive")
        self.assertEqual(len(exports), 1)
        self.assertNotIn("-authenticationKeyPath", exports[0])
        self.assertIn("-allowProvisioningUpdates", exports[0])
        self.assertIn("ios: signed through the Apple Account in Xcode", result.stdout)

    def test_the_export_falls_back_to_the_key(self):
        result = self.box.script("archive.sh", "ios", STUB_ACCOUNT_FAILS="1")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        exports = self.calls_with("-exportArchive")
        self.assertEqual(len(exports), 2)
        self.assertNotIn("-authenticationKeyPath", exports[0])
        self.assertIn("-authenticationKeyPath", exports[1])
        self.assertIn("ios: signed through the API key", result.stdout)

    def test_an_export_without_the_marker_is_refused(self):
        # Xcode ignoring the option would leave a package that could reach external testers: the script stops.
        result = self.box.script("archive.sh", "ios", STUB_DROP_TF="1")
        self.assertEqual(result.returncode, 1)
        self.assertIn("lacks TFInternalTestingOnly", result.stderr)
        self.assertIn("do not upload it", result.stderr)

    def test_a_mac_export_without_its_options_is_refused(self):
        result = self.box.script("archive.sh", "macos", STUB_DROP_OPTIONS="1")
        self.assertEqual(result.returncode, 1)
        self.assertIn("can't be confirmed internal only", result.stderr)

    def test_an_archive_with_the_wrong_build_number_stops_before_any_export(self):
        result = self.box.script("archive.sh", "ios", STUB_BUILD="999")
        self.assertEqual(result.returncode, 1)
        self.assertIn("nothing was exported", result.stderr)
        self.assertEqual(self.calls_with("-exportArchive"), [])

    def test_a_reused_archive_is_read_back_again(self):
        self.assertEqual(self.box.script("archive.sh", "ios").returncode, 0)
        plist = self.build_dir() / "ios/Starhop.xcarchive/Products/Applications/Starhop.app/Info.plist"
        info = plistlib.loads(plist.read_bytes())
        info["CFBundleIdentifier"] = "com.example.other"
        plist.write_bytes(plistlib.dumps(info))
        self.box.reset_calls()
        result = self.box.script("archive.sh", "ios")
        self.assertEqual(result.returncode, 1)
        self.assertIn("reusing the archive", result.stdout)
        self.assertEqual(self.calls_with("xcodebuild"), [])

    def test_build_number_override(self):
        result = self.box.script("archive.sh", "ios", BUILD_NUMBER="58")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("CURRENT_PROJECT_VERSION=58", self.calls_with("xcodebuild archive ")[0])
        self.assertTrue(self.build_dir("58").is_dir())
        self.box.reset_calls()
        result = self.box.script("archive.sh", "ios", BUILD_NUMBER="5a")
        self.assertEqual(result.returncode, 1)
        self.assertIn("digits only", result.stderr)
        self.assertEqual(self.box.calls(), [])

    def test_an_unknown_platform_is_refused(self):
        result = self.box.script("archive.sh", "tvos")
        self.assertEqual(result.returncode, 1)
        self.assertIn("unknown platform 'tvos'", result.stderr)
        self.assertEqual(self.box.calls(), [])

    def test_a_dry_run_reads_no_key_and_touches_nothing(self):
        shutil.rmtree(self.box.home / ".appstoreconnect")
        for script in ("archive.sh", "upload-testflight.sh"):
            with self.subTest(script=script):
                result = self.box.script(script, "--dry-run")
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn("<key>testFlightInternalTestingOnly</key><true/>", result.stdout)
                self.assertIn("asc check", result.stdout)
        self.assertEqual(self.box.calls(), [])
        self.assertEqual(self.box.release_dirs(), [])

    # --- upload-testflight.sh ---------------------------------------------------------------------

    def test_a_store_build_sets_the_option_false_and_carries_no_marker(self):
        result = self.box.script("upload-testflight.sh", "--store")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIs(self.export_options("ios").get("testFlightInternalTestingOnly"), False)
        self.assertIs(self.export_options("macos").get("testFlightInternalTestingOnly"), False)
        self.assertNotIn("TFInternalTestingOnly", self.exported_info())
        self.assertEqual(len(self.calls_with("--upload-app")), 2)
        self.assertIn("store build", (self.build_dir() / "uploads.txt").read_text())
        self.assertIn("store build: yes", (self.build_dir() / "build-info.txt").read_text())
        self.assertIn("STORE build", result.stdout)
        self.assertEqual(self.calls_with("submit"), [])

    def test_a_store_dry_run_shows_the_option_false(self):
        shutil.rmtree(self.box.home / ".appstoreconnect")
        for script in ("archive.sh", "upload-testflight.sh"):
            with self.subTest(script=script):
                result = self.box.script(script, "--store", "--dry-run")
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn("<key>testFlightInternalTestingOnly</key><false/>", result.stdout)
                self.assertNotIn("<true/>", result.stdout.split("testFlightInternalTestingOnly")[1][:20])
        self.assertEqual(self.box.calls(), [])

    def test_a_store_build_refuses_every_override(self):
        for extra in (("--skip-verify", "no time"), ("--allow-branch",), ("--allow-dirty",)):
            with self.subTest(extra=extra):
                result = self.box.script("upload-testflight.sh", "--store", *extra)
                self.assertEqual(result.returncode, 1)
                self.assertIn("--store refuses", result.stderr)
        self.assertEqual(self.box.calls(), [])

    def test_a_store_build_never_sends_a_package_it_cannot_confirm(self):
        result = self.box.script("upload-testflight.sh", "--store", "macos", STUB_DROP_OPTIONS="1")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(self.calls_with("altool"), [])

    def test_an_internal_build_still_refuses_a_store_export(self):
        result = self.box.script("upload-testflight.sh", "ios")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIs(self.export_options("ios").get("testFlightInternalTestingOnly"), True)

    def test_upload_runs_every_step_in_order(self):
        result = self.box.script("upload-testflight.sh", "ios", "--all-users")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        steps = ["asc check", "xcodebuild archive ", "-exportArchive", "altool --validate-app", "altool --upload-app",
                 "asc wait-build --version 0.1.0 --build 1 --platform ios",
                 "asc testflight --version 0.1.0 --build 1 --platform ios --group Internal --all-users --notes An early test build of Starhop."]
        indexes = [self.index_of(step) for step in steps]
        self.assertEqual(indexes, sorted(indexes), self.box.calls())
        self.assertIn("Starhop.ipa -t ios --api-key DUMMY", self.calls_with("--upload-app")[0])
        self.assertIn("(ios, commit", (self.build_dir() / "uploads.txt").read_text())

    def test_upload_sends_both_platforms_by_default(self):
        result = self.box.script("upload-testflight.sh")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        uploads = self.calls_with("--upload-app")
        self.assertEqual(len(uploads), 2)
        self.assertIn("ios/app-store/Starhop.ipa -t ios", uploads[0])
        self.assertIn("macos/app-store/Starhop.pkg -t macos", uploads[1])
        self.assertEqual(len(self.calls_with("asc testflight")), 2)

    def test_upload_refuses_uncommitted_changes(self):
        (self.box.root / "project.yml").write_text('settings:\n  base:\n    MARKETING_VERSION: "0.1.0"\n# edited\n')
        result = self.box.script("upload-testflight.sh", "ios")
        self.assertEqual(result.returncode, 1)
        self.assertIn("uncommitted changes", result.stderr)
        self.assertEqual(self.box.calls(), [])

    def test_upload_refuses_a_commit_not_on_origin_main(self):
        self.box.commit("two, not pushed")
        result = self.box.script("upload-testflight.sh", "ios")
        self.assertEqual(result.returncode, 1)
        self.assertIn("is not on origin/main", result.stderr)
        self.assertEqual(self.box.calls(), [])

    def test_upload_without_an_app_record_stops_before_the_archive(self):
        result = self.box.script("upload-testflight.sh", STUB_NO_APP="1")
        self.assertEqual(result.returncode, 1)
        self.assertIn(f"no app record for {BUNDLE_ID}", result.stderr)
        self.assertEqual(self.box.calls(), ["asc check"])

    def test_upload_never_sends_a_package_that_could_go_external(self):
        result = self.box.script("upload-testflight.sh", "ios", STUB_DROP_TF="1")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(self.calls_with("altool"), [])
        self.assertEqual([c for c in self.box.calls() if c.startswith(("asc wait-build", "asc testflight"))], [])

    def test_validate_only_uploads_nothing(self):
        result = self.box.script("upload-testflight.sh", "--validate-only", "ios")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(len(self.calls_with("--validate-app")), 1)
        self.assertEqual(self.calls_with("--upload-app"), [])
        self.assertEqual(self.calls_with("asc wait-build"), [])

    def test_a_group_problem_does_not_stop_the_next_platform(self):
        # The API refuses to put the account holder in the group until he adds himself once.
        result = self.box.script("upload-testflight.sh", STUB_GROUP_FAILS="1")
        self.assertEqual(result.returncode, 1)
        self.assertEqual(len(self.calls_with("--upload-app")), 2)
        self.assertIn("ios: the group or What to Test; macos: the group or What to Test", result.stderr)

    # --- One run, one set of values, and a change under it stops it ---------------------------------

    STOP_HEAD = "Don't edit or commit in this checkout while a release runs. Run it again."
    STOP = "Don't edit or commit in this checkout while a release runs. Undo or commit the change, then run it again."

    def test_a_commit_while_archiving_stops_before_the_next_platform(self):
        start = self.box.git("rev-parse", "HEAD")
        result = self.box.script("upload-testflight.sh",
                                 STUB_DURING_ARCHIVE=f"echo edited >> HANDOFF.md && {COMMIT_ALL} mid-run")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        now = self.box.git("rev-parse", "HEAD")
        self.assertIn(f"ios: HEAD moved from {start[:10]} to {now[:10]} while archiving. This archive won't be "
                      f"reused. Nothing was uploaded. {self.STOP_HEAD}", result.stderr)
        self.assertEqual(len(self.calls_with("xcodebuild archive ")), 1)   # the Mac never archived
        self.assertEqual(self.calls_with("-exportArchive"), [])
        self.assertEqual(self.calls_with("altool"), [])
        self.assertIn(f"HEAD moved from {start[:10]} to {now[:10]}", (self.build_dir() / "ios/tainted.txt").read_text())
        self.assertFalse((self.build_dir() / "ios/archive-commit.txt").exists())

    def test_a_commit_during_an_upload_stops_before_the_next_platform(self):
        # iOS already has build 1, so the stop gives the command for the Mac, and since HEAD moved, the build
        # number that gets.
        result = self.box.script("upload-testflight.sh",
                                 STUB_DURING_UPLOAD=f"echo edited >> HANDOFF.md && {COMMIT_ALL} mid-run")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        uploads = self.calls_with("--upload-app")
        self.assertEqual(len(uploads), 1)
        self.assertIn("Starhop.ipa -t ios", uploads[0])
        self.assertEqual(len(self.calls_with("--validate-app")), 1)   # the Mac was never validated
        self.assertEqual(self.calls_with("--platform macos"), [])
        self.assertIn("macos: HEAD moved from", result.stderr)
        now = self.box.git("rev-parse", "HEAD")
        self.assertIn("before validating. Nothing was uploaded for macos. Already uploaded: ios. Don't edit or commit "
                      f"in this checkout while a release runs. HEAD is now {now[:10]}, a new commit, so the rest goes up "
                      "as build 2. Then run: Tools/release/upload-testflight.sh macos\n", result.stderr)
        self.assertNotIn("Run it again.", result.stderr)

    def test_an_edit_while_archiving_stops_the_run(self):
        result = self.box.script("upload-testflight.sh", "ios", STUB_DURING_ARCHIVE="echo edited >> HANDOFF.md")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("ios: files changed (HANDOFF.md) while archiving. This archive won't be reused. "
                      f"Nothing was uploaded. {self.STOP}", result.stderr)
        self.assertEqual(self.calls_with("-exportArchive"), [])
        self.assertEqual(self.calls_with("altool"), [])
        self.assertIn("files changed (HANDOFF.md)", (self.build_dir() / "ios/tainted.txt").read_text())

    def test_an_edit_before_the_upload_stops_it(self):
        result = self.box.script("upload-testflight.sh", "ios", STUB_DURING_VALIDATE="echo edited >> HANDOFF.md")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertEqual(len(self.calls_with("--validate-app")), 1)
        self.assertEqual(self.calls_with("--upload-app"), [])
        self.assertIn(f"ios: files changed (HANDOFF.md) before uploading. Nothing was uploaded. {self.STOP}",
                      result.stderr)

    def test_validate_only_stops_on_a_change_too(self):
        # A dirty start is fine for --validate-only, but a further edit is a change all the same. Only the file
        # whose changes moved is named, not one that was already dirty and stayed as it was.
        (self.box.root / "HANDOFF.md").write_text("# Handoff\nedited before the run\n")
        with open(self.box.root / "project.yml", "a") as f:
            f.write("# edited before the run\n")
        result = self.box.script("upload-testflight.sh", "--validate-only", "ios",
                                 STUB_DURING_ARCHIVE="echo more >> HANDOFF.md")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn(f"ios: files changed (HANDOFF.md) while archiving.", result.stderr)
        self.assertEqual(self.calls_with("altool"), [])
        self.assertTrue((self.box.root / "build/release/0.1.0-1-dirty/ios/tainted.txt").is_file())

    def test_an_edit_while_archiving_with_allow_dirty_only_warns(self):
        # 2026-11-16: HANDOFF.md was edited during the archive, so the upload looked in 0.1.0-40-dirty/
        # while archive.sh had written 0.1.0-40/, and it stopped with "no .ipa". With --allow-dirty the run
        # goes on in the folder it started with.
        result = self.box.script("upload-testflight.sh", "ios", "--allow-dirty",
                                 STUB_DURING_ARCHIVE="echo edited >> HANDOFF.md")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn("ignoring the STARHOP_RUN_* values", result.stdout)   # archive.sh joined this run
        self.assertEqual(self.box.release_dirs(), [self.build_dir()])
        uploads = self.calls_with("--upload-app")
        self.assertEqual(len(uploads), 1)
        self.assertIn("build/release/0.1.0-1/ios/app-store/Starhop.ipa -t ios", uploads[0])
        self.assertTrue((self.build_dir() / "ios/tainted.txt").is_file())
        self.assertFalse((self.build_dir() / "ios/archive-commit.txt").exists())
        self.assertIn("ios: warning: files changed (HANDOFF.md) while archiving. Going on because of "
                      "--allow-dirty. This archive won't be reused.", result.stdout)
        self.assertIn("ios: warning: files changed (HANDOFF.md) before validating.", result.stdout)

    def test_a_commit_while_archiving_with_allow_branch_only_warns(self):
        # Each archive commits an edit, so HEAD is at 2 commits after the iOS archive and 3 after the Mac's.
        start = self.box.git("rev-parse", "HEAD")
        result = self.box.script("upload-testflight.sh", "--allow-branch",
                                 STUB_DURING_ARCHIVE=f"echo edited >> HANDOFF.md && {COMMIT_ALL} mid-run")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(self.box.git("rev-list", "--count", "HEAD"), "3")
        archives = self.calls_with("xcodebuild archive ")
        self.assertEqual(len(archives), 2)
        for call in archives:
            self.assertIn("CURRENT_PROJECT_VERSION=1 ", call + " ")
        uploads = self.calls_with("--upload-app")
        self.assertEqual(len(uploads), 2)
        for call in uploads:
            self.assertIn("build/release/0.1.0-1/", call)
        self.assertEqual(self.box.release_dirs(), [self.build_dir()])
        self.assertEqual(len(self.calls_with("asc wait-build --version 0.1.0 --build 1 ")), 2)
        self.assertIn(f"commit {start}\n", (self.build_dir() / "build-info.txt").read_text())
        self.assertEqual((self.build_dir() / "uploads.txt").read_text().count(f"commit {start[:10]})"), 2)
        for platform in ("ios", "macos"):
            self.assertTrue((self.build_dir() / platform / "tainted.txt").is_file())
            self.assertIn(f"{platform}: warning: HEAD moved from {start[:10]} to ", result.stdout)
        self.assertIn("Going on because of --allow-branch. This archive won't be reused.", result.stdout)

    def test_a_dirty_start_keeps_its_folder_when_the_edit_is_committed_while_archiving(self):
        (self.box.root / "HANDOFF.md").write_text("# Handoff\nedited before the run\n")
        result = self.box.script("upload-testflight.sh", "ios", "--allow-dirty", "--allow-branch",
                                 STUB_DURING_ARCHIVE=f"{COMMIT_ALL} mid-run")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        dirty = self.box.root / "build/release/0.1.0-1-dirty"
        self.assertEqual(self.box.release_dirs(), [dirty])
        self.assertIn("build/release/0.1.0-1-dirty/ios/app-store/Starhop.ipa", self.calls_with("--upload-app")[0])
        self.assertIn("uncommitted changes: yes", (dirty / "build-info.txt").read_text())
        self.assertIn("and files changed (HANDOFF.md) while archiving. Going on because of --allow-branch "
                      "and --allow-dirty.", result.stdout)

    def test_the_upload_reuses_an_archive_of_the_same_clean_commit(self):
        self.assertEqual(self.box.script("archive.sh", "ios").returncode, 0)
        self.box.reset_calls()
        result = self.box.script("upload-testflight.sh", "ios")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("ios: reusing the archive of this build", result.stdout)
        self.assertEqual(self.calls_with("xcodebuild archive "), [])
        self.assertIn("build/release/0.1.0-1/ios/app-store/Starhop.ipa", self.calls_with("--upload-app")[0])

    def test_a_tainted_archive_is_never_reused(self):
        first = self.box.script("archive.sh", "ios", STUB_DURING_ARCHIVE="echo edited >> HANDOFF.md")
        self.box.git("checkout", "--", "HANDOFF.md")   # the same clean commit as that archive's start
        self.box.reset_calls()
        result = self.box.script("upload-testflight.sh", "ios")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(len(self.calls_with("xcodebuild archive ")), 1)
        self.assertNotIn("reusing the archive of this build", result.stdout)
        self.assertIn("ios: not reusing the archive there: HEAD or a file changed while it was made",
                      result.stdout)
        self.assertEqual(first.returncode, 1, first.stdout + first.stderr)
        self.assertFalse((self.build_dir() / "ios/tainted.txt").exists())   # the new archive is clean
        self.assertEqual((self.build_dir() / "ios/archive-commit.txt").read_text().strip(),
                         self.box.git("rev-parse", "HEAD"))

    def test_an_archive_of_another_commit_with_the_same_build_number_is_not_reused(self):
        self.assertEqual(self.box.script("archive.sh", "ios", BUILD_NUMBER="5").returncode, 0)
        self.box.git("commit", "-q", "--allow-empty", "-m", "two")
        self.box.git("push", "-q", "origin", "main")
        self.box.reset_calls()
        result = self.box.script("upload-testflight.sh", "ios", BUILD_NUMBER="5")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertEqual(len(self.calls_with("xcodebuild archive ")), 1)
        self.assertNotIn("reusing the archive of this build", result.stdout)
        head = self.box.git("rev-parse", "HEAD")
        self.assertIn(f"ios: not reusing the archive there: it isn't recorded as commit {head[:10]}", result.stdout)
        self.assertEqual((self.build_dir("5") / "ios/archive-commit.txt").read_text().strip(), head)

    def test_run_values_left_in_the_environment_are_ignored(self):
        # archive.sh takes STARHOP_RUN_* only from the upload that started it. Values another process
        # exported, or a folder that doesn't fit the version and build, are left over or wrong: it decides
        # its own, as it does when run on its own.
        stale = {"STARHOP_RUN_VERSION": "9.9.9", "STARHOP_RUN_BUILD": "77", "STARHOP_RUN_COMMIT": "0" * 40,
                 "STARHOP_RUN_CLEAN": "1", "STARHOP_RUN_DIR": str(self.box.root / "build/release/9.9.9-77"),
                 "STARHOP_RUN_TREE": "", "STARHOP_RUN_CHANGES": "",
                 "STARHOP_RUN_ALLOW_DIRTY": "1", "STARHOP_RUN_ALLOW_BRANCH": "1"}
        cases = {
            "another process's run": dict(stale, STARHOP_RUN_OWNER="1"),
            "a folder that doesn't fit": dict(stale, STARHOP_RUN_OWNER=str(os.getpid()),
                                              STARHOP_RUN_DIR=str(self.build_dir())),
        }
        head = self.box.git("rev-parse", "HEAD")
        for name, env in cases.items():
            with self.subTest(name):
                shutil.rmtree(self.box.root / "build", ignore_errors=True)
                self.box.reset_calls()
                result = self.box.script("archive.sh", "ios", **env)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                archives = self.calls_with("xcodebuild archive ")
                self.assertEqual(len(archives), 1)
                self.assertIn("MARKETING_VERSION=0.1.0 CURRENT_PROJECT_VERSION=1", archives[0])
                self.assertEqual(self.box.release_dirs(), [self.build_dir()])
                self.assertIn(f"commit {head}\n", (self.build_dir() / "build-info.txt").read_text())
                self.assertIn("ignoring the STARHOP_RUN_* values in the environment", result.stdout)
    # --- Untracked files under App/, Widgets/ and Packages/ -----------------------------------------

    def test_an_untracked_source_under_app_makes_the_upload_refuse(self):
        # The app target compiles every file in App/, committed or not, so this build wouldn't match its commit.
        (self.box.root / "App/New.swift").write_text("struct New {}\n")
        result = self.box.script("upload-testflight.sh", "ios")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("there are uncommitted changes (App/New.swift); commit them, or pass --allow-dirty",
                      result.stderr)
        self.assertEqual(self.box.calls(), [])

    def test_an_untracked_source_under_widgets_makes_the_upload_refuse(self):
        # The widget extension compiles every file in Widgets/, and the app compiles Widgets/Shared.
        (self.box.root / "Widgets/Shared").mkdir(parents=True)
        (self.box.root / "Widgets/Shared/New.swift").write_text("struct New {}\n")
        result = self.box.script("upload-testflight.sh", "ios")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("there are uncommitted changes (Widgets/Shared/New.swift); commit them, or pass "
                      "--allow-dirty", result.stderr)
        self.assertEqual(self.box.calls(), [])

    def test_an_untracked_source_at_the_start_makes_archive_use_the_dirty_folder(self):
        (self.box.root / "App/New.swift").write_text("struct New {}\n")
        result = self.box.script("archive.sh", "ios")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        dirty = self.box.root / "build/release/0.1.0-1-dirty"
        self.assertEqual(self.box.release_dirs(), [dirty])
        self.assertIn("warning: uncommitted changes (App/New.swift)", result.stdout)
        self.assertFalse((dirty / "ios/archive-commit.txt").exists())   # never reused as a clean commit
        self.assertIn("with uncommitted changes", self.box.script("version.sh").stdout)

    def test_a_new_package_source_while_archiving_stops_and_taints(self):
        new = "Packages/StarhopCore/Sources/StarhopCore/New.swift"
        result = self.box.script("upload-testflight.sh", "ios", STUB_DURING_ARCHIVE=f"echo 'struct New {{}}' > {new}")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn(f"ios: files changed ({new}) while archiving. This archive won't be reused. Nothing was "
                      f"uploaded. {self.STOP}", result.stderr)
        self.assertIn(f"files changed ({new})", (self.build_dir() / "ios/tainted.txt").read_text())
        self.assertFalse((self.build_dir() / "ios/archive-commit.txt").exists())
        self.assertEqual(self.calls_with("-exportArchive"), [])
        self.assertEqual(self.calls_with("altool"), [])

    def test_untracked_files_elsewhere_and_ignored_outputs_do_not_stop_the_run(self):
        # Drafts outside App/, Widgets/ and Packages/ aren't built, and git ignores the generated project, Info.plist,
        # .build/ and .swiftpm/ that the tools leave inside them.
        result = self.box.script("upload-testflight.sh",
                                 STUB_DURING_ARCHIVE="echo draft > notes.md && mkdir -p docs && echo draft > docs/plan.md",
                                 STUB_DURING_UPLOAD="echo more >> notes.md")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertNotIn("warning", result.stdout)
        self.assertEqual(len(self.calls_with("--upload-app")), 2)
        self.assertEqual(self.box.release_dirs(), [self.build_dir()])
        head = self.box.git("rev-parse", "HEAD")
        for platform in ("ios", "macos"):
            self.assertFalse((self.build_dir() / platform / "tainted.txt").exists())
            self.assertEqual((self.build_dir() / platform / "archive-commit.txt").read_text().strip(), head)
        for made in ("notes.md", "App/Supporting/Info.plist", "Starhop.xcodeproj/project.pbxproj",
                     "Packages/StarhopCore/.build", "Packages/StarhopCore/.swiftpm"):
            self.assertTrue((self.box.root / made).exists(), made)
        self.assertEqual(self.box.untracked("App", "Packages"), [])
        self.assertEqual(self.box.untracked(), ["docs/plan.md", "notes.md"])

    def test_an_untracked_source_whose_content_changes_stops_the_run(self):
        # A dirty start is fine for --validate-only. The file keeps its name; only what's in it changes.
        (self.box.root / "App/Draft.swift").write_text("struct Draft {}\n")
        result = self.box.script("upload-testflight.sh", "--validate-only", "ios",
                                 STUB_DURING_ARCHIVE="echo '// more' >> App/Draft.swift")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn(f"ios: files changed (App/Draft.swift) while archiving. This archive won't be reused. Nothing "
                      f"was uploaded. {self.STOP}", result.stderr)
        self.assertTrue((self.box.root / "build/release/0.1.0-1-dirty/ios/tainted.txt").is_file())
        self.assertEqual(self.calls_with("altool"), [])

    # --- A stop after a platform went up ------------------------------------------------------------

    def test_a_stop_after_one_upload_gives_the_command_for_the_rest(self):
        # iOS already has build 1, and App Store Connect would refuse it again, so "run it again" is wrong.
        result = self.box.script("upload-testflight.sh", STUB_DURING_UPLOAD="echo edited >> HANDOFF.md")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertEqual(len(self.calls_with("--upload-app")), 1)
        self.assertIn("macos: files changed (HANDOFF.md) before validating. Nothing was uploaded for macos. Already "
                      "uploaded: ios. Don't edit or commit in this checkout while a release runs. Undo or commit the "
                      "change, then run: Tools/release/upload-testflight.sh macos\n", result.stderr)
        self.assertNotIn("Run it again.", result.stderr)
        self.assertNotIn("HEAD is now", result.stderr)   # the same commit, so the same build number

    def test_the_command_for_the_rest_keeps_the_run_options(self):
        result = self.box.script("upload-testflight.sh", "macos", "--no-wait", "--group", "QA team", "ios",
                                 "--notes", "It's new.", BUILD_NUMBER="7",
                                 STUB_DURING_UPLOAD="echo edited >> HANDOFF.md")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("Starhop.pkg -t macos", self.calls_with("--upload-app")[0])
        self.assertIn("ios: files changed (HANDOFF.md) before validating. Nothing was uploaded for ios. Already "
                      "uploaded: macos.", result.stderr)
        self.assertIn("then run: BUILD_NUMBER=7 Tools/release/upload-testflight.sh --no-wait --group 'QA team' "
                      "--notes 'It'\\''s new.' ios\n", result.stderr)

    def test_a_failed_validation_after_one_upload_gives_the_command_for_the_rest(self):
        # The first validation passes and the second fails, so iOS is up and the Mac isn't.
        result = self.box.script("upload-testflight.sh",
                                 STUB_DURING_VALIDATE="[ ! -f .validated-once ] && touch .validated-once")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertEqual(len(self.calls_with("--upload-app")), 1)
        self.assertIn("macos: validation failed; the full log is ", result.stderr)
        self.assertIn(". Already uploaded: ios. Once it is fixed, run: Tools/release/upload-testflight.sh macos\n",
                      result.stderr)
        self.assertNotIn("Run it again.", result.stderr)

    def test_a_failed_first_validation_gives_no_resume_command(self):
        result = self.box.script("upload-testflight.sh", "ios", STUB_DURING_VALIDATE="false")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("ios: validation failed; the full log is ", result.stderr)
        self.assertNotIn("Once it is fixed", result.stderr)
        self.assertEqual(self.calls_with("--upload-app"), [])

    # --- archive.sh on its own ----------------------------------------------------------------------

    def test_archive_on_its_own_stops_without_mentioning_uploads(self):
        # It never uploads, so a stop says what happened to the archives instead.
        result = self.box.script("archive.sh", "ios", STUB_DURING_ARCHIVE="echo edited >> HANDOFF.md")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("ios: files changed (HANDOFF.md) while archiving. The ios archive is marked tainted and won't "
                      f"be reused; it wasn't exported. {self.STOP}", result.stderr)
        self.assertNotIn("upload", (result.stdout + result.stderr).lower())
        self.assertTrue((self.build_dir() / "ios/tainted.txt").is_file())

        self.box.git("checkout", "--", "HANDOFF.md")
        shutil.rmtree(self.box.root / "build")
        self.box.reset_calls()
        result = self.box.script("archive.sh", STUB_DURING_EXPORT="echo edited >> HANDOFF.md")
        self.assertEqual(result.returncode, 1, result.stdout + result.stderr)
        self.assertIn("macos: files changed (HANDOFF.md) before archiving. No macos archive was made in this run. "
                      f"Archived and exported: ios. {self.STOP}", result.stderr)
        self.assertNotIn("upload", (result.stdout + result.stderr).lower())
        self.assertEqual(len(self.calls_with("xcodebuild archive ")), 1)
        self.assertTrue((self.build_dir() / "ios/archive-commit.txt").is_file())   # made before the edit

    def test_archive_on_its_own_with_allow_dirty_or_allow_branch_only_warns(self):
        cases = {"--allow-dirty": ("echo edited >> HANDOFF.md", "files changed (HANDOFF.md)"),
                 "--allow-branch": (f"echo edited >> HANDOFF.md && {COMMIT_ALL} mid-run", "HEAD moved from ")}
        for flag, (edit, change) in cases.items():
            with self.subTest(flag):
                self.box.git("checkout", "--", "HANDOFF.md")   # a clean start each time
                shutil.rmtree(self.box.root / "build", ignore_errors=True)
                result = self.box.script("archive.sh", "ios", flag, STUB_DURING_ARCHIVE=edit)
                self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
                self.assertIn(f"ios: warning: {change}", result.stdout)
                self.assertIn(f"while archiving. Going on because of {flag}. This archive won't be reused.",
                              result.stdout)
                self.assertTrue((self.build_dir() / "ios/tainted.txt").is_file())
                self.assertFalse((self.build_dir() / "ios/archive-commit.txt").exists())
                self.assertTrue((self.build_dir() / "ios/app-store/Starhop.ipa").is_file())
                self.assertNotIn("upload", (result.stdout + result.stderr).lower())


if __name__ == "__main__":
    unittest.main()

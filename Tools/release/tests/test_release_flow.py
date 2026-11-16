"""The real archive.sh and upload-testflight.sh, run in a sandbox repo against stub xcodebuild, xcrun and asc.

What these hold: nothing is built before the app record is found; every export is internal testing only and
read back before it can be validated or uploaded; the export signs through the Apple Account first and the
key second; the guards refuse uncommitted changes and commits that aren't on origin/main; a dry run touches
nothing; a run keeps the version, build number, commit and folder it started with, even when an edit or a
commit lands while it archives. The stubs record what they were asked, so the commands that really reached
them are read here."""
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
                         "build/DerivedData-release ", "-allowProvisioningUpdates", "MARKETING_VERSION=0.1.0",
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

    # --- One run, one set of values -------------------------------------------------------------

    def test_the_upload_finds_its_package_when_the_tree_goes_dirty_while_archiving(self):
        # 2026-11-16: HANDOFF.md was edited during the archive, so the upload looked in 0.1.0-40-dirty/
        # while archive.sh had written 0.1.0-40/, and it stopped with "no .ipa". Nothing went up.
        result = self.box.script("upload-testflight.sh", "ios", STUB_DURING_ARCHIVE="echo edited >> HANDOFF.md")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("edited", (self.box.root / "HANDOFF.md").read_text())
        self.assertEqual(self.box.release_dirs(), [self.build_dir()])
        uploads = self.calls_with("--upload-app")
        self.assertEqual(len(uploads), 1)
        self.assertIn("build/release/0.1.0-1/ios/app-store/Starhop.ipa -t ios", uploads[0])
        self.assertIn("ios: warning: tracked files changed while archiving", result.stdout)
        self.assertIn("(ios, commit", (self.build_dir() / "uploads.txt").read_text())

    def test_a_commit_that_lands_while_archiving_changes_nothing_in_the_run(self):
        # Each archive commits an edit, so HEAD is at 2 commits after the iOS archive and 3 after the Mac's.
        start = self.box.git("rev-parse", "HEAD")
        result = self.box.script("upload-testflight.sh",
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
        self.assertIn("ios: warning: HEAD moved to", result.stdout)
        self.assertIn("macos: warning: HEAD moved to", result.stdout)

    def test_a_dirty_start_keeps_its_folder_when_the_edit_is_committed_while_archiving(self):
        (self.box.root / "HANDOFF.md").write_text("# Handoff\nedited before the run\n")
        result = self.box.script("upload-testflight.sh", "ios", "--allow-dirty",
                                 STUB_DURING_ARCHIVE=f"{COMMIT_ALL} mid-run")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        dirty = self.box.root / "build/release/0.1.0-1-dirty"
        self.assertEqual(self.box.release_dirs(), [dirty])
        self.assertIn("build/release/0.1.0-1-dirty/ios/app-store/Starhop.ipa", self.calls_with("--upload-app")[0])
        self.assertIn("uncommitted changes: yes", (dirty / "build-info.txt").read_text())

    def test_the_upload_reuses_an_archive_of_the_same_clean_commit(self):
        self.assertEqual(self.box.script("archive.sh", "ios").returncode, 0)
        self.box.reset_calls()
        result = self.box.script("upload-testflight.sh", "ios")
        self.assertEqual(result.returncode, 0, result.stdout + result.stderr)
        self.assertIn("ios: reusing the archive of this build", result.stdout)
        self.assertEqual(self.calls_with("xcodebuild archive "), [])
        self.assertIn("build/release/0.1.0-1/ios/app-store/Starhop.ipa", self.calls_with("--upload-app")[0])


if __name__ == "__main__":
    unittest.main()

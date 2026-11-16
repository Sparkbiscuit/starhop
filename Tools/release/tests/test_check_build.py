"""check-build.py on synthetic apps and exports: the read-back that stands between an export and Apple."""
import plistlib
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path

CHECK = Path(__file__).resolve().parents[1] / "check-build.py"
BUNDLE_ID = "com.christoforakis.starhop"


def run(*args):
    return subprocess.run([sys.executable, "-I", str(CHECK), *map(str, args)], text=True, capture_output=True)


class CheckBuildTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory(prefix="starhop-check-build-")
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name)

    def ipa(self, *, marker=True, bundle=BUNDLE_ID, build="57", options=True):
        info = {"CFBundleIdentifier": bundle, "CFBundleVersion": build}
        if marker:
            info["TFInternalTestingOnly"] = True
        path = self.dir / "Starhop.ipa"
        with zipfile.ZipFile(path, "w") as z:
            z.writestr("Payload/Starhop.app/Info.plist", plistlib.dumps(info))
        if options is not None:
            (self.dir / "ExportOptions.plist").write_bytes(plistlib.dumps({"testFlightInternalTestingOnly": options}))
        return path

    def export(self, package, build="57"):
        return run("export", package, "--bundle-id", BUNDLE_ID, "--build", build)

    def test_a_good_ipa_passes(self):
        result = self.export(self.ipa())
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("internal testing only", result.stdout)

    def test_an_ipa_without_the_marker_fails(self):
        result = self.export(self.ipa(marker=False))
        self.assertEqual(result.returncode, 1)
        self.assertIn("lacks TFInternalTestingOnly", result.stderr)

    def test_options_with_the_flag_off_fail(self):
        self.assertEqual(self.export(self.ipa(options=False)).returncode, 1)

    def test_another_apps_ipa_or_build_fails(self):
        self.assertEqual(self.export(self.ipa(bundle="com.example.other")).returncode, 1)
        self.assertEqual(self.export(self.ipa(), build="58").returncode, 1)

    def test_a_pkg_needs_its_export_options(self):
        pkg = self.dir / "Starhop.pkg"
        pkg.write_bytes(b"xar!")
        self.assertEqual(self.export(pkg).returncode, 1)
        (self.dir / "ExportOptions.plist").write_bytes(plistlib.dumps({"testFlightInternalTestingOnly": True}))
        self.assertEqual(self.export(pkg).returncode, 0)

    def test_a_mac_app_is_read_from_contents(self):
        contents = self.dir / "Starhop.app/Contents"
        contents.mkdir(parents=True)
        (contents / "Info.plist").write_bytes(plistlib.dumps(
            {"CFBundleIdentifier": BUNDLE_ID, "CFBundleShortVersionString": "0.1.0", "CFBundleVersion": "57"}))
        app = self.dir / "Starhop.app"
        good = run("app", app, "--bundle-id", BUNDLE_ID, "--version", "0.1.0", "--build", "57")
        self.assertEqual(good.returncode, 0, good.stderr)
        bad = run("app", app, "--bundle-id", BUNDLE_ID, "--version", "0.2.0", "--build", "57")
        self.assertEqual(bad.returncode, 1)
        self.assertIn("CFBundleShortVersionString", bad.stderr)


if __name__ == "__main__":
    unittest.main()

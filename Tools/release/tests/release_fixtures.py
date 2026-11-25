"""A sandbox repo that runs the real Tools/release scripts against stub xcodebuild, xcodegen, xcrun and asc.

Nothing here builds, signs, uploads, reaches Apple or reads a real key: the sandbox has its own HOME with
dummy key files, its own origin (a bare repo beside it), and a PATH that starts with stubs that record what
they were asked to do. asc.py is swapped for a stub that answers `check` with a made-up app ID.

The sandbox has the real repo's .gitignore and a small App/ and Packages/ like the real ones. The stubs leave
what the real tools leave there (the generated project and Info.plist, a package's .build/ and .swiftpm/), so
every run also shows that git ignores them and the release scripts don't count them as changes."""
import os
import shutil
import stat
import subprocess
import tempfile
from pathlib import Path

RELEASE = Path(__file__).resolve().parents[1]
REPO_GITIGNORE = RELEASE.parents[1] / ".gitignore"
PACKAGE = "Packages/StarhopCore"   # a local package in the sandbox, as in the real repo
BUNDLE_ID = "com.christoforakis.starhop"
APP_ID = "6800000001"   # made up; the stub's answer to `asc check`
GIT_IDENTITY = ["-c", "user.name=t", "-c", "user.email=t@example.com", "-c", "commit.gpgsign=false"]
COMMIT_ALL = "git " + " ".join(GIT_IDENTITY) + " commit -q -am"   # + a message, for the STUB_DURING_* hooks

STUB_XCODEBUILD = r'''#!/usr/bin/env python3
"""Stands in for xcodebuild: archive makes a fake archive, -exportArchive makes a fake export.
Env: STUB_LOG (where each call is recorded), STUB_BUILD (force the archived CFBundleVersion),
STUB_DROP_TF (an .ipa export leaves the marker out), STUB_DROP_OPTIONS (no ExportOptions.plist),
STUB_ACCOUNT_FAILS (an export without the API key fails, as when Xcode's account session is gone),
STUB_DURING_ARCHIVE and STUB_DURING_EXPORT (a shell command run in the repo while it archives or exports, to
edit or commit as a person might). An archive leaves .build/ and .swiftpm/ in the local package, as the real
one can; git ignores both."""
import os, plistlib, shutil, subprocess, sys, zipfile
from pathlib import Path

args = sys.argv[1:]
with open(os.environ["STUB_LOG"], "a") as f:
    f.write("xcodebuild " + " ".join(args) + "\n")
settings = dict(a.split("=", 1) for a in args if "=" in a and not a.startswith("-"))
flag = lambda name: args[args.index(name) + 1]
if args[0] == "archive":
    archive = Path(flag("-archivePath"))
    app = archive / "Products/Applications/Starhop.app"
    root = app / "Contents" if flag("-destination") == "generic/platform=macOS" else app
    root.mkdir(parents=True)
    info = {"CFBundleIdentifier": "com.christoforakis.starhop",
            "CFBundleShortVersionString": settings["MARKETING_VERSION"],
            "CFBundleVersion": os.environ.get("STUB_BUILD", settings["CURRENT_PROJECT_VERSION"])}
    (root / "Info.plist").write_bytes(plistlib.dumps(info))
    (archive / "dSYMs/Starhop.app.dSYM").mkdir(parents=True)
    package = Path(flag("-project")).parent / "Packages/StarhopCore"
    if package.is_dir():
        for output in (".build/release/StarhopCore.swiftmodule", ".swiftpm/xcode/package.xcworkspace/contents.xcworkspacedata"):
            (package / output).parent.mkdir(parents=True, exist_ok=True)
            (package / output).write_text("generated\n")
    if os.environ.get("STUB_DURING_ARCHIVE"):
        subprocess.run(os.environ["STUB_DURING_ARCHIVE"], shell=True, check=True, cwd=Path(flag("-project")).parent)
elif args[0] == "-exportArchive":
    if os.environ.get("STUB_ACCOUNT_FAILS") and "-authenticationKeyPath" not in args:
        print("error: no signed-in account")
        sys.exit(70)
    if os.environ.get("STUB_DURING_EXPORT"):
        subprocess.run(os.environ["STUB_DURING_EXPORT"], shell=True, check=True, cwd=os.environ["STUB_REPO"])
    archive, out, options = Path(flag("-archivePath")), Path(flag("-exportPath")), Path(flag("-exportOptionsPlist"))
    out.mkdir(parents=True)
    if not os.environ.get("STUB_DROP_OPTIONS"):
        shutil.copy(options, out / "ExportOptions.plist")
    app = archive / "Products/Applications/Starhop.app"
    if (app / "Contents").is_dir():
        (out / "Starhop.pkg").write_bytes(b"xar!")
    else:
        info = plistlib.loads((app / "Info.plist").read_bytes())
        if plistlib.loads(options.read_bytes()).get("testFlightInternalTestingOnly") is True and not os.environ.get("STUB_DROP_TF"):
            info["TFInternalTestingOnly"] = True
        with zipfile.ZipFile(out / "Starhop.ipa", "w") as z:
            z.writestr("Payload/Starhop.app/Info.plist", plistlib.dumps(info))
    print("** EXPORT SUCCEEDED **")
'''

# Env: STUB_DURING_VALIDATE and STUB_DURING_UPLOAD (a shell command run in the repo during that altool
# step, to edit or commit as a person might).
STUB_XCRUN = '''#!/bin/bash
echo "xcrun $*" >> "$STUB_LOG"
case " $* " in
  *" --validate-app "*) hook="${STUB_DURING_VALIDATE:-}" ;;
  *" --upload-app "*) hook="${STUB_DURING_UPLOAD:-}" ;;
  *) hook="" ;;
esac
if [[ -n "$hook" ]]; then (cd "$STUB_REPO" && eval "$hook") || exit 1; fi
'''

# Writes what `xcodegen generate` writes in the real repo, both gitignored there: the project and the
# app's Info.plist under App/Supporting/.
STUB_XCODEGEN = '''#!/bin/bash
echo "xcodegen $*" >> "$STUB_LOG"
mkdir -p Starhop.xcodeproj App/Supporting
echo "// generated $(date +%s)" > Starhop.xcodeproj/project.pbxproj
echo "<plist><!-- generated $(date +%s) --></plist>" > App/Supporting/Info.plist
'''

STUB_ASC = f'''import os, sys
open(os.environ["STUB_LOG"], "a").write("asc " + " ".join(sys.argv[1:]) + "\\n")
if sys.argv[1:2] == ["check"]:
    if os.environ.get("STUB_NO_APP"):
        print("no app record for {BUNDLE_ID}")
        sys.exit(2)
    if os.environ.get("STUB_CHECK_FAILS"):
        print("error: cannot reach App Store Connect", file=sys.stderr)
        sys.exit(1)
    print("{APP_ID}")
if sys.argv[1:2] == ["testflight"] and os.environ.get("STUB_GROUP_FAILS"):
    print("WARNING: could not put the tester in the group")
    sys.exit(1)
'''


class Sandbox:
    """A temporary repo holding a copy of Tools/release, pushed to its own bare origin, with stub tools
    first on PATH."""

    def __init__(self):
        self._tmp = tempfile.TemporaryDirectory(prefix="starhop-release-sandbox-")
        self.base = Path(self._tmp.name).resolve()
        self.root = self.base / "repo"
        self.home = self.base / "home"
        self.bin = self.base / "bin"
        self.log = self.base / "calls.log"
        self.log.write_text("")
        shutil.copytree(RELEASE, self.root / "Tools/release",
                        ignore=shutil.ignore_patterns("tests", "__pycache__", "README.md"))
        (self.root / "Tools/release/asc.py").write_text(STUB_ASC)
        # The tests' own What to Test: the real one changes with every build.
        (self.root / "Tools/release/whats-to-test.txt").write_text("An early test build of Starhop.\n")
        (self.root / "project.yml").write_text('name: Starhop\nsettings:\n  base:\n    MARKETING_VERSION: "0.1.0"\n')
        (self.root / "HANDOFF.md").write_text("# Handoff\n")   # tracked, and edited mid-run by some tests
        # The real ignore rules, so the tests see what git ignores in the real repo, and a few tracked
        # sources where the app target and a local package look for them.
        shutil.copy(REPO_GITIGNORE, self.root / ".gitignore")
        (self.root / "App").mkdir()
        (self.root / "App/StarhopApp.swift").write_text("@main struct StarhopApp {}\n")
        (self.root / PACKAGE / "Sources/StarhopCore").mkdir(parents=True)
        (self.root / PACKAGE / "Package.swift").write_text("// swift-tools-version: 6.0\n")
        (self.root / PACKAGE / "Sources/StarhopCore/Core.swift").write_text("public struct Core {}\n")
        # A dummy key setup: the scripts only check that these files exist.
        (self.home / ".appstoreconnect/private_keys").mkdir(parents=True)
        (self.home / ".appstoreconnect/lagoonair.env").write_text("ASC_KEY_ID=DUMMY\nASC_ISSUER_ID=DUMMY\n")
        (self.home / ".appstoreconnect/private_keys/AuthKey_DUMMY.p8").write_text("not a key\n")
        self.bin.mkdir()
        for name, text in (("xcodebuild", STUB_XCODEBUILD), ("xcrun", STUB_XCRUN), ("xcodegen", STUB_XCODEGEN)):
            path = self.bin / name
            path.write_text(text)
            path.chmod(path.stat().st_mode | stat.S_IEXEC)
        self.record_by_default = True   # upload-testflight.sh refuses a commit without a verify record; see script()
        self.git("init", "-q", "-b", "main")
        self.commit("one")
        self.git("init", "-q", "--bare", "-b", "main", str(self.base / "origin.git"), cwd=self.base)
        self.git("remote", "add", "origin", str(self.base / "origin.git"))
        self.git("push", "-q", "origin", "main")

    def env(self, **extra) -> dict[str, str]:
        env = {k: v for k, v in os.environ.items()
               if not k.startswith(("STARHOP_", "BUILD_NUMBER", "ASC_", "GIT_", "STUB_"))}
        env.update(HOME=str(self.home), STUB_LOG=str(self.log), STUB_REPO=str(self.root),
                   PATH=f"{self.bin}:{os.environ['PATH']}")
        env.update(extra)
        return env

    def git(self, *args, cwd=None) -> str:
        return subprocess.run(["git", *GIT_IDENTITY, *args], cwd=cwd or self.root, env=self.env(),
                              check=True, capture_output=True, text=True).stdout.strip()

    def commit(self, message):
        self.git("add", "-A")
        self.git("commit", "-q", "--allow-empty", "-m", message)

    def write_record(self, sha: str | None = None, mode: str = "default", stages: str = "stage xcodegen pass 1s\n"):
        """A verification record for sha (HEAD by default), written by the real verify-gate.sh function."""
        sha = sha or self.git("rev-parse", "HEAD")
        stages_file = self.base / "stages.txt"
        stages_file.write_text(stages)
        subprocess.run(["bash", "-c", 'ROOT="$1"; source "$1/Tools/release/verify-gate.sh"; gate_write_record "$2" "$3" "Xcode 0" "$4"',
                        "bash", str(self.root), sha, mode, str(stages_file)], check=True, env=self.env())

    def record_file(self, sha: str | None = None) -> Path:
        return self.root / ".git/starhop-verify" / f"{sha or self.git('rev-parse', 'HEAD')}.ok"

    def script(self, name: str, *args, **env) -> subprocess.CompletedProcess:
        # The release flow tests aren't about the gate: give HEAD a passing record, unless a test turns that off.
        if name == "upload-testflight.sh" and self.record_by_default and not self.record_file().exists():
            self.write_record()
            # A tree that starts dirty (the --allow-dirty and --validate-only tests) has no record to cover it.
            if self.git("status", "--porcelain", "--untracked-files=no") or self.untracked("App", "Widgets", "Packages"):
                args = (*args, "--skip-verify", "sandbox: this test starts dirty")
        return subprocess.run([str(self.root / "Tools/release" / name), *args], text=True,
                              capture_output=True, env=self.env(**env), cwd=self.root)

    def untracked(self, *paths) -> list[str]:
        """Untracked files git doesn't ignore, as the release scripts look for them."""
        out = self.git("ls-files", "--others", "--exclude-standard", "--", *paths)
        return out.splitlines() if out else []

    def calls(self) -> list[str]:
        return self.log.read_text().splitlines()

    def reset_calls(self):
        self.log.write_text("")

    def release_dirs(self) -> list[Path]:
        folder = self.root / "build/release"
        return sorted(folder.iterdir()) if folder.is_dir() else []

    def cleanup(self):
        self._tmp.cleanup()

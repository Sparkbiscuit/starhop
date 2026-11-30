#!/usr/bin/env python3
"""Read a release build back before it goes any further. Standard library only: no key, no network.

  check-build.py app <Starhop.app> --bundle-id ID --version V --build B
  check-build.py export <Starhop.ipa|Starhop.pkg> --bundle-id ID --build B [--store]

app     The archived app's Info.plist must carry the bundle ID, marketing version and build number the
        release scripts asked for. So must each app extension in its PlugIns (the widget extension), with a
        bundle ID under the app's: App Store Connect refuses an extension whose versions differ from its
        app's.
export  The export must be for internal TestFlight only. For an .ipa, the app's Info.plist inside it must
        carry TFInternalTestingOnly (Xcode writes it when the export options set
        testFlightInternalTestingOnly, and Apple then keeps the build away from external TestFlight and
        the App Store), and the bundle ID and build number asked for. The ExportOptions.plist that Xcode
        leaves beside the package must have testFlightInternalTestingOnly on. A .pkg can only be judged by
        that ExportOptions.plist, so for a .pkg it must be there.
        With --store it's the other way round: a store build, which App Store Connect can attach to an App
        Store version (Nick's yes, 2026-11-29). The .ipa's app must not carry TFInternalTestingOnly, and the
        ExportOptions.plist must be there with testFlightInternalTestingOnly set to false, for an .ipa as
        well as a .pkg. So each mode proves the export is the kind that was asked for.

Exit 0: all good. Exit 1: a problem (each is printed on stderr). Exit 2: bad usage.
"""
import argparse
import plistlib
import sys
import zipfile
from pathlib import Path

INTERNAL_KEY = "TFInternalTestingOnly"          # in the exported app's Info.plist
OPTIONS_KEY = "testFlightInternalTestingOnly"   # in the export options


def info_plist_path(app: Path) -> Path:
    # A native macOS bundle keeps it in Contents; an iOS bundle is flat.
    return app / "Contents" / "Info.plist" if (app / "Contents").is_dir() else app / "Info.plist"


def compare(info: dict, key: str, want: str | None, what: str) -> list[str]:
    if want is None or info.get(key) == want:
        return []
    return [f"{what} {key} is {info.get(key)!r}, expected {want!r}"]


def read_info(bundle: Path) -> tuple[dict | None, list[str]]:
    plist_file = info_plist_path(bundle)
    if not plist_file.is_file():
        return None, [f"{plist_file} is missing"]
    try:
        return plistlib.loads(plist_file.read_bytes()), []
    except (plistlib.InvalidFileException, ValueError) as error:
        return None, [f"could not read {plist_file}: {error}"]


def extensions_of(app: Path) -> list[Path]:
    # Contents/PlugIns in a native macOS bundle, PlugIns in an iOS one.
    plugins = app / "Contents" / "PlugIns" if (app / "Contents").is_dir() else app / "PlugIns"
    return sorted(plugins.glob("*.appex")) if plugins.is_dir() else []


def check_app(app: Path, bundle_id: str, version: str, build: str) -> list[str]:
    if not app.is_dir() or app.suffix.lower() != ".app":
        return [f"{app} is not an .app folder"]
    info, problems = read_info(app)
    if info is None:
        return problems
    problems = (compare(info, "CFBundleIdentifier", bundle_id, "the app's")
                + compare(info, "CFBundleShortVersionString", version, "the app's")
                + compare(info, "CFBundleVersion", build, "the app's"))
    for extension in extensions_of(app):
        info, unread = read_info(extension)
        if info is None:
            problems += unread
            continue
        what = f"{extension.name}'s"
        if not str(info.get("CFBundleIdentifier", "")).startswith(bundle_id + "."):
            problems.append(f"{what} CFBundleIdentifier is {info.get('CFBundleIdentifier')!r}, expected one "
                            f"under {bundle_id}")
        problems += (compare(info, "CFBundleShortVersionString", version, what)
                     + compare(info, "CFBundleVersion", build, what))
    return problems


def check_export(package: Path, bundle_id: str, build: str, store: bool = False) -> list[str]:
    if not package.is_file() or package.suffix not in (".ipa", ".pkg"):
        return [f"{package} is not an .ipa or .pkg file"]
    if store:
        return check_store_export(package, bundle_id, build)
    problems = []
    if package.suffix == ".ipa":
        try:
            with zipfile.ZipFile(package) as z:
                names = [n for n in z.namelist() if n.count("/") == 2 and n.endswith(".app/Info.plist")]
                if len(names) != 1:
                    return [f"{package.name} should hold one app Info.plist and holds {len(names)}"]
                info = plistlib.loads(z.read(names[0]))
        except (zipfile.BadZipFile, plistlib.InvalidFileException, ValueError, KeyError) as error:
            return [f"could not read {package.name}: {error}"]
        if info.get(INTERNAL_KEY) is not True:
            problems.append(f"the exported app lacks {INTERNAL_KEY}, so it could reach external testers or "
                            "the App Store")
        problems += compare(info, "CFBundleIdentifier", bundle_id, "the exported app's")
        problems += compare(info, "CFBundleVersion", build, "the exported app's")
    options = package.parent / "ExportOptions.plist"
    if options.is_file():
        try:
            on = plistlib.loads(options.read_bytes()).get(OPTIONS_KEY) is True
        except (plistlib.InvalidFileException, ValueError) as error:
            return problems + [f"could not read {options.name}: {error}"]
        if not on:
            problems.append(f"{options.name} has {OPTIONS_KEY} off; every export must be internal testing only")
    elif package.suffix == ".pkg":
        problems.append(f"no ExportOptions.plist beside {package.name}, so a .pkg can't be confirmed internal only")
    return problems


def check_store_export(package: Path, bundle_id: str, build: str) -> list[str]:
    problems = []
    if package.suffix == ".ipa":
        info, problems = read_ipa_info(package)
        if info is None:
            return problems
        if INTERNAL_KEY in info:
            problems.append(f"the exported app carries {INTERNAL_KEY}, so App Store Connect won't let it be "
                            "attached to an App Store version")
        problems += compare(info, "CFBundleIdentifier", bundle_id, "the exported app's")
        problems += compare(info, "CFBundleVersion", build, "the exported app's")
    options = package.parent / "ExportOptions.plist"
    if not options.is_file():
        return problems + [f"no ExportOptions.plist beside {package.name}, so it can't be confirmed a store build"]
    try:
        value = plistlib.loads(options.read_bytes()).get(OPTIONS_KEY)
    except (plistlib.InvalidFileException, ValueError) as error:
        return problems + [f"could not read {options.name}: {error}"]
    if value is not False:
        problems.append(f"{options.name} has {OPTIONS_KEY} {value!r}; a store build sets it to false")
    return problems


def read_ipa_info(package: Path) -> tuple[dict | None, list[str]]:
    try:
        with zipfile.ZipFile(package) as z:
            names = [n for n in z.namelist() if n.count("/") == 2 and n.endswith(".app/Info.plist")]
            if len(names) != 1:
                return None, [f"{package.name} should hold one app Info.plist and holds {len(names)}"]
            return plistlib.loads(z.read(names[0])), []
    except (zipfile.BadZipFile, plistlib.InvalidFileException, ValueError, KeyError) as error:
        return None, [f"could not read {package.name}: {error}"]


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="mode", required=True)
    app = sub.add_parser("app")
    app.add_argument("path", type=Path)
    app.add_argument("--bundle-id", required=True)
    app.add_argument("--version", required=True)
    app.add_argument("--build", required=True)
    export = sub.add_parser("export")
    export.add_argument("path", type=Path)
    export.add_argument("--bundle-id", required=True)
    export.add_argument("--build", required=True)
    export.add_argument("--store", action="store_true",
                        help="a store build: it must NOT be internal testing only (see above)")
    args = parser.parse_args(argv)
    if args.mode == "app":
        problems = check_app(args.path, args.bundle_id, args.version, args.build)
    else:
        problems = check_export(args.path, args.bundle_id, args.build, args.store)
    for problem in problems:
        print(f"check-build: {problem}", file=sys.stderr)
    if not problems:
        extensions = extensions_of(args.path) if args.mode == "app" else []
        print(f"check-build: {args.path.name} is build {args.build} of {args.bundle_id}"
              + ((", a store build" if args.store else ", internal testing only") if args.mode == "export" else "")
              + (f", with {', '.join(e.name for e in extensions)}" if extensions else ""))
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))

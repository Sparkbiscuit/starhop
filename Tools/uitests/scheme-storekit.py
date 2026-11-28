#!/usr/bin/env python3
"""Gives the StarhopUITests scheme's test action the Run action's StoreKit configuration.

    python3 -I Tools/uitests/scheme-storekit.py [PROJECT]

XcodeGen writes a StoreKit configuration only into a scheme's launch (Run) action, and Xcode reads the test
action's own when the UI tests launch the app. Without one the app the tests launch can't load Starhop Pro's
products, and the plans screen shows no prices in the tests or the shots they take. project.yml runs this
after every `xcodegen generate` (options.postGenCommand); it's idempotent.
"""
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PROJECT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "Starhop.xcodeproj")
SCHEME = os.path.join(PROJECT, "xcshareddata", "xcschemes", "StarhopUITests.xcscheme")
REFERENCE = (
    '      <StoreKitConfigurationFileReference\n'
    '         identifier = "../../App/Supporting/Starhop.storekit">\n'
    '      </StoreKitConfigurationFileReference>\n'
)


def main():
    if not os.path.exists(SCHEME):
        print(f"scheme-storekit: no {SCHEME}", file=sys.stderr)
        return 1
    with open(SCHEME, encoding="utf-8") as f:
        text = f.read()
    start = text.find("<TestAction")
    end = text.find("</TestAction>", start)
    if start < 0 or end < 0:
        print("scheme-storekit: no TestAction in the scheme", file=sys.stderr)
        return 1
    if "StoreKitConfigurationFileReference" in text[start:end]:
        return 0
    # Just before the closing tag, at the test action's child indentation.
    line_start = text.rfind("\n", 0, end) + 1
    text = text[:line_start] + REFERENCE + text[line_start:]
    with open(SCHEME, "w", encoding="utf-8") as f:
        f.write(text)
    return 0


if __name__ == "__main__":
    sys.exit(main())

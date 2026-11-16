"""asc.py against a fake App Store Connect: no network, no token, no key.

What these hold: check prints the app ID or the no-record message with exit 2, matches the bundle ID
exactly and only reads; every other command finds the app the same way and stops the same way; the group
step makes an internal group and adds people without printing an email; What to Test is set on the build."""
import contextlib
import importlib.util
import io
import os
import tempfile
import unittest
from pathlib import Path
from unittest import mock

RELEASE = Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location("starhop_asc", RELEASE / "asc.py")
asc = importlib.util.module_from_spec(spec)
spec.loader.exec_module(asc)

BUNDLE_ID = "com.christoforakis.starhop"
APP = {"id": "6800000001", "type": "apps", "attributes": {"bundleId": BUNDLE_ID, "name": "Starhop: DJ Transition Map"}}
HOLDER = {"attributes": {"username": "holder@example.com", "firstName": "Account", "lastName": "Holder",
                         "roles": ["ACCOUNT_HOLDER", "ADMIN"]}}
OTHER = {"attributes": {"username": "other@example.com", "firstName": "Other", "lastName": "User",
                        "roles": ["DEVELOPER"]}}
VALID_BUILD = {"id": "build-1", "attributes": {"processingState": "VALID"}}


class FakeConnect:
    """Stands in for asc.get_all and asc.call, records every request and answers from canned data."""

    def __init__(self, apps=(APP,), groups=(), users=(HOLDER,), members=(), builds=(VALID_BUILD,), locs=()):
        self.apps, self.groups, self.users, self.members = list(apps), list(groups), list(users), list(members)
        self.builds, self.locs = list(builds), list(locs)
        self.requests = []

    def get_all(self, path, query=None):
        self.requests.append(("GET", path, dict(query or {}), None))
        if path == "/v1/apps":
            return list(self.apps)
        if path.startswith("/v1/apps/") and path.endswith("/betaGroups"):
            return list(self.groups)
        if path == "/v1/users":
            return list(self.users)
        if path.startswith("/v1/betaGroups/") and path.endswith("/betaTesters"):
            return list(self.members)
        if path == "/v1/betaTesters":
            return []
        raise AssertionError(f"unexpected GET {path}")

    def call(self, method, path, body=None, query=None, retries=3):
        self.requests.append((method, path, dict(query or {}), body))
        if method == "GET" and path == "/v1/builds":
            return {"data": list(self.builds)}
        if method == "GET" and path.endswith("/betaBuildLocalizations"):
            return {"data": list(self.locs)}
        if method == "POST" and path == "/v1/betaGroups":
            return {"data": {"id": "group-1"}}
        if method in ("POST", "PATCH"):
            return {}
        raise AssertionError(f"unexpected {method} {path}")

    def writes(self):
        return [r for r in self.requests if r[0] != "GET"]


class AscTests(unittest.TestCase):
    def setUp(self):
        asc._app["id"] = None
        home = tempfile.TemporaryDirectory(prefix="starhop-asc-home-")
        self.addCleanup(home.cleanup)
        # Belt and braces: a HOME with no key in it, and a token minter that fails the test if reached.
        patches = [mock.patch.dict(os.environ, {"HOME": home.name}),
                   mock.patch.object(asc, "mint_token", side_effect=AssertionError("tried to make a token"))]
        for p in patches:
            p.start()
            self.addCleanup(p.stop)

    def run_asc(self, fake, *argv):
        out = io.StringIO()
        code = 0
        with mock.patch.object(asc, "get_all", fake.get_all), mock.patch.object(asc, "call", fake.call), \
                contextlib.redirect_stdout(out), contextlib.redirect_stderr(io.StringIO()):
            try:
                asc.main(list(argv))
            except SystemExit as stop:
                code = stop.code if isinstance(stop.code, int) else 1
        return code, out.getvalue()

    def test_check_prints_the_app_id(self):
        fake = FakeConnect()
        self.assertEqual(self.run_asc(fake, "check"), (0, "6800000001\n"))
        self.assertEqual(fake.requests, [("GET", "/v1/apps", {"filter[bundleId]": BUNDLE_ID}, None)])

    def test_check_without_a_record_says_so_and_exits_2(self):
        fake = FakeConnect(apps=())
        self.assertEqual(self.run_asc(fake, "check"), (2, f"no app record for {BUNDLE_ID}\n"))
        self.assertEqual(fake.writes(), [])

    def test_check_matches_the_bundle_id_exactly(self):
        near = {"id": "6800000002", "attributes": {"bundleId": BUNDLE_ID + ".widget"}}
        self.assertEqual(self.run_asc(FakeConnect(apps=(near,)), "check"), (2, f"no app record for {BUNDLE_ID}\n"))
        self.assertEqual(self.run_asc(FakeConnect(apps=(near, APP)), "check")[1], "6800000001\n")

    def test_every_command_stops_the_same_way_without_a_record(self):
        for argv in (("builds",), ("group", "--all-users"),
                     ("wait-build", "--version", "0.1.0", "--build", "1", "--platform", "macos"),
                     ("testflight", "--version", "0.1.0", "--build", "1", "--notes", "Try it.")):
            with self.subTest(argv=argv):
                asc._app["id"] = None
                fake = FakeConnect(apps=())
                self.assertEqual(self.run_asc(fake, *argv), (2, f"no app record for {BUNDLE_ID}\n"))
                self.assertEqual(fake.writes(), [])

    def test_group_makes_an_internal_group_with_every_user_and_prints_no_email(self):
        fake = FakeConnect(users=(HOLDER, OTHER))
        code, out = self.run_asc(fake, "group", "--all-users")
        self.assertEqual(code, 0, out)
        made = [r for r in fake.writes() if r[1] == "/v1/betaGroups"]
        self.assertEqual(len(made), 1)
        data = made[0][3]["data"]
        self.assertEqual(data["attributes"], {"name": "Internal", "isInternalGroup": True, "hasAccessToAllBuilds": True,
                                              "publicLinkEnabled": False, "feedbackEnabled": True})
        self.assertEqual(data["relationships"]["app"]["data"]["id"], "6800000001")
        added = sorted(r[3]["data"]["attributes"]["email"] for r in fake.writes() if r[1] == "/v1/betaTesters")
        self.assertEqual(added, ["holder@example.com", "other@example.com"])
        self.assertNotIn("@", out)

    def test_group_without_all_users_adds_only_the_account_holder(self):
        fake = FakeConnect(groups=({"id": "g", "attributes": {"name": "Internal", "isInternalGroup": True}},),
                           users=(HOLDER, OTHER))
        code, out = self.run_asc(fake, "group")
        self.assertEqual(code, 0, out)
        self.assertIn("Group 'Internal': exists", out)
        added = [r[3]["data"]["attributes"]["email"] for r in fake.writes() if r[1] == "/v1/betaTesters"]
        self.assertEqual(added, ["holder@example.com"])

    def test_an_external_group_with_the_same_name_is_refused(self):
        fake = FakeConnect(groups=({"id": "g", "attributes": {"name": "Internal", "isInternalGroup": False}},))
        self.assertEqual(self.run_asc(fake, "group")[0], 1)
        self.assertEqual(fake.writes(), [])

    def test_what_to_test_is_set_on_the_build(self):
        fake = FakeConnect(groups=({"id": "g", "attributes": {"name": "Internal", "isInternalGroup": True}},),
                           members=({"attributes": {"email": "holder@example.com"}},))
        code, out = self.run_asc(fake, "testflight", "--version", "0.1.0", "--build", "1", "--platform", "macos",
                                 "--notes", "  Try the map.  ")
        self.assertEqual(code, 0, out)
        builds = [r for r in fake.requests if r[1] == "/v1/builds"]
        self.assertEqual(builds[0][2]["filter[preReleaseVersion.platform]"], "MAC_OS")
        self.assertEqual(builds[0][2]["filter[app]"], "6800000001")
        posted = [r for r in fake.writes() if r[1] == "/v1/betaBuildLocalizations"]
        self.assertEqual(posted[0][3]["data"]["attributes"], {"locale": "en-US", "whatsNew": "Try the map."})
        self.assertIn("What to Test: set", out)

    def test_what_to_test_updates_an_existing_localization(self):
        fake = FakeConnect(groups=({"id": "g", "attributes": {"name": "Internal", "isInternalGroup": True}},),
                           members=({"attributes": {"email": "holder@example.com"}},),
                           locs=({"id": "loc-1", "attributes": {"locale": "en-US"}},))
        code, out = self.run_asc(fake, "testflight", "--version", "0.1.0", "--build", "1", "--notes", "Again.")
        self.assertEqual(code, 0, out)
        patched = [r for r in fake.writes() if r[0] == "PATCH"]
        self.assertEqual(patched[0][1], "/v1/betaBuildLocalizations/loc-1")
        self.assertEqual(patched[0][3]["data"]["attributes"], {"whatsNew": "Again."})

    def test_only_ios_and_macos(self):
        self.assertEqual(set(asc.PLATFORMS), {"ios", "macos"})
        fake = FakeConnect()
        tvos = ("wait-build", "--version", "0.1.0", "--build", "1", "--platform", "tvos")
        self.assertEqual(self.run_asc(fake, *tvos)[0], 2)  # argparse refuses the choice
        self.assertEqual(fake.requests, [])
        self.assertEqual([n for n in dir(asc) if "gc_" in n or "gamecenter" in n.lower() or "device" in n], [])


if __name__ == "__main__":
    unittest.main()

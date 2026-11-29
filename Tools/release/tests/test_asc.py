"""asc.py against a fake App Store Connect: no network, no token, no key.

What these hold: check prints the app ID or the no-record message with exit 2, matches the bundle ID
exactly and only reads; every other command finds the app the same way and stops the same way; the group
step makes an internal group and adds people without printing an email; What to Test is set on the build;
feedback lists TestFlight feedback and saves crash logs, never asking for, printing or saving a tester's
email or name; metadata reads the subtitle from the editable app info and the keywords from each editable
version, and with flags writes only those two fields, then reads them back."""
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

# TestFlight feedback, shaped like App Store Connect's answers on 2026-11-16, plus the fields asc.py must
# never print or save: the tester's email (a real submission field) and a name (in case Apple adds one).
TESTER_EMAIL, TESTER_FIRST, TESTER_LAST = "tessa.tester@example.com", "Tessa", "Quigley"
BUILD_40 = {"id": "build-40", "type": "builds", "attributes": {"version": "40"},
            "relationships": {"preReleaseVersion": {"data": {"type": "preReleaseVersions", "id": "pre-1"}}}}
PRE_010 = {"id": "pre-1", "type": "preReleaseVersions", "attributes": {"version": "0.1.0", "platform": "IOS"}}
IPS = ('{"app_name":"Starhop","bug_type":"409"}\n'
       '{"exception":{"type":"EXC_CRASH"},"note":"from tessa.tester@example.com"}\n')


def submission(kind, sid, created, comment, **extra):
    attributes = {"createdDate": created, "comment": comment, "deviceModel": "iPhone17_1", "osVersion": "27.0.1",
                  "devicePlatform": "IOS", "appUptimeInMilliseconds": 295_400, "email": TESTER_EMAIL,
                  "firstName": TESTER_FIRST, "lastName": TESTER_LAST, "locale": "en-US", **extra}
    return {"type": kind, "id": sid, "attributes": attributes,
            "relationships": {"build": {"data": {"type": "builds", "id": "build-40"}},
                              "tester": {"data": {"type": "betaTesters", "id": "tester-1"}}}}


def crash(sid="crash-1", created="2026-11-16T15:00:00-08:00", comment="Show on Map froze it."):
    return submission("betaFeedbackCrashSubmissions", sid, created, comment)


def screenshot(created="2026-11-16T22:20:00Z", comment="Froze here.\nSecond line."):
    return submission("betaFeedbackScreenshotSubmissions", "shot-1", created, comment,
                      screenshots=[{"url": "https://example.com/s.png", "width": 1, "height": 1}])


def crash_log(text):
    return {"data": {"type": "betaCrashLogs", "id": "log-1",
                     "attributes": {"logText": text, "email": TESTER_EMAIL, "firstName": TESTER_FIRST}}}


# App Store text, shaped like App Store Connect's answers: the app info (subtitle) and each platform's 1.0
# version (keywords), with a second, live app info that must never be read for the subtitle or written.
NAME, SUBTITLE = "Starhop: DJ Transition Map", "Plan sets from mixes that work"
KEYWORDS = "bpm,key,harmonic,setlist,planner,mixing,tracklist,mashup,tempo,song,finder,notes,gig,cue,tap,wheel"
NEW_SUBTITLE = "Know what to play next"
NEW_KEYWORDS = "bpm,key,harmonic,setlist,planner,mixing,tracklist,mashup,tempo,song,finder,notes,gig,cue,set,wheel"


def app_store_text(ios_state="PREPARE_FOR_SUBMISSION"):
    """Fresh copies each call, since the fake applies PATCHes to them."""
    infos = [{"id": "info-live", "attributes": {"state": "READY_FOR_DISTRIBUTION"}},
             {"id": "info-1", "attributes": {"state": "PREPARE_FOR_SUBMISSION"}}]
    info_locs = {"info-live": [{"id": "iloc-live", "attributes": {"locale": "en-US", "name": NAME,
                                                                  "subtitle": "Old live subtitle"}}],
                 "info-1": [{"id": "iloc-fr", "attributes": {"locale": "fr-FR", "name": NAME, "subtitle": "Autre"}},
                            {"id": "iloc-1", "attributes": {"locale": "en-US", "name": NAME, "subtitle": SUBTITLE}}]}
    versions = {"IOS": [{"id": "v-ios", "attributes": {"versionString": "1.0", "appStoreState": ios_state}}],
                "MAC_OS": [{"id": "v-mac", "attributes": {"versionString": "1.0",
                                                          "appStoreState": "PREPARE_FOR_SUBMISSION"}}]}
    version_locs = {"v-ios": [{"id": "vloc-ios", "attributes": {"locale": "en-US", "keywords": KEYWORDS,
                                                                "description": "Starhop remembers."}}],
                    "v-mac": [{"id": "vloc-mac", "attributes": {"locale": "en-US", "keywords": KEYWORDS,
                                                                "description": "Starhop remembers."}}]}
    return infos, info_locs, versions, version_locs


class FakeConnect:
    """Stands in for asc.get_all and asc.call, records every request and answers from canned data."""

    def __init__(self, apps=(APP,), groups=(), users=(HOLDER,), members=(), builds=(VALID_BUILD,), locs=(),
                 included=(), crashes=(), screenshots=(), logs=None, text=None):
        self.apps, self.groups, self.users, self.members = list(apps), list(groups), list(users), list(members)
        self.builds, self.locs, self.included = list(builds), list(locs), list(included)
        self.crashes, self.screenshots, self.logs = list(crashes), list(screenshots), dict(logs or {})
        self.infos, self.info_locs, self.versions, self.version_locs = text or app_store_text()
        self.requests = []

    def patch_localization(self, groups, loc_id, body):
        for locs in groups.values():
            for loc in locs:
                if loc["id"] == loc_id:
                    loc["attributes"].update(body["data"]["attributes"])
                    return {"data": loc}
        raise AssertionError(f"no localization {loc_id}")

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
        if path.startswith("/v1/apps/") and path.endswith("/betaFeedbackCrashSubmissions"):
            return list(self.crashes)
        if path.startswith("/v1/apps/") and path.endswith("/betaFeedbackScreenshotSubmissions"):
            return list(self.screenshots)
        if path.startswith("/v1/apps/") and path.endswith("/appInfos"):
            return list(self.infos)
        if path.startswith("/v1/appInfos/") and path.endswith("/appInfoLocalizations"):
            return list(self.info_locs[path.split("/")[3]])
        if path.startswith("/v1/apps/") and path.endswith("/appStoreVersions"):
            return list(self.versions[query["filter[platform]"]])
        if path.startswith("/v1/appStoreVersions/") and path.endswith("/appStoreVersionLocalizations"):
            return list(self.version_locs[path.split("/")[3]])
        raise AssertionError(f"unexpected GET {path}")

    def call(self, method, path, body=None, query=None, retries=3):
        self.requests.append((method, path, dict(query or {}), body))
        if method == "GET" and path == "/v1/builds":
            return {"data": list(self.builds), "included": list(self.included)}
        if method == "GET" and path.startswith("/v1/betaFeedbackCrashSubmissions/") and path.endswith("/crashLog"):
            log = self.logs.get(path.split("/")[3])
            if isinstance(log, int):
                raise asc.ApiError(log, [{"title": "Not found", "detail": "no log"}])
            return log or {}
        if method == "GET" and path.endswith("/betaBuildLocalizations"):
            return {"data": list(self.locs)}
        if method == "POST" and path == "/v1/betaGroups":
            return {"data": {"id": "group-1"}}
        if method == "PATCH" and path.startswith("/v1/appInfoLocalizations/"):
            return self.patch_localization(self.info_locs, path.split("/")[3], body)
        if method == "PATCH" and path.startswith("/v1/appStoreVersionLocalizations/"):
            return self.patch_localization(self.version_locs, path.split("/")[3], body)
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
        for argv in (("builds",), ("feedback",), ("group", "--all-users"),
                     ("wait-build", "--version", "0.1.0", "--build", "1", "--platform", "macos"),
                     ("testflight", "--version", "0.1.0", "--build", "1", "--notes", "Try it."),
                     ("metadata",), ("metadata", "--subtitle", NEW_SUBTITLE, "--keywords", NEW_KEYWORDS)):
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

    def feedback(self, fake):
        """Runs feedback with build/feedback in a throwaway folder; returns the exit code, stdout and the
        saved files by name."""
        root = tempfile.TemporaryDirectory(prefix="starhop-asc-feedback-")
        self.addCleanup(root.cleanup)
        folder = Path(root.name) / "build" / "feedback"
        with mock.patch.object(asc, "FEEDBACK_DIR", str(folder)):
            code, out = self.run_asc(fake, "feedback")
        saved = {p.name: p.read_text() for p in folder.iterdir()} if folder.exists() else {}
        return code, out, saved

    def test_feedback_lists_both_kinds_newest_first_and_saves_the_crash_log(self):
        fake = FakeConnect(builds=(BUILD_40,), included=(PRE_010,), crashes=(crash(),), screenshots=(screenshot(),),
                           logs={"crash-1": crash_log(IPS)})
        code, out, saved = self.feedback(fake)
        self.assertEqual(code, 0, out)
        self.assertIn("2 TestFlight feedback submissions (1 crash, 1 screenshot), newest first", out)
        # 15:00 at -08:00 is 23:00 UTC, after 22:20 UTC, though it sorts first as text.
        self.assertLess(out.index("crash       2026-11-16 15:00 -08:00"), out.index("screenshot  2026-11-16 22:20 UTC"))
        for line in ("build 0.1.0 (40)  iPhone17_1  iOS 27.0.1  app up 4m 55s  id crash-1",
                     "  comment: Show on Map froze it.", "  crash log: build/feedback/2026-11-16-crash-1.ips",
                     "  comment: Froze here.\n           Second line.", "  screenshots: 1 ("):
            self.assertIn(line, out)
        self.assertEqual(list(saved), ["2026-11-16-crash-1.ips"])
        self.assertTrue(saved["2026-11-16-crash-1.ips"].startswith('{"app_name":"Starhop"'))
        self.assertEqual(fake.writes(), [])

    def test_feedback_never_prints_or_saves_an_email_or_a_name(self):
        fake = FakeConnect(builds=(BUILD_40,), included=(PRE_010,), crashes=(crash(comment="Mail me at a@b.co"),),
                           screenshots=(screenshot(),), logs={"crash-1": crash_log(IPS)})
        code, out, saved = self.feedback(fake)
        self.assertEqual(code, 0, out)
        self.assertEqual(len(saved), 1)
        for text in [out, *saved.values()]:
            for secret in (TESTER_EMAIL, TESTER_FIRST, TESTER_LAST, "a@b.co", "@"):
                self.assertNotIn(secret, text)
        self.assertIn("Mail me at [email removed]", out)
        self.assertIn('"note":"from [email removed]"', saved["2026-11-16-crash-1.ips"])

    def test_feedback_asks_only_for_the_fields_it_prints(self):
        fake = FakeConnect(builds=(BUILD_40,), included=(PRE_010,), crashes=(crash(),), screenshots=(screenshot(),),
                           logs={"crash-1": crash_log(IPS)})
        self.feedback(fake)
        asked = [r for r in fake.requests if "Feedback" in r[1] and "/v1/apps/" in r[1]]
        self.assertEqual([r[1] for r in asked], ["/v1/apps/6800000001/betaFeedbackCrashSubmissions",
                                                 "/v1/apps/6800000001/betaFeedbackScreenshotSubmissions"])
        for _, path, query, _ in asked:
            kind = path.rsplit("/", 1)[1]
            fields = query[f"fields[{kind}]"].split(",")
            self.assertEqual(query["include"], "build")
            self.assertNotIn("email", fields)
            self.assertNotIn("tester", fields)
            self.assertIn("comment", fields)
        self.assertFalse(any("tester" in str(q).lower() for _, _, q, _ in fake.requests))

    def test_feedback_names_a_plain_text_log_crash_and_says_when_there_is_none(self):
        crashes = (crash("crash-1", "2026-11-16T10:00:00Z"), crash("crash-2", "2026-11-15T10:00:00Z"),
                   crash("crash-3", "2026-11-14T10:00:00Z"))
        logs = {"crash-1": crash_log("Incident Identifier: X\nException Type: EXC_CRASH (SIGKILL)\n"),
                "crash-2": 404, "crash-3": {"data": {"attributes": {"other": "x"}}}}
        code, out, saved = self.feedback(FakeConnect(builds=(BUILD_40,), included=(PRE_010,), crashes=crashes,
                                                     logs=logs))
        self.assertEqual(code, 0, out)
        self.assertEqual(list(saved), ["2026-11-16-crash-1.crash"])
        self.assertIn("  crash log: not available (404)", out)
        self.assertIn("  crash log: no log text (fields: other)", out)

    def test_feedback_with_none_says_so(self):
        code, out, saved = self.feedback(FakeConnect())
        self.assertEqual((code, out, saved), (0, "no TestFlight feedback yet\n", {}))

    def test_metadata_without_flags_prints_the_subtitle_and_keywords_and_only_reads(self):
        fake = FakeConnect()
        code, out = self.run_asc(fake, "metadata")
        self.assertEqual(code, 0, out)
        self.assertIn(f"subtitle  app info (PREPARE_FOR_SUBMISSION): {SUBTITLE}  [30 of 30]", out)
        self.assertIn(f"keywords  ios 1.0 (PREPARE_FOR_SUBMISSION): {KEYWORDS}  [98 of 100]", out)
        self.assertIn(f"keywords  macos 1.0 (PREPARE_FOR_SUBMISSION): {KEYWORDS}  [98 of 100]", out)
        self.assertNotIn("Old live subtitle", out)
        self.assertNotIn("Autre", out)
        self.assertNotIn("repeats", out)
        self.assertEqual(fake.writes(), [])

    def test_metadata_sets_only_the_subtitle_and_keywords_then_reads_them_back(self):
        fake = FakeConnect()
        code, out = self.run_asc(fake, "metadata", "--subtitle", NEW_SUBTITLE, "--keywords", NEW_KEYWORDS)
        self.assertEqual(code, 0, out)
        self.assertEqual([(r[0], r[1], r[3]) for r in fake.writes()], [
            ("PATCH", "/v1/appInfoLocalizations/iloc-1", {"data": {
                "type": "appInfoLocalizations", "id": "iloc-1", "attributes": {"subtitle": NEW_SUBTITLE}}}),
            ("PATCH", "/v1/appStoreVersionLocalizations/vloc-ios", {"data": {
                "type": "appStoreVersionLocalizations", "id": "vloc-ios", "attributes": {"keywords": NEW_KEYWORDS}}}),
            ("PATCH", "/v1/appStoreVersionLocalizations/vloc-mac", {"data": {
                "type": "appStoreVersionLocalizations", "id": "vloc-mac", "attributes": {"keywords": NEW_KEYWORDS}}}),
        ])
        before, after = out.split("App Store Connect now holds:")
        self.assertIn(SUBTITLE, before)
        self.assertIn(f"subtitle  app info (PREPARE_FOR_SUBMISSION): {NEW_SUBTITLE}  [22 of 30]", after)
        self.assertEqual(after.count(f"{NEW_KEYWORDS}  [98 of 100]"), 2)
        self.assertNotIn("repeats", after)
        # The read-back is a fresh read, after the writes.
        last_write = max(i for i, r in enumerate(fake.requests) if r[0] == "PATCH")
        self.assertTrue(any("Localizations" in r[1] for r in fake.requests[last_write + 1:] if r[0] == "GET"))
        self.assertEqual(fake.info_locs["info-live"][0]["attributes"]["subtitle"], "Old live subtitle")

    def test_metadata_keywords_on_one_platform_leave_the_other_alone(self):
        fake = FakeConnect()
        code, out = self.run_asc(fake, "metadata", "--keywords", NEW_KEYWORDS, "--platform", "ios")
        self.assertEqual(code, 0, out)
        self.assertEqual([r[1] for r in fake.writes()], ["/v1/appStoreVersionLocalizations/vloc-ios"])
        self.assertNotIn("macos", out)

    def test_metadata_flags_a_keyword_that_repeats_the_name_or_subtitle(self):
        code, out = self.run_asc(FakeConnect(), "metadata", "--keywords", "bpm,key,map,next,plan",
                                 "--subtitle", NEW_SUBTITLE, "--platform", "macos")
        self.assertEqual(code, 0, out)
        self.assertIn("repeats a word from the name or subtitle: map, next", out.split("now holds:")[1])

    def test_metadata_refuses_text_over_the_limit_or_empty_and_writes_nothing(self):
        for argv in (("--subtitle", "x" * 31), ("--keywords", "k" * 101), ("--subtitle", "  ")):
            with self.subTest(argv=argv):
                fake = FakeConnect()
                self.assertEqual(self.run_asc(fake, "metadata", *argv)[0], 1)
                self.assertEqual(fake.writes(), [])

    def test_metadata_without_an_editable_version_reads_but_sets_nothing(self):
        fake = FakeConnect(text=app_store_text(ios_state="READY_FOR_DISTRIBUTION"))
        code, out = self.run_asc(fake, "metadata")
        self.assertEqual(code, 0, out)
        self.assertIn("keywords  ios: no version in PREPARE_FOR_SUBMISSION", out)
        fake = FakeConnect(text=app_store_text(ios_state="READY_FOR_DISTRIBUTION"))
        self.assertEqual(self.run_asc(fake, "metadata", "--subtitle", NEW_SUBTITLE, "--keywords", NEW_KEYWORDS)[0], 1)
        self.assertEqual(fake.writes(), [])

    def test_metadata_says_when_app_store_connect_holds_something_else(self):
        fake = FakeConnect()
        real_patch = fake.patch_localization
        fake.patch_localization = lambda groups, loc_id, body: real_patch(
            groups, loc_id, {"data": {"attributes": {"keywords": "trimmed"}}}) if "vloc" in loc_id else real_patch(
            groups, loc_id, body)
        self.assertEqual(self.run_asc(fake, "metadata", "--subtitle", NEW_SUBTITLE, "--keywords", NEW_KEYWORDS)[0], 1)

    def test_only_ios_and_macos(self):
        self.assertEqual(set(asc.PLATFORMS), {"ios", "macos"})
        fake = FakeConnect()
        tvos = ("wait-build", "--version", "0.1.0", "--build", "1", "--platform", "tvos")
        self.assertEqual(self.run_asc(fake, *tvos)[0], 2)  # argparse refuses the choice
        self.assertEqual(fake.requests, [])
        self.assertEqual([n for n in dir(asc) if "gc_" in n or "gamecenter" in n.lower() or "device" in n], [])


if __name__ == "__main__":
    unittest.main()

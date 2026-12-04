"""asc.py against a fake App Store Connect: no network, no token, no key.

What these hold: check prints the app ID or the no-record message with exit 2, matches the bundle ID
exactly and only reads; every other command finds the app the same way and stops the same way; the group
step makes an internal group and adds people without printing an email; What to Test is set on the build;
feedback lists TestFlight feedback and saves crash logs, never asking for, printing or saving a tester's
email or name; metadata reads the subtitle from the editable app info and the keywords from each editable
version, and with flags writes only those two fields, then reads them back. The release commands check
version creation, localized text, preview uploads and build eligibility against stubbed responses."""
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
    versions = {"IOS": [{"id": "v-ios", "attributes": {"versionString": "1.0", "appStoreState": ios_state,
                                                       "releaseType": "MANUAL", "platform": "IOS"}}],
                "MAC_OS": [{"id": "v-mac", "attributes": {"versionString": "1.0", "releaseType": "MANUAL",
                                                          "appStoreState": "PREPARE_FOR_SUBMISSION",
                                                          "platform": "MAC_OS"}}]}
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
        self.version_builds = {}
        self.preview_sets, self.previews = {}, {}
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
        if path.startswith("/v1/appStoreVersionLocalizations/") and path.endswith("/appPreviewSets"):
            return list(self.preview_sets.get(path.split("/")[3], []))
        if path.startswith("/v1/appPreviewSets/") and path.endswith("/appPreviews"):
            return list(self.previews.get(path.split("/")[3], []))
        raise AssertionError(f"unexpected GET {path}")

    def call(self, method, path, body=None, query=None, retries=3):
        self.requests.append((method, path, dict(query or {}), body))
        parts = path.split("/")
        if method == "GET" and path == "/v1/builds":
            ids = (query or {}).get("filter[id]")
            builds = [b for b in self.builds if b["id"] in ids.split(",")] if ids else self.builds
            return {"data": list(builds), "included": list(self.included)}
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
        if method == "GET" and path.startswith("/v1/appStoreVersionLocalizations/"):
            return {"data": next(l for locs in self.version_locs.values() for l in locs if l["id"] == parts[3])}
        if method == "POST" and path == "/v1/appStoreVersions":
            attrs = {**body["data"]["attributes"], "appStoreState": "PREPARE_FOR_SUBMISSION"}
            made = {"id": "v-new", "type": "appStoreVersions", "attributes": attrs}
            self.versions[attrs["platform"]].append(made)
            return {"data": made}
        if path.startswith("/v1/appStoreVersions/"):
            vid = parts[3]
            if method == "GET" and path.endswith("/build"):
                return {"data": self.version_builds.get(vid)}
            if method == "PATCH" and path.endswith("/relationships/build"):
                self.version_builds[vid] = next(b for b in self.builds if b["id"] == body["data"]["id"])
                return {}
            version = next(v for platform in self.versions.values() for v in platform if v["id"] == vid)
            if method == "PATCH":
                version["attributes"].update(body["data"]["attributes"])
            return {"data": version}
        if method == "POST" and path == "/v1/appPreviewSets":
            payload = body["data"]
            loc = payload["relationships"]["appStoreVersionLocalization"]["data"]["id"]
            made = {"id": "set-new", "attributes": dict(payload["attributes"])}
            self.preview_sets.setdefault(loc, []).append(made)
            return {"data": made}
        if method == "POST" and path == "/v1/appPreviews":
            payload = body["data"]
            sid = payload["relationships"]["appPreviewSet"]["data"]["id"]
            previews = self.previews.setdefault(sid, [])
            aid = f"preview-{len(previews) + 1}"
            attrs = payload["attributes"]
            operations = [{"url": f"https://example.com/{aid}/{offset}", "method": "PUT",
                           "offset": offset, "length": length,
                           "requestHeaders": [{"name": "X-Part", "value": str(offset)}]}
                          for offset, length in ((2, attrs["fileSize"] - 2), (0, 2))]
            made = {"id": aid, "attributes": {**attrs, "uploadOperations": operations}}
            previews.append(made)
            return {"data": made}
        if path.startswith("/v1/appPreviews/"):
            for previews in self.previews.values():
                preview = next((p for p in previews if p["id"] == parts[3]), None)
                if not preview:
                    continue
                if method == "PATCH":
                    preview["attributes"]["sourceFileChecksum"] = body["data"]["attributes"]["sourceFileChecksum"]
                    preview["attributes"]["assetDeliveryState"] = {"state": "COMPLETE"}
                if method == "DELETE":
                    previews.remove(preview)
                    return {}
                return {"data": preview}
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
                   mock.patch.object(asc, "mint_token", side_effect=AssertionError("tried to make a token")),
                   mock.patch.object(asc.urllib.request, "urlopen", side_effect=AssertionError("tried the network"))]
        for p in patches:
            p.start()
            self.addCleanup(p.stop)

    def run_asc(self, fake, *argv):
        out = io.StringIO()
        err = io.StringIO()
        code = 0
        with mock.patch.object(asc, "get_all", fake.get_all), mock.patch.object(asc, "call", fake.call), \
                contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
            try:
                asc.main(list(argv))
            except SystemExit as stop:
                code = stop.code if isinstance(stop.code, int) else 1
        self.stderr = err.getvalue()
        return code, out.getvalue()

    def fixture_dir(self):
        root = tempfile.TemporaryDirectory(prefix="starhop-asc-fixtures-")
        self.addCleanup(root.cleanup)
        return Path(root.name)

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
                     ("metadata",), ("metadata", "--subtitle", NEW_SUBTITLE, "--keywords", NEW_KEYWORDS),
                     ("version", "--platform", "ios"), ("version-text", "--platform", "ios"),
                     ("release", "--platform", "ios")):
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

    def test_version_lists_every_version_and_its_attached_build(self):
        fake = FakeConnect(builds=(BUILD_40,), included=(PRE_010,))
        fake.version_builds["v-ios"] = BUILD_40
        fake.versions["IOS"].append({"id": "v-live", "attributes": {
            "versionString": "0.9", "appStoreState": "READY_FOR_DISTRIBUTION", "releaseType": "AFTER_APPROVAL"}})
        code, out = self.run_asc(fake, "version", "--platform", "ios")
        self.assertEqual(code, 0, self.stderr)
        self.assertIn("ios 1.0 PREPARE_FOR_SUBMISSION MANUAL, build 0.1.0 (40)", out)
        self.assertIn("ios 0.9 READY_FOR_DISTRIBUTION AFTER_APPROVAL, build none", out)
        self.assertEqual(fake.writes(), [])

    def test_version_create_already_exists(self):
        fake = FakeConnect(text=app_store_text(ios_state="READY_FOR_DISTRIBUTION"))
        code, out = self.run_asc(fake, "version", "--platform", "ios", "--create", "1.0")
        self.assertEqual(code, 0, self.stderr)
        self.assertIn("ios 1.0 already exists", out)
        self.assertEqual(fake.writes(), [])

    def test_version_creates_missing_version_for_the_platform_and_reads_it_back(self):
        fake = FakeConnect()
        fake.versions["IOS"][0]["attributes"]["versionString"] = "1.0.1"
        code, out = self.run_asc(fake, "version", "--platform", "macos", "--create", "1.0.1")
        self.assertEqual(code, 0, self.stderr)
        self.assertIn("created macos 1.0.1", out)
        self.assertEqual(fake.writes(), [("POST", "/v1/appStoreVersions", {}, {"data": {
            "type": "appStoreVersions", "attributes": {"platform": "MAC_OS", "versionString": "1.0.1"},
            "relationships": {"app": {"data": {"type": "apps", "id": "6800000001"}}}}})])
        self.assertEqual(fake.requests[-1][:3], ("GET", "/v1/apps/6800000001/appStoreVersions",
                                                 {"filter[platform]": "MAC_OS"}))

    def test_version_create_dry_run_only_reads(self):
        fake = FakeConnect()
        code, out = self.run_asc(fake, "version", "--platform", "ios", "--create", "1.0.1", "--dry-run")
        self.assertEqual(code, 0, self.stderr)
        self.assertIn("create ios 1.0.1", out)
        self.assertEqual(fake.writes(), [])

    def test_version_text_refuses_over_limit(self):
        path = self.fixture_dir() / "text.txt"
        for flag, limit in (("--whats-new-file", 4000), ("--description-file", 4000), ("--promotional-file", 170)):
            with self.subTest(flag=flag):
                path.write_text("x" * (limit + 1) + "\n", encoding="utf-8")
                fake = FakeConnect()
                self.assertEqual(self.run_asc(fake, "version-text", "--platform", "ios", flag, str(path))[0], 1)
                self.assertIn(f"limited to {limit} characters", self.stderr)
                self.assertEqual(fake.writes(), [])

    def test_version_text_refuses_emoji_and_music_accidentals(self):
        path = self.fixture_dir() / "text.txt"
        for char in ("\U0001f3a7", "\u266d", "\u266e", "\u266f"):
            with self.subTest(char=char):
                path.write_text(f"New {char} support\n", encoding="utf-8")
                fake = FakeConnect()
                code, _ = self.run_asc(fake, "version-text", "--platform", "ios", "--whats-new-file", str(path))
                self.assertEqual(code, 1)
                self.assertIn(f"whatsNew has {asc.unicodedata.name(char)} (U+{ord(char):04X})", self.stderr)
                self.assertEqual(fake.writes(), [])

    def test_version_text_patches_only_named_fields_and_compares_exactly(self):
        root = self.fixture_dir()
        news, description = root / "news.txt", root / "description.txt"
        news.write_bytes(" Ça marche.\r\n\r\n".encode("utf-8"))
        description.write_bytes(b"New wording.  \n")
        args = ("version-text", "--platform", "ios", "--locale", "fr-FR",
                "--whats-new-file", str(news), "--description-file", str(description))
        fake = FakeConnect()
        fake.version_locs["v-ios"].append({"id": "vloc-fr", "attributes": {
            "locale": "fr-FR", "whatsNew": "Old", "description": "Old text", "promotionalText": "Keep"}})
        code, out = self.run_asc(fake, *args, "--dry-run")
        self.assertEqual(code, 0, self.stderr)
        self.assertIn("whatsNew: 3 -> 13 of 4000 characters", out)
        self.assertEqual(fake.writes(), [])
        self.assertEqual(self.run_asc(fake, *args)[0], 0, self.stderr)
        path = "/v1/appStoreVersionLocalizations/vloc-fr"
        self.assertEqual(fake.writes(), [("PATCH", path, {}, {"data": {
            "type": "appStoreVersionLocalizations", "id": "vloc-fr",
            "attributes": {"whatsNew": " Ça marche.\r\n", "description": "New wording.  "}}})])
        self.assertEqual(fake.requests[-1][:2], ("GET", path))

        read = fake.call

        def truncated(method, request_path, body=None, query=None):
            result = read(method, request_path, body, query)
            if method == "GET" and request_path == path:
                result["data"]["attributes"]["description"] = "New wording."
            return result

        fake.call = truncated
        self.assertEqual(self.run_asc(fake, *args)[0], 1)
        self.assertIn("didn't keep description", self.stderr)

    def test_previews_dry_run_plans_replace_and_uses_filename_order(self):
        root = self.fixture_dir()
        for name in ("02.mp4", "01.mp4", "skip.mov"):
            (root / name).write_bytes(b"video")
        fake = FakeConnect()
        fake.preview_sets["vloc-ios"] = [{"id": "set-1", "attributes": {"previewType": "IPHONE_67"}}]
        fake.previews["set-1"] = [{"id": "old"}]
        code, out = self.run_asc(fake, "previews", "--platform", "ios", "--preview-type", "IPHONE_67",
                                 "--dir", str(root), "--replace", "--dry-run")
        self.assertEqual(code, 0, self.stderr)
        self.assertIn("delete 1 existing preview(s)", out)
        self.assertLess(out.index("01.mp4"), out.index("02.mp4"))
        self.assertNotIn("skip.mov", out)
        self.assertEqual(fake.writes(), [])

    def test_previews_refuses_over_three_before_creating_or_deleting(self):
        root = self.fixture_dir()
        for i in range(4):
            (root / f"{i}.mp4").write_bytes(b"video")
        args = ("previews", "--platform", "ios", "--preview-type", "IPHONE_67", "--dir", str(root))
        fake = FakeConnect()
        self.assertEqual(self.run_asc(fake, *args, "--replace")[0], 1)
        self.assertIn("at most 3 previews", self.stderr)
        self.assertEqual(fake.writes(), [])
        (root / "3.mp4").unlink()
        fake.preview_sets["vloc-ios"] = [{"id": "set-1", "attributes": {"previewType": "IPHONE_67"}}]
        fake.previews["set-1"] = [{"id": "old"}]
        self.assertEqual(self.run_asc(fake, *args)[0], 1)
        self.assertIn("at most 3 previews", self.stderr)
        self.assertEqual(fake.writes(), [])

    def test_previews_creates_set_uploads_parts_and_polls_to_complete(self):
        root = self.fixture_dir()
        (root / "demo.mov").write_bytes(b"abcdef")
        fake = FakeConnect()
        preview = "/v1/appPreviews/preview-1"
        api_call = fake.call
        now = 0

        def call(method, path, body=None, query=None):
            result = api_call(method, path, body, query)
            if method == "GET" and path == preview and now < 80:
                attrs = {**result["data"]["attributes"], "assetDeliveryState": {"state": "UPLOAD_COMPLETE"}}
                return {"data": {**result["data"], "attributes": attrs}}
            return result

        def tick(seconds):
            nonlocal now
            now += seconds

        def put(req, timeout):
            fake.requests.append((req.get_method(), req.full_url, dict(req.header_items()), req.data))
            return mock.MagicMock()

        fake.call = call
        with mock.patch.object(asc.urllib.request, "urlopen", side_effect=put), \
                mock.patch.object(asc.time, "monotonic", side_effect=lambda: now), \
                mock.patch.object(asc.time, "sleep", side_effect=tick) as sleep:
            code, out = self.run_asc(fake, "previews", "--platform", "macos", "--preview-type", "DESKTOP",
                                     "--dir", str(root), "--glob", "*.mov", "--frame-time", "00:00:05:00")
        self.assertEqual(code, 0, self.stderr)
        self.assertEqual(out.count("demo.mov: UPLOAD_COMPLETE"), 2)
        self.assertIn("1 preview(s) complete", out)
        self.assertEqual(sleep.call_args_list, [mock.call(10)] * 8)
        self.assertEqual(fake.writes(), [
            ("POST", "/v1/appPreviewSets", {}, {"data": {
                "type": "appPreviewSets", "attributes": {"previewType": "DESKTOP"},
                "relationships": {"appStoreVersionLocalization": {
                    "data": {"type": "appStoreVersionLocalizations", "id": "vloc-mac"}}}}}),
            ("POST", "/v1/appPreviews", {}, {"data": {
                "type": "appPreviews", "attributes": {"fileName": "demo.mov", "fileSize": 6,
                                                     "mimeType": "video/quicktime", "previewFrameTimeCode": "00:00:05:00"},
                "relationships": {"appPreviewSet": {"data": {"type": "appPreviewSets", "id": "set-new"}}}}}),
            ("PUT", "https://example.com/preview-1/2", {"X-part": "2"}, b"cdef"),
            ("PUT", "https://example.com/preview-1/0", {"X-part": "0"}, b"ab"),
            ("PATCH", preview, {}, {"data": {"type": "appPreviews", "id": "preview-1", "attributes": {
                "uploaded": True, "sourceFileChecksum": "e80b5017098950fc58aad83c8c14978e"}}}),
        ])
        tail = [(r[0], r[1]) for r in fake.requests[5:]]
        self.assertEqual(tail, [("GET", "/v1/appStoreVersionLocalizations/vloc-mac/appPreviewSets"),
                                ("POST", "/v1/appPreviews"), ("GET", "/v1/appPreviewSets/set-new/appPreviews"),
                                ("PUT", "https://example.com/preview-1/2"), ("PUT", "https://example.com/preview-1/0"),
                                ("PATCH", preview)] + [("GET", preview)] * 9)

    def test_previews_replaces_then_reports_processing_errors(self):
        root = self.fixture_dir()
        (root / "demo.mp4").write_bytes(b"abcdef")
        fake = FakeConnect()
        fake.preview_sets["vloc-ios"] = [{"id": "set-1", "attributes": {"previewType": "IPHONE_67"}}]
        fake.previews["set-1"] = [{"id": "old"}]
        api_call = fake.call

        def call(method, path, body=None, query=None):
            result = api_call(method, path, body, query)
            if method == "GET" and path == "/v1/appPreviews/preview-1":
                result["data"]["attributes"]["assetDeliveryState"] = {
                    "state": "FAILED", "errors": [{"code": "BAD_VIDEO", "description": "Bad encoding"}]}
            return result

        fake.call = call
        with mock.patch.object(asc.urllib.request, "urlopen", return_value=mock.MagicMock()):
            code, _ = self.run_asc(fake, "previews", "--platform", "ios", "--preview-type", "IPHONE_67",
                                   "--dir", str(root), "--replace")
        self.assertEqual(code, 1)
        self.assertIn("BAD_VIDEO: Bad encoding", self.stderr)
        self.assertEqual(fake.writes()[0][:2], ("DELETE", "/v1/appPreviews/old"))
        self.assertEqual(fake.writes()[1][3]["data"]["attributes"], {
            "fileName": "demo.mp4", "fileSize": 6, "mimeType": "video/mp4"})
        deleted = next(i for i, r in enumerate(fake.requests) if r[0] == "DELETE")
        self.assertEqual(fake.requests[deleted + 1][:2], ("GET", "/v1/appPreviewSets/set-1/appPreviews"))

    def test_preview_poll_refuses_a_different_checksum_even_when_complete(self):
        response = {"data": {"attributes": {"sourceFileChecksum": "wrong", "assetDeliveryState": {"state": "COMPLETE"}}}}
        err = io.StringIO()
        with mock.patch.object(asc, "call", return_value=response), contextlib.redirect_stderr(err):
            with self.assertRaises(SystemExit) as stop:
                asc.wait_preview("preview-1", "demo.mp4", "sent")
        self.assertEqual(stop.exception.code, 1)
        self.assertIn("didn't keep sourceFileChecksum", err.getvalue())

    def test_release_refuses_internal_build_before_writing_any_settings(self):
        build = {"id": "internal", "attributes": {"version": "40", "processingState": "VALID",
                                                  "buildAudienceType": "INTERNAL_ONLY", "usesNonExemptEncryption": False}}
        fake = FakeConnect(builds=(build,))
        code, _ = self.run_asc(fake, "release", "--platform", "ios", "--build", "40", "--release-type", "manual")
        self.assertEqual(code, 1)
        self.assertIn("upload-testflight.sh --store", self.stderr)
        self.assertEqual(fake.writes(), [])

    def test_release_attaches_eligible_build_sets_release_type_and_reads_each_back(self):
        build = {**BUILD_40, "id": "eligible", "attributes": {"version": "40", "processingState": "VALID",
                                                            "buildAudienceType": "APP_STORE_ELIGIBLE",
                                                            "usesNonExemptEncryption": True}}
        pre = {**PRE_010, "attributes": {"version": "1.0", "platform": "MAC_OS"}}
        fake = FakeConnect(builds=(build,), included=(pre,))
        args = ("release", "--platform", "macos", "--build", "40", "--release-type", "after-approval")
        code, out = self.run_asc(fake, *args, "--dry-run")
        self.assertEqual(code, 0, self.stderr)
        self.assertIn("attach build 40", out)
        self.assertIn("set release type to AFTER_APPROVAL", out)
        self.assertEqual(fake.writes(), [])
        fake.requests.clear()
        self.assertEqual(self.run_asc(fake, *args)[0], 0, self.stderr)
        self.assertEqual(fake.requests[1][2]["filter[preReleaseVersion.platform]"], "MAC_OS")
        self.assertEqual(fake.requests[1][2]["filter[preReleaseVersion.version]"], "1.0")
        self.assertEqual(fake.requests[1][2]["filter[version]"], "40")
        path = "/v1/appStoreVersions/v-mac"
        self.assertEqual(fake.writes(), [
            ("PATCH", f"{path}/relationships/build", {}, {"data": {"type": "builds", "id": "eligible"}}),
            ("PATCH", path, {}, {"data": {"type": "appStoreVersions", "id": "v-mac",
                                          "attributes": {"releaseType": "AFTER_APPROVAL"}}}),
        ])
        self.assertEqual([r[:2] for r in fake.requests[2:]], [("PATCH", f"{path}/relationships/build"),
                                                            ("GET", f"{path}/build"), ("PATCH", path), ("GET", path)])
        self.assertEqual(self.run_asc(fake, "release", "--platform", "macos"),
                         (0, "macos 1.0 PREPARE_FOR_SUBMISSION AFTER_APPROVAL, build 1.0 (40)\n"))

    def test_release_stops_if_app_store_connect_does_not_keep_the_build(self):
        build = {"id": "eligible", "attributes": {"processingState": "VALID", "buildAudienceType": "APP_STORE_ELIGIBLE"}}
        fake = FakeConnect(builds=(build,))
        api_call = fake.call

        def call(method, path, body=None, query=None):
            result = api_call(method, path, body, query)
            return {"data": None} if method == "GET" and path.endswith("/build") else result

        fake.call = call
        code, _ = self.run_asc(fake, "release", "--platform", "ios", "--build", "40", "--release-type", "manual")
        self.assertEqual(code, 1)
        self.assertIn("didn't attach build 40", self.stderr)
        self.assertEqual([r[1] for r in fake.writes()], ["/v1/appStoreVersions/v-ios/relationships/build"])

    def test_only_ios_and_macos(self):
        self.assertEqual(set(asc.PLATFORMS), {"ios", "macos"})
        fake = FakeConnect()
        tvos = ("wait-build", "--version", "0.1.0", "--build", "1", "--platform", "tvos")
        self.assertEqual(self.run_asc(fake, *tvos)[0], 2)  # argparse refuses the choice
        self.assertEqual(fake.requests, [])
        self.assertEqual([n for n in dir(asc) if "gc_" in n or "gamecenter" in n.lower() or "device" in n], [])


class SubmitFake(FakeConnect):
    """FakeConnect plus custom product pages and review submissions."""

    def __init__(self, submissions=(), drop=(), **kwargs):
        super().__init__(**kwargs)
        self.pages = [{"id": "page-a", "attributes": {"name": "beginners"}},
                      {"id": "page-b", "attributes": {"name": "notes"}}]
        self.page_versions = {"page-a": [{"id": "pv-a", "attributes": {"state": "PREPARE_FOR_SUBMISSION"}}],
                              "page-b": [{"id": "pv-b0", "attributes": {"state": "APPROVED"}},
                                         {"id": "pv-b", "attributes": {"state": "PREPARE_FOR_SUBMISSION"}}]}
        self.submissions = [dict(s, attributes=dict(s["attributes"])) for s in submissions]
        self.items = {s["id"]: list(s.get("holds", ())) for s in self.submissions}
        self.drop = set(drop)  # item IDs App Store Connect "forgets"

    def get_all(self, path, query=None):
        if path.endswith("/appCustomProductPages"):
            self.requests.append(("GET", path, dict(query or {}), None))
            return list(self.pages)
        if path.endswith("/appCustomProductPageVersions"):
            self.requests.append(("GET", path, dict(query or {}), None))
            return list(self.page_versions[path.split("/")[3]])
        if path.endswith("/reviewSubmissions"):
            self.requests.append(("GET", path, dict(query or {}), None))
            return [s for s in self.submissions if s["attributes"]["platform"] == query["filter[platform]"]]
        return super().get_all(path, query)

    def call(self, method, path, body=None, query=None, retries=3):
        parts = path.split("/")
        if path == "/v1/reviewSubmissions" and method == "POST":
            self.requests.append((method, path, dict(query or {}), body))
            made = {"id": "sub-new", "attributes": {**body["data"]["attributes"], "state": "READY_FOR_REVIEW"}}
            self.submissions.append(made)
            self.items["sub-new"] = []
            return {"data": made}
        if path == "/v1/reviewSubmissionItems":
            self.requests.append((method, path, dict(query or {}), body))
            rels = body["data"]["relationships"]
            sid = rels["reviewSubmission"]["data"]["id"]
            target = next(v["data"] for k, v in rels.items() if k != "reviewSubmission")
            if target["id"] not in self.drop:
                self.items[sid].append((target["type"], target["id"]))
            return {"data": {"id": f"item-{len(self.items[sid])}"}}
        if path.startswith("/v1/reviewSubmissions/"):
            self.requests.append((method, path, dict(query or {}), body))
            sid = parts[3]
            if path.endswith("/items"):
                return {"data": [{"id": f"i{n}", "relationships": {"x": {"data": {"type": t, "id": i}}}}
                                 for n, (t, i) in enumerate(self.items[sid])]}
            sub = next(s for s in self.submissions if s["id"] == sid)
            if method == "PATCH" and body["data"]["attributes"].get("submitted"):
                sub["attributes"]["state"] = "WAITING_FOR_REVIEW"
            return {"data": sub}
        return super().call(method, path, body, query, retries)


class SubmitTests(unittest.TestCase):
    setUp = AscTests.setUp
    run_asc = AscTests.run_asc

    def fake(self, **kwargs):
        fake = SubmitFake(**kwargs)
        fake.version_builds["v-ios"] = {"id": "b", "attributes": {"version": "1709"}}
        return fake

    def test_dry_run_lists_the_version_and_the_page_drafts_and_writes_nothing(self):
        fake = self.fake()
        code, out = self.run_asc(fake, "submit", "--platform", "ios", "--pages", "--dry-run")
        self.assertEqual(code, 0, self.stderr)
        self.assertEqual(out, "create a ios review submission\n  add: ios 1.0 with build 1709\n"
                              "  add: custom page beginners\n  add: custom page notes\n"
                              "  then send it to App Review\ndry run: nothing changed\n")
        self.assertEqual(fake.writes(), [])

    def test_submit_creates_adds_each_item_then_sends_and_reads_the_state_back(self):
        fake = self.fake()
        code, out = self.run_asc(fake, "submit", "--platform", "ios", "--pages")
        self.assertEqual(code, 0, self.stderr)
        self.assertTrue(out.endswith("sent to App Review: WAITING_FOR_REVIEW\n"), out)
        writes = fake.writes()
        self.assertEqual(writes[0][1], "/v1/reviewSubmissions")
        self.assertEqual(writes[0][3]["data"]["attributes"], {"platform": "IOS"})
        added = [next((k, v["data"]["id"]) for k, v in w[3]["data"]["relationships"].items() if k != "reviewSubmission")
                 for w in writes[1:4]]
        self.assertEqual(added, [("appStoreVersion", "v-ios"), ("appCustomProductPageVersion", "pv-a"),
                                 ("appCustomProductPageVersion", "pv-b")])
        self.assertEqual(writes[4], ("PATCH", "/v1/reviewSubmissions/sub-new", {}, {"data": {
            "type": "reviewSubmissions", "id": "sub-new", "attributes": {"submitted": True}}}))
        self.assertEqual(len(writes), 5)

    def test_without_pages_only_the_version_goes(self):
        fake = self.fake()
        self.assertEqual(self.run_asc(fake, "submit", "--platform", "ios")[0], 0, self.stderr)
        self.assertEqual([w[1] for w in fake.writes()], ["/v1/reviewSubmissions", "/v1/reviewSubmissionItems",
                                                         "/v1/reviewSubmissions/sub-new"])
        self.assertFalse(any(r[1].endswith("/appCustomProductPages") for r in fake.requests))

    def test_reuses_a_draft_and_skips_what_it_already_holds(self):
        draft = {"id": "sub-old", "attributes": {"platform": "IOS", "state": "READY_FOR_REVIEW"},
                 "holds": [("appStoreVersions", "v-ios")]}
        fake = self.fake(submissions=(draft,))
        code, out = self.run_asc(fake, "submit", "--platform", "ios", "--pages")
        self.assertEqual(code, 0, self.stderr)
        self.assertIn("reuse a ios review submission\n  already in: ios 1.0 with build 1709\n", out)
        self.assertEqual([w[1] for w in fake.writes()], ["/v1/reviewSubmissionItems"] * 2 + ["/v1/reviewSubmissions/sub-old"])

    def test_refuses_while_another_submission_is_with_app_review(self):
        busy = {"id": "sub-busy", "attributes": {"platform": "IOS", "state": "WAITING_FOR_REVIEW"}}
        fake = self.fake(submissions=(busy,))
        self.assertEqual(self.run_asc(fake, "submit", "--platform", "ios")[0], 1)
        self.assertIn("already WAITING_FOR_REVIEW", self.stderr)
        self.assertEqual(fake.writes(), [])

    def test_refuses_a_version_with_no_build(self):
        fake = SubmitFake()
        self.assertEqual(self.run_asc(fake, "submit", "--platform", "ios")[0], 1)
        self.assertIn("has no build", self.stderr)
        self.assertEqual(fake.writes(), [])

    def test_sends_nothing_when_an_item_did_not_land(self):
        fake = self.fake(drop=("pv-b",))
        self.assertEqual(self.run_asc(fake, "submit", "--platform", "ios", "--pages")[0], 1)
        self.assertIn("doesn't hold custom page notes", self.stderr)
        self.assertFalse(any(w[0] == "PATCH" for w in fake.writes()))


if __name__ == "__main__":
    unittest.main()


class PriceFake(FakeConnect):
    """FakeConnect plus one subscription's prices, its US price points and their equalizations."""

    MONTHLY = "com.christoforakis.starhop.pro.monthly"

    def __init__(self, prices=None, equalized=None, refuse=(), lose=(), **kwargs):
        super().__init__(**kwargs)
        # territory -> [(start, point id, customer price)]
        self.prices = {t: list(v) for t, v in (prices or {
            "USA": [("", "usa-499", "4.99")],
            "GBR": [("", "gbr-499", "4.99")],
            "JPN": [("", "jpn-800", "800")]}).items()}
        self.equalized = dict(equalized or {"GBR": ("gbr-799", "7.99"), "JPN": ("jpn-1300", "1300"),
                                            "DEU": ("deu-899", "8.99")})
        self.refuse, self.lose = set(refuse), set(lose)
        self.points = {"usa-499": "4.99", "usa-799": "7.99", **{p: c for p, c in self.equalized.values()}}
        for entries in self.prices.values():
            for _, point, price in entries:
                self.points.setdefault(point, price)

    def get_all(self, path, query=None):
        if path.endswith("/subscriptionGroups"):
            self.requests.append(("GET", path, dict(query or {}), None))
            return [{"id": "g1"}]
        if path == "/v1/subscriptionGroups/g1/subscriptions":
            self.requests.append(("GET", path, dict(query or {}), None))
            return [{"id": "sub-m", "attributes": {"productId": self.MONTHLY}}]
        if path == "/v1/subscriptions/sub-m/pricePoints":
            self.requests.append(("GET", path, dict(query or {}), None))
            assert query == {"filter[territory]": "USA"}, query
            return [{"id": "usa-499", "attributes": {"customerPrice": "4.99"}},
                    {"id": "usa-799", "attributes": {"customerPrice": "7.99"}}]
        return super().get_all(path, query)

    def call(self, method, path, body=None, query=None, retries=3):
        if path == "/v1/subscriptions/sub-m/prices":
            self.requests.append((method, path, dict(query or {}), body))
            data, included = [], []
            for t, entries in self.prices.items():
                for n, (start, point, _) in enumerate(entries):
                    data.append({"id": f"{t}-{n}", "attributes": {"startDate": start or None},
                                 "relationships": {"territory": {"data": {"type": "territories", "id": t}},
                                                   "subscriptionPricePoint": {"data": {
                                                       "type": "subscriptionPricePoints", "id": point}}}})
                    included.append({"type": "subscriptionPricePoints", "id": point,
                                     "attributes": {"customerPrice": self.points[point]}})
            return {"data": data, "included": included}
        if path == "/v1/subscriptionPricePoints/usa-799/equalizations":
            self.requests.append((method, path, dict(query or {}), body))
            return {"data": [{"id": p, "attributes": {"customerPrice": c},
                              "relationships": {"territory": {"data": {"type": "territories", "id": t}}}}
                             for t, (p, c) in self.equalized.items()]}
        if path == "/v1/subscriptionPrices" and method == "POST":
            self.requests.append((method, path, dict(query or {}), body))
            rels = body["data"]["relationships"]
            t = rels["territory"]["data"]["id"]
            if t in self.refuse:
                raise asc.ApiError(409, [{"title": "refused", "detail": t}])
            if t not in self.lose:
                point = rels["subscriptionPricePoint"]["data"]["id"]
                self.prices[t].append((body["data"]["attributes"]["startDate"], point, self.points[point]))
            return {"data": {"id": f"new-{t}"}}
        return super().call(method, path, body, query, retries)

    def posted(self):
        return [r[3]["data"]["relationships"]["territory"]["data"]["id"] for r in self.writes()]


TODAY = asc.datetime.datetime.now(asc.datetime.timezone.utc).date().isoformat()
START = (asc.datetime.date.fromisoformat(TODAY) + asc.datetime.timedelta(days=2)).isoformat()


class PriceTests(unittest.TestCase):
    setUp = AscTests.setUp
    run_asc = AscTests.run_asc

    def price(self, fake, *more):
        return self.run_asc(fake, "subscription-price", "--product", PriceFake.MONTHLY, *more)

    def test_without_a_price_it_shows_the_us_price_and_writes_nothing(self):
        fake = PriceFake()
        code, out = self.price(fake)
        self.assertEqual(code, 0, self.stderr)
        self.assertEqual(out, f"{PriceFake.MONTHLY}: subscription sub-m, a price in 3 territories\n"
                              "  USA now: $4.99\n")
        self.assertEqual(fake.writes(), [])

    def test_dry_run_prints_the_plan_and_writes_nothing(self):
        fake = PriceFake()
        code, out = self.price(fake, "--usd", "7.99", "--start", START, "--dry-run")
        self.assertEqual(code, 0, self.stderr)
        self.assertIn("3 territories to change", out)
        self.assertIn("  GBR: 4.99 -> 7.99\n  JPN: 800 -> 1300\n  USA: 4.99 -> 7.99\n", out)
        self.assertTrue(out.endswith("dry run: nothing changed\n"), out)
        self.assertEqual(fake.writes(), [])

    def test_sets_the_us_price_first_then_each_equalized_one_keeping_subscribers_and_reads_back(self):
        fake = PriceFake()
        code, out = self.price(fake, "--usd", "7.99", "--start", START)
        self.assertEqual(code, 0, self.stderr)
        self.assertEqual(fake.posted(), ["USA", "GBR", "JPN"])   # DEU has no price today, so none is added
        for _, _, _, body in fake.writes():
            data = body["data"]
            self.assertEqual(data["attributes"], {"preserveCurrentPrice": True, "startDate": START})
            self.assertEqual(data["relationships"]["subscription"]["data"]["id"], "sub-m")
        points = {r[3]["data"]["relationships"]["territory"]["data"]["id"]:
                  r[3]["data"]["relationships"]["subscriptionPricePoint"]["data"]["id"] for r in fake.writes()}
        self.assertEqual(points, {"USA": "usa-799", "GBR": "gbr-799", "JPN": "jpn-1300"})
        self.assertTrue(out.endswith(f"done: every territory reads back at the new price; USA $7.99 from {START}\n"),
                        out)

    def test_a_territory_already_at_the_new_price_is_left_alone(self):
        fake = PriceFake(prices={"USA": [("", "usa-499", "4.99"), (TODAY, "usa-799", "7.99")],
                                 "GBR": [("", "gbr-499", "4.99")], "JPN": [("", "jpn-1300", "1300")]})
        code, out = self.price(fake, "--usd", "7.99", "--start", START)
        self.assertEqual(code, 0, self.stderr)
        self.assertEqual(fake.posted(), ["GBR"])
        self.assertIn("1 territories to change", out)

    def test_a_refused_us_price_stops_before_anything_else_is_sent(self):
        fake = PriceFake(refuse={"USA"})
        code, _ = self.price(fake, "--usd", "7.99", "--start", START)
        self.assertEqual(code, 1)
        self.assertIn("refused the US price", self.stderr)
        self.assertEqual(fake.posted(), ["USA"])

    def test_a_territory_with_no_equalized_price_stops_before_any_write(self):
        fake = PriceFake(equalized={"GBR": ("gbr-799", "7.99")})
        code, _ = self.price(fake, "--usd", "7.99", "--start", START)
        self.assertEqual(code, 1)
        self.assertIn("no equalized price for JPN; nothing changed", self.stderr)
        self.assertEqual(fake.writes(), [])

    def test_a_territory_that_does_not_read_back_is_named_and_the_run_fails(self):
        fake = PriceFake(refuse={"JPN"}, lose={"GBR"})
        code, out = self.price(fake, "--usd", "7.99", "--start", START)
        self.assertEqual(code, 1)
        self.assertIn("refused: JPN (409: refused: JPN)", out)
        self.assertIn("2 territories don't read back at the new price: GBR, JPN; run it again", self.stderr)

    def test_a_later_start_is_sent_and_read_back_as_scheduled(self):
        fake = PriceFake()
        code, out = self.price(fake, "--usd", "7.99", "--start", "2099-01-01")
        self.assertEqual(code, 0, self.stderr)
        self.assertEqual({r[3]["data"]["attributes"]["startDate"] for r in fake.writes()}, {"2099-01-01"})
        self.assertIn("from 2099-01-01; existing subscribers keep theirs", out)
        self.assertTrue(out.endswith("USA $7.99 from 2099-01-01\n"), out)

    def test_a_new_price_needs_a_start_day(self):
        fake = PriceFake()
        code, _ = self.price(fake, "--usd", "7.99")
        self.assertEqual(code, 1)
        self.assertIn("--usd needs --start", self.stderr)
        self.assertEqual(fake.writes(), [])

    def test_a_price_with_no_point_stops(self):
        fake = PriceFake()
        code, _ = self.price(fake, "--usd", "6.49", "--start", START)
        self.assertEqual(code, 1)
        self.assertIn("no US price point at $6.49", self.stderr)
        self.assertEqual(fake.writes(), [])


class AccessibilityFake(FakeConnect):
    """FakeConnect plus the app's accessibility declarations."""

    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        base = {"supportsVoiceover": False, "supportsVoiceControl": False, "supportsDarkInterface": True}
        self.decls = [{"id": "ax-phone", "attributes": {**base, "deviceFamily": "IPHONE", "state": "PUBLISHED"}},
                      {"id": "ax-pad", "attributes": {**base, "deviceFamily": "IPAD", "state": "PUBLISHED"}},
                      {"id": "ax-mac", "attributes": {**base, "deviceFamily": "MAC", "state": "DRAFT"}}]

    def call(self, method, path, body=None, query=None, retries=3):
        if path.startswith("/v1/apps/") and path.endswith("/accessibilityDeclarations"):
            self.requests.append((method, path, dict(query or {}), body))
            return {"data": self.decls}
        if path == "/v1/accessibilityDeclarations" and method == "POST":
            self.requests.append((method, path, dict(query or {}), body))
            made = {"id": f"ax-new-{len(self.decls)}", "attributes": {**body["data"]["attributes"], "state": "DRAFT"}}
            self.decls.append(made)
            return {"data": made}
        if path.startswith("/v1/accessibilityDeclarations/"):
            self.requests.append((method, path, dict(query or {}), body))
            d = next(d for d in self.decls if d["id"] == path.split("/")[3])
            if d["attributes"]["state"] != "DRAFT":
                raise asc.ApiError(409, [{"title": "state", "detail": "only a DRAFT can be modified"}])
            attrs = dict(body["data"]["attributes"])
            if attrs.pop("publish", False):
                for other in self.decls:
                    if (other["attributes"]["deviceFamily"] == d["attributes"]["deviceFamily"]
                            and other["attributes"]["state"] == "PUBLISHED"):
                        other["attributes"]["state"] = "REPLACED"
                attrs["state"] = "PUBLISHED"
            d["attributes"].update(attrs)
            return {"data": d}
        return super().call(method, path, body, query, retries)


class AccessibilityTests(unittest.TestCase):
    setUp = AscTests.setUp
    run_asc = AscTests.run_asc

    def test_lists_each_device_and_writes_nothing(self):
        fake = AccessibilityFake()
        code, out = self.run_asc(fake, "accessibility")
        self.assertEqual(code, 0, self.stderr)
        self.assertEqual(out, "IPHONE: PUBLISHED, darkinterface\nIPAD: PUBLISHED, darkinterface\n"
                              "MAC: DRAFT, darkinterface\n")
        self.assertEqual(fake.writes(), [])

    def test_dry_run_plans_only_the_devices_named(self):
        fake = AccessibilityFake()
        code, out = self.run_asc(fake, "accessibility", "--declare", "voiceover,voicecontrol",
                                 "--device", "iphone,ipad", "--dry-run")
        self.assertEqual(code, 0, self.stderr)
        self.assertIn("declare voiceover, voicecontrol on IPHONE in a new draft, then publish", out)
        self.assertNotIn("on MAC", out)
        self.assertEqual(fake.writes(), [])

    def test_declares_the_missing_features_publishes_and_reads_back(self):
        fake = AccessibilityFake()
        code, out = self.run_asc(fake, "accessibility", "--declare", "voiceover,voicecontrol",
                                 "--device", "iphone,ipad")
        self.assertEqual(code, 0, self.stderr)
        writes = fake.writes()
        self.assertEqual([(w[0], w[1]) for w in writes], [
            ("POST", "/v1/accessibilityDeclarations"), ("PATCH", "/v1/accessibilityDeclarations/ax-new-3"),
            ("POST", "/v1/accessibilityDeclarations"), ("PATCH", "/v1/accessibilityDeclarations/ax-new-4")])
        self.assertEqual(writes[0][3]["data"]["attributes"],
                         {"deviceFamily": "IPHONE", "supportsVoiceover": True, "supportsVoiceControl": True,
                          "supportsDarkInterface": True})
        self.assertEqual(writes[1][3]["data"]["attributes"], {"publish": True})
        self.assertEqual(fake.decls[2]["attributes"]["supportsVoiceover"], False)   # the Mac's draft is untouched
        self.assertTrue(out.endswith("done: published\n"), out)

    def test_a_family_with_a_draft_has_the_draft_changed_and_published(self):
        fake = AccessibilityFake()
        code, out = self.run_asc(fake, "accessibility", "--declare", "voiceover", "--device", "mac")
        self.assertEqual(code, 0, self.stderr)
        self.assertEqual([(w[0], w[1]) for w in fake.writes()], [("PATCH", "/v1/accessibilityDeclarations/ax-mac")])
        self.assertEqual(fake.decls[2]["attributes"]["state"], "PUBLISHED")

    def test_an_unknown_feature_stops_before_any_write(self):
        fake = AccessibilityFake()
        code, _ = self.run_asc(fake, "accessibility", "--declare", "telepathy", "--device", "iphone")
        self.assertEqual(code, 1)
        self.assertIn("unknown name", self.stderr)
        self.assertEqual(fake.writes(), [])

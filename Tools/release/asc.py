#!/usr/bin/env python3
"""App Store Connect API helper for Tools/release (standard library only).

Run it as `python3 -I Tools/release/asc.py <command>`; the shell scripts call it as `asc <command>`.

  check                                   look the app record up by bundle ID (read only) and print its
                                          App Store Connect app ID. With no record, print
                                          "no app record for com.christoforakis.starhop" and exit 2
  builds                                  recent uploaded builds and their processing state
  wait-build --version V --build B --platform ios|macos [--timeout SECONDS]
  users                                   the team's App Store Connect users and pending invitations
                                          (names and roles only, never emails)
  feedback                                TestFlight feedback, newest first: kind, date, build, device,
                                          OS, app uptime and the tester's comment. Saves each crash log
                                          to build/feedback/<date>-<id>.ips (or .crash). Never asks for,
                                          prints or saves a tester's email or name
  group [--group Internal] [--all-users]  make sure the internal group exists with the account holder
                                          on it (and every team user, with --all-users); needs no build
  testflight --version V --build B --platform ios|macos (--notes TEXT | --notes-file FILE)
             [--group Internal] [--all-users]
                                          the group as above, then set "What to Test" on the build and
                                          make the build available to the group

  screenshots --platform ios|macos --display-type TYPE --dir DIR [--locale en-US] [--glob PATTERN] [--page ID]
              [--replace] [--dry-run]
                                          upload every PNG in DIR (or those matching --glob, default
                                          *.png), in filename order, to that display type's screenshot
                                          set on the platform's editable App Store version (the one in
                                          Prepare for Submission). Makes the set when it's missing, sets
                                          the order to the filename order (after any frames already there),
                                          and waits until every frame reads COMPLETE, or prints Apple's
                                          error for a FAILED one. --replace first deletes the frames
                                          already in that one set. --dry-run prints the version, set, files
                                          and sizes, and the frames the set holds with their checksums
                                          (a file already up says "same as held N"), and changes nothing
  iap-review-screenshot --product PRODUCT_ID --file FILE [--dry-run]
                                          upload the App Review screenshot of an in-app purchase (v2
                                          inAppPurchaseAppStoreReviewScreenshots) or an auto-renewable
                                          subscription (subscriptionAppStoreReviewScreenshots), replacing
                                          the one there if there is one
  metadata [--subtitle TEXT] [--keywords TEXT] [--platform ios|macos|all] [--locale en-US]
                                          with no flags, print the subtitle (the app info in Prepare
                                          for Submission, shared by every platform) and each platform's
                                          keywords (its editable App Store version), with counts, and any
                                          keyword that repeats a word of the name or subtitle. --subtitle
                                          and --keywords set them (keywords on every platform asked for,
                                          default all), then read back and print what App Store Connect
                                          holds. Nothing is written unless every target exists
  version --platform ios|macos [--create VERSION] [--dry-run]
                                          list App Store versions or create one if it is missing
  version-text --platform ios|macos [--locale en-US] [--whats-new-file FILE]
               [--description-file FILE] [--promotional-file FILE] [--dry-run]
                                          read text lengths or set text on the editable version
  previews --platform ios|macos --preview-type TYPE --dir DIR [--glob PATTERN] [--locale en-US]
           [--replace] [--frame-time TIMECODE] [--dry-run]
                                          upload App Previews and wait for them to process
  release --platform ios|macos [--build NUMBER] [--release-type manual|after-approval] [--dry-run]
                                          read or set the editable version's build and release type

Header and Search Results product page assets have no API: the app screenshot set display types the API
accepts (read from its own error for an unknown value, 2026-11-28) are device frames only, and there is
no header or search results type in them or in appPreviewSets. Those two go in by hand in App Store
Connect.

Every command finds the app the way check does, by bundle ID, so no app ID is written down anywhere,
and each stops with the same message and exit 2 when there's no record. (argparse also exits 2 on bad
usage; the release scripts check the message too.) check, builds, wait-build, users and feedback
only read. metadata, version, version-text and release only write when asked. --dry-run on the
commands that take it prints the plan and changes nothing.

The key ID and issuer ID come from ASC_KEY_ID and ASC_ISSUER_ID, or from
~/.appstoreconnect/lagoonair.env (the same team key as Lagoon Air). Tokens are made with
`altool --generate-jwt` (the .p8 stays where it is) and are never printed. Nothing here touches
external TestFlight groups or changes availability. Only submit sends anything to App Review, and only
subscription-price changes a price, each on Nick's yes.
"""

import argparse
import base64
import binascii
import datetime
import glob
import hashlib
import json
import math
import os
import re
import subprocess
import sys
import time
import unicodedata
import urllib.error
import urllib.parse
import urllib.request

API = "https://api.appstoreconnect.apple.com"
BUNDLE_ID = "com.christoforakis.starhop"
APP_NAME = "Starhop"
PLATFORMS = {"ios": "IOS", "macos": "MAC_OS"}
NO_APP_RECORD = 2   # the exit status of every command when App Store Connect has no record for BUNDLE_ID


def die(message):
    print(f"error: {message}", file=sys.stderr)
    sys.exit(1)


# --- Authentication -----------------------------------------------------------------------------

def key_ids():
    key, issuer = os.environ.get("ASC_KEY_ID"), os.environ.get("ASC_ISSUER_ID")
    if not (key and issuer):
        path = os.path.expanduser("~/.appstoreconnect/lagoonair.env")
        try:
            for line in open(path):
                m = re.match(r"\s*(?:export\s+)?(ASC_KEY_ID|ASC_ISSUER_ID)=[\"']?([^\"'\s#]+)", line)
                if m:
                    if m.group(1) == "ASC_KEY_ID":
                        key = key or m.group(2)
                    else:
                        issuer = issuer or m.group(2)
        except OSError:
            pass
    if not (key and issuer):
        die("no API key: set ASC_KEY_ID and ASC_ISSUER_ID in ~/.appstoreconnect/lagoonair.env")
    return key, issuer


_token = {"value": None}
TOKEN_REFRESH_MARGIN = 60


def jwt_times(jwt):
    """Read scheduling claims only; altool supplies the signed token, unchanged."""
    try:
        _, payload, _ = jwt.split(".")
        claims = json.loads(base64.b64decode(
            payload + "=" * (-len(payload) % 4), altchars=b"-_", validate=True))
        # altool's tokens carry exp (a float) and no iat, so iat is optional.
        exp = claims["exp"]
        iat = claims.get("iat")
        times = (exp,) if iat is None else (iat, exp)
        if any(isinstance(v, bool) or not isinstance(v, (int, float)) or not math.isfinite(v)
               for v in times) or (iat is not None and exp <= iat):
            raise ValueError("invalid token times")
        return iat, exp
    except (ValueError, KeyError, TypeError, OverflowError, binascii.Error):
        # Never include the token or decoded payload in an error.
        die("altool returned a token without a valid exp claim")


def mint_token():
    """Ask altool for a JWT without exposing its output or key material."""
    key, issuer = key_ids()
    out = subprocess.run(
        ["xcrun", "altool", "--generate-jwt", "--apiKey", key, "--apiIssuer", issuer],
        capture_output=True, text=True,
    )
    jwt = ""
    for line in (out.stdout + "\n" + out.stderr).splitlines():
        if line.startswith("eyJ"):
            jwt = line.strip()
    if not jwt:
        die("could not make a token from the API key (is the .p8 in ~/.appstoreconnect/private_keys/?)")
    return jwt


def token(force=False, mint=None):
    """Refresh against the JWT's expiry, including tokens returned by a new process."""
    had_cached_token = bool(_token["value"])
    if had_cached_token and not force:
        _, exp = jwt_times(_token["value"])
        if exp - time.time() >= TOKEN_REFRESH_MARGIN:
            return _token["value"]
    jwt = (mint or mint_token)()
    iat, exp = jwt_times(jwt)
    remaining = exp - time.time()
    # The installed altool(1) documents no force-generation or token-cache clearing option.
    # force bypasses our cache; if altool still returns an old JWT, call() retries one 401.
    warning = "; altool returned a near-expired token" if remaining < TOKEN_REFRESH_MARGIN else ""
    reason = "forced after HTTP 401" if force else (
        "expiry within a minute" if had_cached_token else "initial request")
    if had_cached_token or warning:
        print(f"App Store Connect token remint ({reason}): iat={iat}, exp={exp}, "
              f"remaining={remaining:.0f}s{warning}", file=sys.stderr)
    _token["value"] = jwt
    return jwt


# --- HTTP ---------------------------------------------------------------------------------------

class ApiError(Exception):
    def __init__(self, status, errors):
        self.status = status
        self.errors = errors
        super().__init__("; ".join(f"{e.get('title')}: {e.get('detail')}" for e in errors) or f"HTTP {status}")


def call(method, path, body=None, query=None, retries=3, raw=False):
    """raw: the response body as text (a CSV of offer codes), not JSON."""
    url = API + path
    if query:
        url += "?" + urllib.parse.urlencode(query)
    data = json.dumps(body).encode() if body is not None else None
    attempt, auth_retried, force_token = 0, False, False
    while True:
        req = urllib.request.Request(url, data=data, method=method)
        req.add_header("Authorization", "Bearer " + token(force=force_token))
        force_token = False
        if data is not None:
            req.add_header("Content-Type", "application/json")
        if raw:
            req.add_header("Accept", "text/csv")
        try:
            with urllib.request.urlopen(req, timeout=60) as resp:
                body_bytes = resp.read()
                if raw:
                    return body_bytes.decode()
                return json.loads(body_bytes) if body_bytes else {}
        except urllib.error.HTTPError as err:
            err_body = err.read()
            err.close()
            try:
                errors = json.loads(err_body).get("errors", [])
            except ValueError:
                errors = []
            if err.code == 401 and not auth_retried:
                auth_retried, force_token = True, True
                continue
            if err.code in (429, 500, 502, 503) and attempt < retries:
                time.sleep(2 * (attempt + 1))
                attempt += 1
                continue
            raise ApiError(err.code, errors)
        except urllib.error.URLError as err:
            if attempt < retries:
                time.sleep(2 * (attempt + 1))
                attempt += 1
                continue
            die(f"cannot reach App Store Connect: {err.reason}")


def get_all(path, query=None):
    items, q = [], dict(query or {})
    q.setdefault("limit", 200)
    page = call("GET", path, query=q)
    items += page.get("data", [])
    while page.get("links", {}).get("next"):
        nxt = page["links"]["next"]
        page = call("GET", nxt[len(API):])
        items += page.get("data", [])
    return items


# --- The app record -----------------------------------------------------------------------------

def find_app():
    """The app record for BUNDLE_ID as (id, attributes), or None when there isn't one. One GET, read
    only. The bundle ID is compared again here, so a record whose bundle ID only starts the same (an
    extension, say) never counts."""
    apps = get_all("/v1/apps", {"filter[bundleId]": BUNDLE_ID})
    exact = [a for a in apps if (a.get("attributes") or {}).get("bundleId") == BUNDLE_ID]
    if len(exact) > 1:
        die(f"{len(exact)} app records have the bundle ID {BUNDLE_ID}; expected one")
    if not exact:
        return None
    if not re.fullmatch(r"[0-9]+", str(exact[0].get("id", ""))):
        die(f"App Store Connect returned an app record for {BUNDLE_ID} without a numeric id")
    return str(exact[0]["id"]), exact[0]["attributes"]


_app = {"id": None}


def app_id():
    """The app record's id, looked up once per run. No record: the message, and exit 2."""
    if _app["id"] is None:
        found = find_app()
        if found is None:
            print(f"no app record for {BUNDLE_ID}")
            sys.exit(NO_APP_RECORD)
        _app["id"] = found[0]
    return _app["id"]


# --- Commands -----------------------------------------------------------------------------------

def cmd_check(_):
    print(app_id())


def find_builds(version, build, platform):
    q = {"filter[app]": app_id(), "include": "preReleaseVersion",
         "filter[version]": str(build), "filter[preReleaseVersion.version]": version,
         "filter[preReleaseVersion.platform]": PLATFORMS[platform], "limit": 10}
    return call("GET", "/v1/builds", query=q).get("data", [])


def cmd_builds(_):
    q = {"filter[app]": app_id(), "include": "preReleaseVersion", "sort": "-uploadedDate", "limit": 15}
    resp = call("GET", "/v1/builds", query=q)
    pre = {i["id"]: i["attributes"] for i in resp.get("included", []) if i["type"] == "preReleaseVersions"}
    for b in resp.get("data", []):
        a = b["attributes"]
        p = pre.get(b["relationships"]["preReleaseVersion"]["data"]["id"], {}) if b["relationships"].get(
            "preReleaseVersion", {}).get("data") else {}
        print(f"{p.get('version', '?'):8} ({a.get('version')})  {p.get('platform', '?'):7} "
              f"{a.get('processingState'):11} uploaded {a.get('uploadedDate', '')[:19]}"
              f"{'  expired' if a.get('expired') else ''}")


def cmd_wait_build(args):
    deadline = time.time() + args.timeout
    last = None
    while True:
        builds = find_builds(args.version, args.build, args.platform)
        state = builds[0]["attributes"]["processingState"] if builds else "NOT_FOUND_YET"
        if state != last:
            print(f"Build {args.version} ({args.build}) {args.platform}: {state}", flush=True)
            last = state
        if state == "VALID":
            return
        if state in ("INVALID", "FAILED"):
            die("App Store Connect rejected the build while processing it; see the email to the "
                "account holder or the build in App Store Connect")
        if time.time() > deadline:
            die(f"still {state} after {args.timeout // 60} minutes; run the command again later")
        time.sleep(30)


def ensure_group(name):
    groups = get_all(f"/v1/apps/{app_id()}/betaGroups")
    for g in groups:
        if g["attributes"]["name"] == name:
            if not g["attributes"].get("isInternalGroup"):
                die(f"a group called '{name}' exists but it isn't an internal group; pick another name")
            print(f"Group '{name}': exists")
            return g["id"]
    body = {"data": {"type": "betaGroups",
                     "attributes": {"name": name, "isInternalGroup": True, "hasAccessToAllBuilds": True,
                                    "publicLinkEnabled": False, "feedbackEnabled": True},
                     "relationships": {"app": {"data": {"type": "apps", "id": app_id()}}}}}
    gid = call("POST", "/v1/betaGroups", body)["data"]["id"]
    print(f"Group '{name}': created (internal, gets every build, no public link)")
    return gid


def person(user):
    a = user["attributes"]
    return a["username"], a.get("firstName", ""), a.get("lastName", "")


def ensure_tester(group_id, email, first, last):
    """Puts the person in the group. Returns False, with a message, if App Store Connect refuses.
    Messages name the person and never print their email."""
    who = f"{first} {last}".strip() or "the tester"
    members = get_all(f"/v1/betaGroups/{group_id}/betaTesters")
    if any(m["attributes"].get("email", "").lower() == email.lower() for m in members):
        print(f"Tester {who}: already in the group")
        return True
    existing = get_all("/v1/betaTesters", {"filter[email]": email})
    group = {"type": "betaGroups", "id": group_id}
    try:
        if existing:
            call("POST", f"/v1/betaTesters/{existing[0]['id']}/relationships/betaGroups", {"data": [group]})
        else:
            body = {"data": {"type": "betaTesters",
                             "attributes": {"email": email, "firstName": first, "lastName": last},
                             "relationships": {"betaGroups": {"data": [group]}}}}
            call("POST", "/v1/betaTesters", body)
    except ApiError as err:
        print(f"WARNING: could not put {who} in the group ({err.status}: {err}). Add them by hand: "
              f"App Store Connect, {APP_NAME}, TestFlight, Internal Testing.")
        return False
    print(f"Tester {who}: added to the group")
    return True


def set_whats_new(build_id, text):
    locs = call("GET", f"/v1/builds/{build_id}/betaBuildLocalizations").get("data", [])
    for loc in locs:
        if loc["attributes"]["locale"] == "en-US":
            call("PATCH", f"/v1/betaBuildLocalizations/{loc['id']}",
                 {"data": {"type": "betaBuildLocalizations", "id": loc["id"], "attributes": {"whatsNew": text}}})
            print("What to Test: updated")
            return
    call("POST", "/v1/betaBuildLocalizations", {"data": {
        "type": "betaBuildLocalizations", "attributes": {"locale": "en-US", "whatsNew": text},
        "relationships": {"build": {"data": {"type": "builds", "id": build_id}}}}})
    print("What to Test: set")


def cmd_users(_):
    for u in get_all("/v1/users"):
        a = u["attributes"]
        print(f"user        {a.get('firstName', '')} {a.get('lastName', '')}".rstrip()
              + f" | {', '.join(a.get('roles', []))} | all apps: {a.get('allAppsVisible')}")
    try:
        invitations = get_all("/v1/userInvitations")
    except ApiError as err:
        print(f"invitations: not readable ({err.status})")
        invitations = []
    for i in invitations:
        a = i["attributes"]
        print(f"invited     {a.get('firstName', '')} {a.get('lastName', '')}".rstrip()
              + f" | {', '.join(a.get('roles', []))} | expires {a.get('expirationDate', '')[:10]}")
    if not invitations:
        print("no pending invitations")


def setup_group(name, all_users=False):
    """Makes sure the internal group exists with the account holder on it, and with --all-users every
    App Store Connect user of the team, so nobody types a tester's email. Returns the group id and
    whether everyone is in it."""
    gid = ensure_group(name)
    users = get_all("/v1/users")
    holders = [person(u) for u in users if "ACCOUNT_HOLDER" in u["attributes"].get("roles", [])]
    if not holders:
        die("could not find the account holder among the App Store Connect users")
    people = holders[:1] + ([person(u) for u in users] if all_users else [])
    ok, seen = True, set()
    for email, first, last in people:
        if email.lower() in seen:
            continue
        seen.add(email.lower())
        ok = ensure_tester(gid, email, first, last) and ok
    return gid, ok


def cmd_group(args):
    _, ok = setup_group(args.group, args.all_users)
    if not ok:
        sys.exit(1)


def cmd_testflight(args):
    if args.notes is not None:
        text = args.notes
    else:
        with open(args.notes_file) as f:
            text = f.read()
    text = text.strip()
    if not text:
        die("the What to Test text is empty")
    if len(text) > 4000:
        die("What to Test is limited to 4000 characters")
    builds = find_builds(args.version, args.build, args.platform)
    if not builds:
        die(f"build {args.version} ({args.build}) for {args.platform} isn't in App Store Connect yet")
    if builds[0]["attributes"]["processingState"] != "VALID":
        die(f"build is {builds[0]['attributes']['processingState']}; wait for it to finish processing")
    build_id = builds[0]["id"]

    gid, testers_ok = setup_group(args.group, args.all_users)
    set_whats_new(build_id, text)
    try:
        call("POST", f"/v1/betaGroups/{gid}/relationships/builds",
             {"data": [{"type": "builds", "id": build_id}]})
        print(f"Build {args.version} ({args.build}): added to '{args.group}'")
    except ApiError:
        # A group that gets every build already has it, and App Store Connect says so with a 4xx.
        print(f"Build {args.version} ({args.build}): in '{args.group}' (the group gets every build)")
    if not testers_ok:
        print("WARNING: the group is missing someone; see above. The build is uploaded and processed.")
        sys.exit(1)


# --- TestFlight feedback ------------------------------------------------------------------------

FEEDBACK_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))),
                            "build", "feedback")
# (what we call it, App Store Connect's type, the field only that type has)
FEEDBACK_KINDS = (("crash", "betaFeedbackCrashSubmissions", "crashLog"),
                  ("screenshot", "betaFeedbackScreenshotSubmissions", "screenshots"))
# The only submission fields asked for, and the only ones read. A submission also has the tester's
# email, and its tester relationship has their name. Neither is asked for, included or read.
FEEDBACK_FIELDS = ("createdDate", "comment", "deviceModel", "osVersion", "appUptimeInMilliseconds",
                   "devicePlatform", "build")
OS_NAMES = {"IOS": "iOS", "MAC_OS": "macOS", "VISION_OS": "visionOS", "TV_OS": "tvOS"}
EMAIL_SHAPE = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)*\.[A-Za-z]{2,}")


def scrub(text):
    """Belt and braces for text a tester or a device wrote: anything shaped like an email goes."""
    return EMAIL_SHAPE.sub("[email removed]", text if isinstance(text, str) else "")


def when(date):
    """"2026-11-16T14:16:05.123-08:00" as "2026-11-16 14:16 -08:00", and Z as UTC."""
    m = re.match(r"(\d{4}-\d\d-\d\d)T(\d\d:\d\d)(?::\d\d(?:\.\d+)?)?(Z|[+-]\d\d:?\d\d)?$", date)
    if not m:
        return date or "undated"
    return f"{m.group(1)} {m.group(2)} {'UTC' if m.group(3) == 'Z' else m.group(3) or ''}".rstrip()


def instant(date):
    """For sorting: seconds since 1970, or 0 for a date that doesn't parse."""
    try:
        return datetime.datetime.fromisoformat(date).timestamp()
    except ValueError:
        return 0


def uptime(ms):
    if isinstance(ms, bool) or not isinstance(ms, (int, float)) or not math.isfinite(ms) or ms < 0:
        return "?"
    hours, rest = divmod(int(ms // 1000), 3600)
    minutes, seconds = divmod(rest, 60)
    return f"{hours}h {minutes:02d}m {seconds:02d}s" if hours else f"{minutes}m {seconds:02d}s"


def build_names(build_ids):
    """Build id to "0.1.0 (40)", in one read."""
    if not build_ids:
        return {}
    resp = call("GET", "/v1/builds", query={"filter[id]": ",".join(sorted(build_ids)),
                                           "include": "preReleaseVersion", "limit": 200})
    pre = {i["id"]: i.get("attributes") or {} for i in resp.get("included", [])
           if i.get("type") == "preReleaseVersions"}
    names = {}
    for b in resp.get("data", []):
        p = ((b.get("relationships") or {}).get("preReleaseVersion") or {}).get("data") or {}
        version = pre.get(p.get("id"), {}).get("version", "?")
        names[b["id"]] = f"{version} ({(b.get('attributes') or {}).get('version', '?')})"
    return names


def save_crash_log(submission_id, day):
    """Saves the submission's crash log and returns where, or why there's none."""
    try:
        resp = call("GET", f"/v1/betaFeedbackCrashSubmissions/{submission_id}/crashLog")
    except ApiError as err:
        return f"not available ({err.status})"
    attributes = (resp.get("data") or {}).get("attributes") or {}
    text = attributes.get("logText")
    if not isinstance(text, str) or not text.strip():
        # Field names only, so a change in Apple's shape shows without printing anything in it.
        return f"no log text (fields: {', '.join(sorted(attributes)) or 'none'})"
    # A .ips log is JSON (a header line, then the body); the older .crash format is plain text.
    ext = ".ips" if text.lstrip().startswith("{") else ".crash"
    name = f"{day}-{re.sub(r'[^A-Za-z0-9_-]', '_', submission_id)}{ext}"
    os.makedirs(FEEDBACK_DIR, exist_ok=True)
    path = os.path.join(FEEDBACK_DIR, name)
    with open(path, "w") as f:
        f.write(scrub(text))
    root = os.path.dirname(os.path.dirname(FEEDBACK_DIR))
    return os.path.relpath(path, root) if path.startswith(root + os.sep) else path


def cmd_feedback(_):
    submissions = []
    for kind, api_type, own_field in FEEDBACK_KINDS:
        query = {"sort": "-createdDate", "include": "build", "fields[builds]": "version",
                 f"fields[{api_type}]": ",".join(FEEDBACK_FIELDS + (own_field,))}
        for item in get_all(f"/v1/apps/{app_id()}/{api_type}", query):
            a = item.get("attributes") or {}
            build = (((item.get("relationships") or {}).get("build") or {}).get("data") or {}).get("id")
            # Copy only the fields read below, so nothing else in the response can be printed or saved.
            submissions.append({
                "kind": kind, "id": str(item.get("id", "")), "build": build,
                "date": str(a.get("createdDate") or ""), "comment": a.get("comment"),
                "device": a.get("deviceModel") or "?",
                "os": f"{OS_NAMES.get(a.get('devicePlatform'), a.get('devicePlatform') or '?')} "
                      f"{a.get('osVersion') or '?'}",
                "uptime": uptime(a.get("appUptimeInMilliseconds")),
                "screenshots": len(a.get("screenshots") or []),
            })
    if not submissions:
        print("no TestFlight feedback yet")
        return
    names = build_names({s["build"] for s in submissions if s["build"]})
    submissions.sort(key=lambda s: instant(s["date"]), reverse=True)
    crashes = sum(s["kind"] == "crash" for s in submissions)
    print(f"{len(submissions)} TestFlight feedback submission{'s' if len(submissions) != 1 else ''} "
          f"({crashes} crash, {len(submissions) - crashes} screenshot), newest first")
    for s in submissions:
        print()
        print(f"{s['kind']:10}  {when(s['date'])}  build {names.get(s['build'], '?')}  "
              f"{s['device']}  {s['os']}  app up {s['uptime']}  id {s['id']}")
        lines = scrub(s["comment"]).strip().splitlines() or ["(none)"]
        print(f"  comment: {lines[0]}")
        for line in lines[1:]:
            print(f"           {line}")
        if s["kind"] == "crash":
            print(f"  crash log: {save_crash_log(s['id'], s['date'][:10] or 'undated')}")
        else:
            print(f"  screenshots: {s['screenshots']} (App Store Connect, {APP_NAME}, TestFlight, Feedback)")


# --- App Store screenshots ----------------------------------------------------------------------

# The display types the API accepts for an app screenshot set (the App ones; read from its own error
# for an unknown value). There is no APP_IPHONE_69: the 6.9 inch frames go in APP_IPHONE_67.
DISPLAY_TYPES = (
    "APP_IPHONE_67", "APP_IPHONE_65", "APP_IPHONE_61", "APP_IPHONE_58", "APP_IPHONE_55",
    "APP_IPHONE_47", "APP_IPHONE_40", "APP_IPHONE_35", "APP_IPHONE_DUO",
    "APP_IPAD_PRO_3GEN_129", "APP_IPAD_PRO_3GEN_11", "APP_IPAD_PRO_129", "APP_IPAD_105", "APP_IPAD_97",
    "APP_DESKTOP", "APP_APPLE_TV", "APP_APPLE_VISION_PRO",
    "APP_WATCH_ULTRA", "APP_WATCH_SERIES_10", "APP_WATCH_SERIES_7", "APP_WATCH_SERIES_4",
    "APP_WATCH_SERIES_3")
# A version App Store Connect lets you edit: one being prepared, or one sent back (rejected by App Review, or
# pulled from review by the developer), whose metadata and build can change before it's resubmitted.
EDITABLE_STATES = ("PREPARE_FOR_SUBMISSION", "REJECTED", "METADATA_REJECTED", "DEVELOPER_REJECTED", "INVALID_BINARY")
UPLOAD_WAIT = 300   # seconds to wait for Apple to process an uploaded frame


def png_size(path):
    with open(path, "rb") as f:
        head = f.read(24)
    if head[:8] != b"\x89PNG\r\n\x1a\n" or head[12:16] != b"IHDR":
        return None
    return int.from_bytes(head[16:20], "big"), int.from_bytes(head[20:24], "big")


def send_parts(path, operations):
    """PUT each piece of the file to the URL Apple gave for it. These URLs are pre-signed: no token."""
    with open(path, "rb") as f:
        for op in operations:
            f.seek(op["offset"])
            chunk = f.read(op["length"])
            for attempt in range(4):
                req = urllib.request.Request(op["url"], data=chunk, method=op["method"])
                for h in op.get("requestHeaders") or []:
                    req.add_header(h["name"], h["value"])
                try:
                    with urllib.request.urlopen(req, timeout=120):
                        break
                except (urllib.error.HTTPError, urllib.error.URLError) as err:
                    if attempt == 3:
                        die(f"uploading {os.path.basename(path)} failed ({getattr(err, 'code', err)})")
                    time.sleep(2 * (attempt + 1))


def upload_asset(collection, rtype, made, path):
    """Send the reserved asset's parts, commit the upload and return its checksum."""
    md5 = hashlib.md5()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            md5.update(chunk)
    checksum = md5.hexdigest()
    send_parts(path, made["attributes"]["uploadOperations"])
    call("PATCH", f"{collection}/{made['id']}", {"data": {
        "type": rtype, "id": made["id"], "attributes": {"uploaded": True, "sourceFileChecksum": checksum}}})
    return checksum


def reserve_and_upload(collection, rtype, relationship, path):
    """Reserve an asset under `collection` (a /v1 path), send the bytes and commit. Returns its id."""
    body = {"data": {"type": rtype,
                     "attributes": {"fileName": os.path.basename(path), "fileSize": os.path.getsize(path)},
                     "relationships": relationship}}
    made = call("POST", collection, body)["data"]
    upload_asset(collection, rtype, made, path)
    return made["id"]


def wait_asset(collection, asset_id):
    """Poll until Apple has processed the asset. Returns (state, error text)."""
    deadline = time.time() + UPLOAD_WAIT
    while True:
        a = call("GET", f"{collection}/{asset_id}")["data"]["attributes"]
        st = a.get("assetDeliveryState") or {}
        state = st.get("state", "?")
        if state == "COMPLETE":
            return state, ""
        if state == "FAILED":
            errs = "; ".join(f"{e.get('code')}: {e.get('description')}" for e in st.get("errors") or [])
            return state, errs or "no error given"
        if time.time() > deadline:
            return state, f"still {state} after {UPLOAD_WAIT} seconds"
        time.sleep(3)


def app_store_versions(platform):
    return get_all(f"/v1/apps/{app_id()}/appStoreVersions", {"filter[platform]": PLATFORMS[platform]})


def editable_versions(platform):
    return [v for v in app_store_versions(platform) if v["attributes"].get("appStoreState") in EDITABLE_STATES]


def editable_version(platform):
    found = editable_versions(platform)
    if len(found) != 1:
        die(f"expected one {platform} App Store version in {'/'.join(EDITABLE_STATES)}, found {len(found)}")
    return found[0]


def cmd_screenshots(args):
    files = sorted(glob.glob(os.path.join(args.dir, args.glob)), key=os.path.basename)
    files = [f for f in files if f.lower().endswith(".png") and os.path.isfile(f)]
    if not files:
        die(f"no PNG files matching {args.glob} in {args.dir}")
    if args.page:
        # A custom product page: its version still in Prepare for Submission, and that version's localization.
        if args.platform != "ios":
            die("custom product pages are iPhone and iPad only (--platform ios)")
        pversions = get_all(f"/v1/appCustomProductPages/{args.page}/appCustomProductPageVersions")
        editable = [v for v in pversions if v["attributes"].get("state") in EDITABLE_STATES]
        if len(editable) != 1:
            states = ", ".join(v["attributes"].get("state") or "?" for v in pversions) or "none"
            die(f"expected one version of page {args.page} in {'/'.join(EDITABLE_STATES)} (found: {states})")
        pversion = editable[0]
        vstr = f"custom page {args.page} ({pversion['attributes'].get('state')})"
        locs = get_all(f"/v1/appCustomProductPageVersions/{pversion['id']}/appCustomProductPageLocalizations")
        loc_type, loc_rel = "appCustomProductPageLocalizations", "appCustomProductPageLocalization"
    else:
        version = editable_version(args.platform)
        vstr = f"{version['attributes']['versionString']} ({version['attributes']['appStoreState']})"
        locs = get_all(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations")
        loc_type, loc_rel = "appStoreVersionLocalizations", "appStoreVersionLocalization"
    loc = next((l for l in locs if l["attributes"]["locale"] == args.locale), None)
    if loc is None:
        die(f"{vstr} has no {args.locale} localization")
    sets = get_all(f"/v1/{loc_type}/{loc['id']}/appScreenshotSets")
    shot_set = next((s for s in sets if s["attributes"]["screenshotDisplayType"] == args.display_type), None)
    existing = get_all(f"/v1/appScreenshotSets/{shot_set['id']}/appScreenshots") if shot_set else []

    print(f"{APP_NAME} {args.platform} {vstr}, {args.locale}, {args.display_type}")
    print(f"set: {'exists, ' + str(len(existing)) + ' frame(s)' if shot_set else 'would be created'}"
          + (f"; --replace deletes those {len(existing)}" if args.replace and existing else ""))
    # What the set holds now, by name and checksum, so a dry run shows whether these files are already up.
    held = {}
    for i, shot in enumerate(existing, 1):
        attrs = shot.get("attributes") or {}
        checksum = attrs.get("sourceFileChecksum") or ""
        held.setdefault(checksum, i)
        print(f"  held {i}. {attrs.get('fileName') or '?'}  {attrs.get('fileSize') or '?'} bytes  md5 {checksum or '?'}")
    for i, f in enumerate(files, 1):
        size = png_size(f)
        with open(f, "rb") as fh:
            digest = hashlib.md5(fh.read()).hexdigest()
        same = f"  (same as held {held[digest]})" if digest in held else ""
        print(f"  {i:2}. {os.path.basename(f)}  {os.path.getsize(f)} bytes  "
              f"{'%dx%d' % size if size else 'not a PNG?'}{same}")
    if args.dry_run:
        print("dry run: nothing changed")
        return

    if shot_set is None:
        shot_set = call("POST", "/v1/appScreenshotSets", {"data": {
            "type": "appScreenshotSets", "attributes": {"screenshotDisplayType": args.display_type},
            "relationships": {loc_rel: {
                "data": {"type": loc_type, "id": loc["id"]}}}}})["data"]
        print("set: created")
    if args.replace:
        for e in existing:
            call("DELETE", f"/v1/appScreenshots/{e['id']}")
        print(f"deleted {len(existing)} existing frame(s) from the set")
        existing = []
    rel = {"appScreenshotSet": {"data": {"type": "appScreenshotSets", "id": shot_set["id"]}}}
    ids = []
    for f in files:
        name = os.path.basename(f)
        ids.append((reserve_and_upload("/v1/appScreenshots", "appScreenshots", rel, f), name))
        print(f"uploaded {name}", flush=True)
    failed, good = 0, []
    for aid, name in ids:
        state, why = wait_asset("/v1/appScreenshots", aid)
        print(f"  {name}: {state}" + (f" ({why})" if why else ""))
        if state == "COMPLETE":
            good.append(aid)
        else:
            failed += 1
    order = [e["id"] for e in existing] + good
    if good and not failed:
        # Apple refuses a reorder while a failed frame is in the set, so only a clean set is reordered.
        call("PATCH", f"/v1/appScreenshotSets/{shot_set['id']}/relationships/appScreenshots",
             {"data": [{"type": "appScreenshots", "id": i} for i in order]})
        print(f"order set to filename order ({len(good)} frame(s))")
    if failed:
        die(f"{failed} frame(s) did not process; run again with --replace")


# --- App Store text: the subtitle and keywords --------------------------------------------------

SUBTITLE_LIMIT = 30
KEYWORDS_LIMIT = 100


def editable_app_info():
    """The app info in Prepare for Submission, which holds the name and subtitle the next version
    ships with. App Store Connect calls its state `state` now and `appStoreState` before."""
    infos = get_all(f"/v1/apps/{app_id()}/appInfos")
    found = [i for i in infos
             if (i["attributes"].get("state") or i["attributes"].get("appStoreState")) in EDITABLE_STATES]
    if len(found) != 1:
        die(f"expected one app info in {'/'.join(EDITABLE_STATES)}, found {len(found)}")
    return found[0]


def localization(path, locale, what):
    loc = next((l for l in get_all(path) if l["attributes"].get("locale") == locale), None)
    if loc is None:
        die(f"{what} has no {locale} localization")
    return loc


def metadata_targets(args):
    """Only reads. The app info's localization, and (platform, version or None, localization or None)
    for each platform asked for; None when the platform has no editable version."""
    info = editable_app_info()
    info_loc = localization(f"/v1/appInfos/{info['id']}/appInfoLocalizations", args.locale, "the app info")
    rows = []
    for platform in (PLATFORMS if args.platform == "all" else (args.platform,)):
        found = editable_versions(platform)
        if len(found) != 1:
            rows.append((platform, None, None))
            continue
        loc = localization(f"/v1/appStoreVersions/{found[0]['id']}/appStoreVersionLocalizations",
                           args.locale, f"the {platform} version")
        rows.append((platform, found[0], loc))
    return info, info_loc, rows


def words(text):
    return set(re.findall(r"[a-z0-9]+", (text or "").lower()))


def show_metadata(info, info_loc, rows, locale):
    a = info_loc["attributes"]
    state = info["attributes"].get("state") or info["attributes"].get("appStoreState")
    subtitle = a.get("subtitle") or ""
    print(f"{APP_NAME} App Store text, {locale}")
    print(f"name      app info ({state}): {a.get('name') or '(empty)'}")
    print(f"subtitle  app info ({state}): {subtitle or '(empty)'}  [{len(subtitle)} of {SUBTITLE_LIMIT}]")
    taken = words(a.get("name")) | words(subtitle)
    for platform, version, loc in rows:
        if version is None:
            print(f"keywords  {platform}: no version in {'/'.join(EDITABLE_STATES)}")
            continue
        v = version["attributes"]
        keywords = loc["attributes"].get("keywords") or ""
        print(f"keywords  {platform} {v.get('versionString')} ({v.get('appStoreState')}): "
              f"{keywords or '(empty)'}  [{len(keywords)} of {KEYWORDS_LIMIT}]")
        repeats = sorted(words(keywords.replace(",", " ")) & taken)
        if repeats:
            print(f"          repeats a word from the name or subtitle: {', '.join(repeats)}")


def cmd_metadata(args):
    wanted = {}
    for field, text, limit in (("subtitle", args.subtitle, SUBTITLE_LIMIT),
                               ("keywords", args.keywords, KEYWORDS_LIMIT)):
        if text is None:
            continue
        text = text.strip()
        if not text or len(text) > limit:
            die(f"the {field} must be 1 to {limit} characters; this one is {len(text)}")
        wanted[field] = text

    info, info_loc, rows = metadata_targets(args)
    show_metadata(info, info_loc, rows, args.locale)
    if not wanted:
        return
    missing = [p for p, v, _ in rows if v is None]
    if "keywords" in wanted and missing:
        die(f"no editable {' or '.join(missing)} version, so no keywords were set; nothing changed")

    # Reads are done and every target exists; now the writes, the subtitle first.
    if "subtitle" in wanted:
        call("PATCH", f"/v1/appInfoLocalizations/{info_loc['id']}", {"data": {
            "type": "appInfoLocalizations", "id": info_loc["id"],
            "attributes": {"subtitle": wanted["subtitle"]}}})
    if "keywords" in wanted:
        for _, _, loc in rows:
            call("PATCH", f"/v1/appStoreVersionLocalizations/{loc['id']}", {"data": {
                "type": "appStoreVersionLocalizations", "id": loc["id"],
                "attributes": {"keywords": wanted["keywords"]}}})

    print()
    print("App Store Connect now holds:")
    info, info_loc, rows = metadata_targets(args)
    show_metadata(info, info_loc, rows, args.locale)
    held = {"subtitle": [info_loc["attributes"].get("subtitle") or ""],
            "keywords": [loc["attributes"].get("keywords") or "" for _, _, loc in rows if loc]}
    off = [field for field, text in wanted.items() if any(h != text for h in held[field])]
    if off:
        die(f"App Store Connect doesn't hold the {' or the '.join(off)} that was sent; see above")


# --- App Store version, version text and release ------------------------------------------------

def check_attributes(item, wanted, what):
    held = (item or {}).get("attributes") or {}
    for field, value in wanted.items():
        if held.get(field) != value:
            die(f"App Store Connect didn't keep {field} for {what}")


def version_build(version_id):
    try:
        return call("GET", f"/v1/appStoreVersions/{version_id}/build").get("data")
    except ApiError as err:
        if err.status != 404:
            raise
        return None


def show_version(platform, version):
    a = version["attributes"]
    build = version_build(version["id"])
    name = "none"
    if build:
        name = build_names({build["id"]}).get(build["id"], f"? ({build['attributes']['version']})")
    print(f"{platform} {a['versionString']} {a['appStoreState']} {a.get('releaseType') or 'unknown'}, build {name}")


def cmd_version(args):
    versions = app_store_versions(args.platform)
    if args.rename_to:
        # A rejected or unsubmitted version takes a new number instead of a second record: 1.0.1, rejected
        # and pulled, became 1.1 with its frames, previews and text (docs/plans/1.1.md, Dec 2).
        version = editable_version(args.platform)
        old_name = version["attributes"]["versionString"]
        if any(v["attributes"]["versionString"] == args.rename_to for v in versions):
            die(f"{args.platform} {args.rename_to} already exists")
        print(f"rename {args.platform} {old_name} ({version['attributes']['appStoreState']}) to {args.rename_to}")
        if args.dry_run:
            print("dry run: nothing changed")
            return
        call("PATCH", f"/v1/appStoreVersions/{version['id']}", {"data": {
            "type": "appStoreVersions", "id": version["id"], "attributes": {"versionString": args.rename_to}}})
        held = next((v for v in app_store_versions(args.platform) if v["id"] == version["id"]), None)
        check_attributes(held, {"versionString": args.rename_to}, f"{args.platform} {args.rename_to}")
        print(f"renamed to {args.rename_to}")
        return
    if args.create is None:
        for version in versions:
            show_version(args.platform, version)
        if not versions:
            print(f"no {args.platform} App Store versions")
        return
    label = f"{args.platform} {args.create}"
    if any(v["attributes"]["versionString"] == args.create for v in versions):
        print(f"{label} already exists")
        return
    print(f"create {label}")
    if args.dry_run:
        print("dry run: nothing changed")
        return
    attrs = {"platform": PLATFORMS[args.platform], "versionString": args.create}
    made = call("POST", "/v1/appStoreVersions", {"data": {
        "type": "appStoreVersions", "attributes": attrs,
        "relationships": {"app": {"data": {"type": "apps", "id": app_id()}}}}})["data"]
    held = next((v for v in app_store_versions(args.platform) if v["id"] == made["id"]), None)
    check_attributes(held, attrs, label)
    print(f"created {label}")


def cmd_version_text_show(args):
    """Only reads. Prints one App Store version's text field (any state, live included), so a change can
    start from what App Store Connect holds rather than from a doc."""
    version = next((v for v in app_store_versions(args.platform)
                    if v["attributes"].get("versionString") == args.version), None)
    if version is None:
        die(f"no {args.platform} App Store version {args.version}")
    loc = localization(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations", args.locale,
                       f"{args.platform} {args.version}")
    print(loc["attributes"].get(args.field) or "", end="")


def cmd_version_text(args):
    wanted = {}
    fields = (("whatsNew", args.whats_new_file, 4000), ("description", args.description_file, 4000),
              ("promotionalText", args.promotional_file, 170))
    for field, path, limit in fields:
        if path is None:
            continue
        try:
            with open(path, encoding="utf-8", newline="") as f:
                text = f.read()
        except (OSError, UnicodeError) as err:
            die(f"cannot read {path}: {err}")
        if text.endswith("\r\n"):
            text = text[:-2]
        elif text.endswith(("\n", "\r")):
            text = text[:-1]
        if len(text) > limit:
            die(f"{field} is limited to {limit} characters, got {len(text)}")
        for char in text:
            if unicodedata.category(char) == "So" or "\u266d" <= char <= "\u266f":
                die(f"{field} has {unicodedata.name(char, 'unknown character')} (U+{ord(char):04X})")
        wanted[field] = text

    version = editable_version(args.platform)
    loc = localization(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations",
                       args.locale, f"the {args.platform} version")
    label = f"{args.platform} {version['attributes']['versionString']}, {args.locale}"
    print(label)
    for field, _, limit in fields:
        old = len(loc["attributes"].get(field) or "")
        if field in wanted:
            print(f"  {field}: {old} -> {len(wanted[field])} of {limit} characters")
        elif not wanted:
            print(f"  {field}: {old} of {limit} characters")
    if args.dry_run:
        print("dry run: nothing changed")
        return
    if not wanted:
        return
    path = f"/v1/appStoreVersionLocalizations/{loc['id']}"
    call("PATCH", path, {"data": {
        "type": "appStoreVersionLocalizations", "id": loc["id"], "attributes": wanted}})
    check_attributes(call("GET", path).get("data"), wanted, label)
    print("version text updated")


def cmd_release(args):
    version = editable_version(args.platform)
    vid, vstr = version["id"], version["attributes"]["versionString"]
    if args.build is None and args.release_type is None:
        show_version(args.platform, version)
        return

    build_id = None
    if args.build is not None:
        builds = [b for b in find_builds(vstr, args.build, args.platform)
                  if b["attributes"].get("processingState") == "VALID"]
        if len(builds) != 1:
            die(f"expected one VALID {args.platform} {vstr} build {args.build}, found {len(builds)}")
        build = builds[0]
        if build["attributes"].get("buildAudienceType") != "APP_STORE_ELIGIBLE":
            die(f"build {args.build} needs upload-testflight.sh --store")
        build_id = build["id"]
    release_type = args.release_type.replace("-", "_").upper() if args.release_type else None
    label = f"{args.platform} {vstr}"
    if build_id:
        print(f"{label}: attach build {args.build}")
    if release_type:
        print(f"{label}: set release type to {release_type}")
    if args.dry_run:
        print("dry run: nothing changed")
        return

    path = f"/v1/appStoreVersions/{vid}"
    if build_id:
        call("PATCH", f"{path}/relationships/build", {"data": {"type": "builds", "id": build_id}})
        if (version_build(vid) or {}).get("id") != build_id:
            die(f"App Store Connect didn't attach build {args.build} to {label}")
        print(f"attached build {args.build}")
    if release_type:
        attrs = {"releaseType": release_type}
        call("PATCH", path, {"data": {"type": "appStoreVersions", "id": vid, "attributes": attrs}})
        check_attributes(call("GET", path).get("data"), attrs, label)
        print(f"release type set to {release_type}")


# --- App Review submission ----------------------------------------------------------------------

SUBMITTABLE_STATES = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED"}
# A draft submission takes more items; one Apple sent back takes the fixes and goes again.
OPEN_SUBMISSION_STATES = {"READY_FOR_REVIEW", "UNRESOLVED_ISSUES"}


def draft_page_versions():
    """Custom product page versions App Review hasn't seen, as (page name, version ID)."""
    found = []
    for page in get_all(f"/v1/apps/{app_id()}/appCustomProductPages"):
        for version in get_all(f"/v1/appCustomProductPages/{page['id']}/appCustomProductPageVersions"):
            if version["attributes"].get("state") == "PREPARE_FOR_SUBMISSION":
                found.append((page["attributes"].get("name") or page["id"], version["id"]))
    return found


def submission_holds(submission_id):
    """The (type, ID) of everything a review submission's items point at."""
    page = call("GET", f"/v1/reviewSubmissions/{submission_id}/items",
                query={"include": "appStoreVersion,appCustomProductPageVersion", "limit": 50})
    held = set()
    for item in page.get("data") or []:
        for rel in (item.get("relationships") or {}).values():
            data = rel.get("data") if isinstance(rel, dict) else None
            if isinstance(data, dict):
                held.add((data["type"], data["id"]))
    return held


def cmd_submit(args):
    # Purchases Apple already approved need nothing here; a new image on one is reviewed on its own.
    version = editable_version(args.platform)
    vid, vstr = version["id"], version["attributes"]["versionString"]
    label = f"{args.platform} {vstr}"
    state = version["attributes"]["appStoreState"]
    if state not in SUBMITTABLE_STATES:
        die(f"{label} is {state}, not ready for App Review")
    build = version_build(vid)
    if not build:
        die(f"{label} has no build; attach one with release --build")
    platform = PLATFORMS[args.platform]
    wanted = [("appStoreVersion", "appStoreVersions", vid, f"{label} with build {build['attributes']['version']}")]
    if args.pages:
        wanted += [("appCustomProductPageVersion", "appCustomProductPageVersions", pid, f"custom page {name}")
                   for name, pid in draft_page_versions()]

    submissions = get_all(f"/v1/apps/{app_id()}/reviewSubmissions", {"filter[platform]": platform})
    busy = [s for s in submissions if s["attributes"].get("state") not in OPEN_SUBMISSION_STATES | {"COMPLETE"}]
    if busy:
        die(f"a {args.platform} submission is already {busy[0]['attributes']['state']}")
    draft = next((s for s in submissions if s["attributes"].get("state") in OPEN_SUBMISSION_STATES), None)
    held = submission_holds(draft["id"]) if draft else set()
    print(f"{'reuse' if draft else 'create'} a {args.platform} review submission")
    for _, kind, item_id, what in wanted:
        print(f"  {'already in' if (kind, item_id) in held else 'add'}: {what}")
    print("  then send it to App Review")
    if args.dry_run:
        print("dry run: nothing changed")
        return

    if draft:
        sid = draft["id"]
    else:
        sid = call("POST", "/v1/reviewSubmissions", {"data": {
            "type": "reviewSubmissions", "attributes": {"platform": platform},
            "relationships": {"app": {"data": {"type": "apps", "id": app_id()}}}}})["data"]["id"]
    for rel, kind, item_id, what in wanted:
        if (kind, item_id) in held:
            continue
        call("POST", "/v1/reviewSubmissionItems", {"data": {"type": "reviewSubmissionItems", "relationships": {
            "reviewSubmission": {"data": {"type": "reviewSubmissions", "id": sid}},
            rel: {"data": {"type": kind, "id": item_id}}}}})
        print(f"added {what}")
    missing = [what for _, kind, item_id, what in wanted if (kind, item_id) not in submission_holds(sid)]
    if missing:
        die(f"the submission doesn't hold {', '.join(missing)}; nothing sent")
    path = f"/v1/reviewSubmissions/{sid}"
    call("PATCH", path, {"data": {"type": "reviewSubmissions", "id": sid, "attributes": {"submitted": True}}})
    now = (call("GET", path).get("data") or {}).get("attributes", {}).get("state")
    if now in OPEN_SUBMISSION_STATES or not now:
        die(f"App Store Connect left the submission {now or 'unread'}")
    print(f"sent to App Review: {now}")


# --- App Store previews -------------------------------------------------------------------------

PREVIEW_MIME_TYPES = {".mp4": "video/mp4", ".mov": "video/quicktime"}
PREVIEW_LIMIT = 3
PREVIEW_WAIT = 15 * 60


def wait_preview(preview_id, name, checksum):
    next_progress = time.monotonic()
    deadline = next_progress + PREVIEW_WAIT
    while True:
        item = call("GET", f"/v1/appPreviews/{preview_id}")["data"]
        delivery = item["attributes"].get("assetDeliveryState") or {}
        state = delivery.get("state", "unknown")
        if state == "COMPLETE":
            check_attributes(item, {"sourceFileChecksum": checksum}, name)
            return
        if state == "FAILED":
            errors = ", ".join(f"{e.get('code')}: {e.get('description')}" for e in delivery.get("errors") or [])
            die(f"{name}: FAILED ({errors or 'no error given'})")
        now = time.monotonic()
        if now >= deadline:
            die(f"{name}: still {state} after 15 minutes")
        if now >= next_progress:
            print(f"  {name}: {state}", flush=True)
            next_progress = now + 60
        time.sleep(min(10, deadline - now))


def cmd_previews_remove(args):
    """Deletes every App Preview in one preview set of the editable version (one locale, one preview type),
    leaving the screenshots alone. The live version keeps its own previews."""
    version = editable_version(args.platform)
    vstr = f"{version['attributes']['versionString']} ({version['attributes']['appStoreState']})"
    loc = localization(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations", args.locale, vstr)
    sets = get_all(f"/v1/appStoreVersionLocalizations/{loc['id']}/appPreviewSets")
    preview_set = next((s for s in sets if s["attributes"].get("previewType") == args.preview_type), None)
    existing = get_all(f"/v1/appPreviewSets/{preview_set['id']}/appPreviews") if preview_set else []
    print(f"{APP_NAME} {args.platform} {vstr}, {args.locale}, {args.preview_type}: {len(existing)} preview(s)")
    for old in existing:
        print(f"  {(old.get('attributes') or {}).get('fileName') or old['id']}")
    if args.dry_run or not existing:
        print("dry run: nothing changed" if args.dry_run else "nothing to remove")
        return
    for old in existing:
        call("DELETE", f"/v1/appPreviews/{old['id']}")
    left = get_all(f"/v1/appPreviewSets/{preview_set['id']}/appPreviews")
    if left:
        die(f"{len(left)} preview(s) still in the set")
    print(f"removed {len(existing)} preview(s)")


def cmd_previews(args):
    files = sorted(glob.glob(os.path.join(args.dir, args.glob)), key=os.path.basename)
    files = [f for f in files if os.path.splitext(f)[1].lower() in PREVIEW_MIME_TYPES and os.path.isfile(f)]
    if not files:
        die(f"no MP4 or MOV files matching {args.glob} in {args.dir}")
    version = editable_version(args.platform)
    loc = localization(f"/v1/appStoreVersions/{version['id']}/appStoreVersionLocalizations",
                       args.locale, f"the {args.platform} version")
    set_path = f"/v1/appStoreVersionLocalizations/{loc['id']}/appPreviewSets"
    sets = get_all(set_path)
    preview_set = next((s for s in sets if s["attributes"]["previewType"] == args.preview_type), None)
    existing = get_all(f"/v1/appPreviewSets/{preview_set['id']}/appPreviews") if preview_set else []
    if len(files) + (0 if args.replace else len(existing)) > PREVIEW_LIMIT:
        die(f"a {args.preview_type} set can hold at most {PREVIEW_LIMIT} previews")

    v = version["attributes"]
    print(f"{APP_NAME} {args.platform} {v['versionString']} ({v['appStoreState']}), {args.locale}, {args.preview_type}")
    if preview_set is None:
        print("create preview set")
    else:
        print(f"preview set has {len(existing)} preview(s)")
    if args.replace and existing:
        print(f"delete {len(existing)} existing preview(s)")
    if args.frame_time is not None:
        print(f"preview frame time: {args.frame_time}")
    for path in files:
        print(f"  {os.path.basename(path)}  {os.path.getsize(path)} bytes")
    if args.dry_run:
        print("dry run: nothing changed")
        return

    if preview_set is None:
        attrs = {"previewType": args.preview_type}
        made = call("POST", "/v1/appPreviewSets", {"data": {
            "type": "appPreviewSets", "attributes": attrs,
            "relationships": {"appStoreVersionLocalization": {
                "data": {"type": "appStoreVersionLocalizations", "id": loc["id"]}}}}})["data"]
        preview_set = next((s for s in get_all(set_path) if s["id"] == made["id"]), None)
        check_attributes(preview_set, attrs, f"the {args.preview_type} set")
    listing = f"/v1/appPreviewSets/{preview_set['id']}/appPreviews"
    if args.replace:
        for old in existing:
            call("DELETE", f"/v1/appPreviews/{old['id']}")
            if any(p["id"] == old["id"] for p in get_all(listing)):
                die(f"App Store Connect didn't delete preview {old['id']}")

    for path in files:
        name = os.path.basename(path)
        attrs = {"fileName": name, "fileSize": os.path.getsize(path),
                 "mimeType": PREVIEW_MIME_TYPES[os.path.splitext(path)[1].lower()]}
        if args.frame_time is not None:
            attrs["previewFrameTimeCode"] = args.frame_time
        made = call("POST", "/v1/appPreviews", {"data": {
            "type": "appPreviews", "attributes": attrs,
            "relationships": {"appPreviewSet": {"data": {"type": "appPreviewSets", "id": preview_set["id"]}}}}})["data"]
        held = next((p for p in get_all(listing) if p["id"] == made["id"]), None)
        # Only the name is sure to read back before the upload; the rest shows once it's processed.
        check_attributes(held, {"fileName": name}, name)
        checksum = upload_asset("/v1/appPreviews", "appPreviews", made, path)
        wait_preview(made["id"], name, checksum)
    print(f"{len(files)} preview(s) complete")


def cmd_iap_review_screenshot(args):
    if not os.path.isfile(args.file):
        die(f"no such file: {args.file}")
    pid, a = args.product, app_id()
    subs = [s for g in get_all(f"/v1/apps/{a}/subscriptionGroups")
            for s in get_all(f"/v1/subscriptionGroups/{g['id']}/subscriptions")]
    sub = next((s for s in subs if s["attributes"].get("productId") == pid), None)
    if sub:
        kind, parent = "subscription", sub["id"]
        coll, rtype = "/v1/subscriptionAppStoreReviewScreenshots", "subscriptionAppStoreReviewScreenshots"
        rel = {"subscription": {"data": {"type": "subscriptions", "id": parent}}}
        current = f"/v1/subscriptions/{parent}/appStoreReviewScreenshot"
    else:
        iaps = get_all(f"/v1/apps/{a}/inAppPurchasesV2", {"filter[productId]": pid})
        iap = next((i for i in iaps if i["attributes"].get("productId") == pid), None)
        if iap is None:
            die(f"no subscription or in-app purchase with the product ID {pid}")
        kind, parent = "in-app purchase", iap["id"]
        coll = "/v1/inAppPurchaseAppStoreReviewScreenshots"
        rtype = "inAppPurchaseAppStoreReviewScreenshots"
        rel = {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": parent}}}
        current = f"/v2/inAppPurchases/{parent}/appStoreReviewScreenshot"
    try:
        old = (call("GET", current).get("data") or {}).get("id")
    except ApiError as err:
        if err.status != 404:
            raise
        old = None
    size = png_size(args.file)
    print(f"{pid}: {kind}, review screenshot {'exists, would be replaced' if old else 'none yet'}; "
          f"{os.path.basename(args.file)} {os.path.getsize(args.file)} bytes "
          f"{'%dx%d' % size if size else 'not a PNG?'}")
    if args.dry_run:
        print("dry run: nothing changed")
        return
    if old:
        call("DELETE", f"{coll}/{old}")
        print("deleted the old review screenshot")
    aid = reserve_and_upload(coll, rtype, rel, args.file)
    state, why = wait_asset(coll, aid)
    print(f"{pid}: {state}" + (f" ({why})" if why else ""))
    if state != "COMPLETE":
        die("the review screenshot did not process")


def cmd_iap_image(args):
    """A purchase's promotional image (1024 x 1024): the picture the App Store shows beside a promoted purchase
    and an offer-code redemption (docs/marketing/store/store-features.md). It replaces an existing one only with
    --replace."""
    if not os.path.isfile(args.file):
        die(f"no such file: {args.file}")
    size = png_size(args.file)
    if size != (1024, 1024):
        die(f"{os.path.basename(args.file)} is {'%dx%d' % size if size else 'not a PNG'}; Apple wants 1024x1024")
    pid, a = args.product, app_id()
    subs = [s for g in get_all(f"/v1/apps/{a}/subscriptionGroups")
            for s in get_all(f"/v1/subscriptionGroups/{g['id']}/subscriptions")]
    sub = next((s for s in subs if s["attributes"].get("productId") == pid), None)
    if sub:
        kind, coll, rtype = "subscription", "/v1/subscriptionImages", "subscriptionImages"
        rel = {"subscription": {"data": {"type": "subscriptions", "id": sub["id"]}}}
        listing = f"/v1/subscriptions/{sub['id']}/images"
    else:
        iaps = get_all(f"/v1/apps/{a}/inAppPurchasesV2", {"filter[productId]": pid})
        iap = next((i for i in iaps if i["attributes"].get("productId") == pid), None)
        if iap is None:
            die(f"no subscription or in-app purchase with the product ID {pid}")
        kind, coll, rtype = "in-app purchase", "/v1/inAppPurchaseImages", "inAppPurchaseImages"
        rel = {"inAppPurchase": {"data": {"type": "inAppPurchases", "id": iap["id"]}}}
        listing = f"/v2/inAppPurchases/{iap['id']}/images"
    old = get_all(listing)
    for o in old:
        at = o["attributes"]
        print(f"{pid}: has {at.get('fileName')} ({at.get('state') or (at.get('assetDeliveryState') or {}).get('state')})")
    print(f"{pid}: {kind}; {os.path.basename(args.file)} {os.path.getsize(args.file)} bytes 1024x1024")
    if old and not args.replace:
        die("it already has an image; pass --replace to swap it")
    if args.dry_run:
        print("dry run: nothing changed")
        return
    for o in old:
        call("DELETE", f"{coll}/{o['id']}")
        print(f"deleted {o['attributes'].get('fileName')}")
    aid = reserve_and_upload(coll, rtype, rel, args.file)
    deadline = time.time() + UPLOAD_WAIT
    while True:
        at = call("GET", f"{coll}/{aid}")["data"]["attributes"]
        state = at.get("state") or (at.get("assetDeliveryState") or {}).get("state") or "?"
        if state not in ("AWAITING_UPLOAD", "UPLOAD_COMPLETE", "?"):
            break
        if time.time() > deadline:
            die(f"{pid}: still {state} after {UPLOAD_WAIT} seconds")
        time.sleep(3)
    print(f"{pid}: {state}")
    if state in ("FAILED", "REJECTED"):
        die("the image did not process")

# --- Featuring nominations ----------------------------------------------------------------------

NOMINATION_FIELDS = ("name", "type", "description", "publishStartDate", "publishEndDate", "deviceFamilies",
                     "locales", "supplementalMaterialsUris", "hasInAppEvents", "launchInSelectMarketsFirst",
                     "notes", "preOrderEnabled")
NOMINATION_STATES = ("DRAFT", "SUBMITTED", "ARCHIVED")


def cmd_nomination(args):
    """A featuring nomination (App Store Connect, Featuring, Nominations) from a JSON file of its fields.
    A nomination with the same name is updated rather than duplicated. It's saved as a draft unless
    --submit; a submitted one goes to Apple's editors, so that takes the owner's yes."""
    with open(args.file) as f:
        fields = json.load(f)
    unknown = sorted(set(fields) - set(NOMINATION_FIELDS))
    if unknown:
        die(f"unknown nomination fields: {', '.join(unknown)}")
    for need in ("name", "type", "description", "publishStartDate"):
        if not fields.get(need):
            die(f"the nomination needs {need}")
    if len(fields["name"]) > 60:
        die(f"the name is {len(fields['name'])} characters; the limit is 60")
    if len(fields["description"]) > 1000:
        die(f"the description is {len(fields['description'])} characters; the limit is 1,000")
    if len(fields.get("notes") or "") > 500:
        die(f"the notes are {len(fields['notes'])} characters; the limit is 500")
    a = app_id()
    existing = []
    for state in NOMINATION_STATES:
        for n in get_all("/v1/nominations", {"filter[state]": state, "filter[relatedApps]": a}):
            at = n["attributes"]
            print(f"{state.lower()}: {at.get('name')} ({at.get('type')}, {at.get('publishStartDate')} to "
                  f"{at.get('publishEndDate')})")
            existing.append((state, n))
    same = [(st, n) for st, n in existing if n["attributes"].get("name") == fields["name"]]
    print(f"{fields['name']}: {fields['type']}, {len(fields['description'])} characters, "
          f"{fields['publishStartDate']} to {fields.get('publishEndDate')}, {', '.join(fields.get('deviceFamilies') or [])}")
    if same and same[0][0] != "DRAFT" and not (same[0][0] == "SUBMITTED" and args.update_submitted):
        die(f"'{fields['name']}' is already {same[0][0].lower()}; nothing changed (--update-submitted edits a submitted one)")
    if args.dry_run:
        print("dry run: nothing changed")
        return
    attributes = dict(fields, submitted=bool(args.submit))
    if same:
        nid = same[0][1]["id"]
        attributes.pop("type", None)
        if same[0][0] == "SUBMITTED":
            attributes["submitted"] = True   # Apple wants it on every update, and a submitted one stays so
        call("PATCH", f"/v1/nominations/{nid}",
             {"data": {"type": "nominations", "id": nid, "attributes": attributes}})
    else:
        made = call("POST", "/v1/nominations", {"data": {
            "type": "nominations", "attributes": attributes,
            "relationships": {"relatedApps": {"data": [{"type": "apps", "id": a}]}}}})
        nid = made["data"]["id"]
    at = call("GET", f"/v1/nominations/{nid}")["data"]["attributes"]
    print(f"{at.get('name')}: {at.get('state')} (id {nid})")


# --- Subscription offer codes -------------------------------------------------------------------

def find_subscription(product_id):
    a = app_id()
    for g in get_all(f"/v1/apps/{a}/subscriptionGroups"):
        for s in get_all(f"/v1/subscriptionGroups/{g['id']}/subscriptions"):
            if s["attributes"].get("productId") == product_id:
                return s
    die(f"no subscription with the product ID {product_id}")


def show_offers(sub_id):
    offers = get_all(f"/v1/subscriptions/{sub_id}/offerCodes")
    for o in offers:
        at = o["attributes"]
        print(f"offer {o['id']}: {at.get('name')} ({at.get('offerMode')}, {at.get('duration')} x "
              f"{at.get('numberOfPeriods')}, {'/'.join(at.get('customerEligibilities') or [])}, "
              f"intro offer: {at.get('offerEligibility')}, {'active' if at.get('active') else 'inactive'})")
    return offers


def cmd_offer_codes(args):
    """Offer codes on a subscription. With no --name, lists its offers. With --name, makes a free offer
    (--duration, for --eligibility) unless one by that name exists, then, with --one-time N, generates N
    one-time-use codes on it that expire on --expires and writes them to --out, a CSV kept outside the
    repository (the codes are as good as money)."""
    sub = find_subscription(args.product)
    print(f"{args.product}: subscription {sub['id']}")
    offers = show_offers(sub["id"])
    if not args.name:
        return
    offer = next((o for o in offers if o["attributes"].get("name") == args.name), None)
    if args.one_time:
        if not (args.expires and args.out):
            die("--one-time needs --expires and --out")
        repo = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
        if os.path.abspath(args.out).startswith(repo + os.sep):
            die("--out is inside the repository; codes are kept outside it")
        if os.path.exists(args.out):
            die(f"{args.out} exists; nothing changed")
    if args.dry_run:
        print("dry run: nothing changed")
        return
    if offer is None:
        avail = call("GET", f"/v1/subscriptions/{sub['id']}/subscriptionAvailability")["data"]
        territories = get_all(f"/v1/subscriptionAvailabilities/{avail['id']}/availableTerritories")
        prices, included = [], []
        for i, t in enumerate(territories):
            pid = f"${{price{i}}}"
            prices.append({"type": "subscriptionOfferCodePrices", "id": pid})
            included.append({"type": "subscriptionOfferCodePrices", "id": pid, "relationships": {
                "territory": {"data": {"type": "territories", "id": t["id"]}}}})
        made = call("POST", "/v1/subscriptionOfferCodes", {"data": {
            "type": "subscriptionOfferCodes",
            "attributes": {"name": args.name, "customerEligibilities": args.eligibility.split(","),
                           "offerEligibility": "REPLACE_INTRO_OFFERS", "duration": args.duration,
                           "offerMode": "FREE_TRIAL", "numberOfPeriods": 1},
            "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sub["id"]}},
                              "prices": {"data": prices}}},
            "included": included})
        offer = made["data"]
        print(f"made offer {offer['id']}: {args.name}, free for {args.duration}, {len(territories)} territories")
    if not args.one_time:
        return
    batch = call("POST", "/v1/subscriptionOfferCodeOneTimeUseCodes", {"data": {
        "type": "subscriptionOfferCodeOneTimeUseCodes",
        "attributes": {"numberOfCodes": args.one_time, "expirationDate": args.expires},
        "relationships": {"offerCode": {"data": {"type": "subscriptionOfferCodes", "id": offer["id"]}}}}})["data"]
    bid = batch["id"]
    deadline = time.time() + UPLOAD_WAIT
    while True:
        try:
            text = call("GET", f"/v1/subscriptionOfferCodeOneTimeUseCodes/{bid}/values", raw=True)
            if text.strip():
                break
        except ApiError as err:
            if err.status not in (404, 409):
                raise
        if time.time() > deadline:
            die(f"batch {bid}: no codes after {UPLOAD_WAIT} seconds; fetch them later from App Store Connect")
        time.sleep(5)
    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    fd = os.open(args.out, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(fd, "w") as f:
        f.write(text)
    rows = [l for l in text.splitlines() if l.strip()]
    print(f"batch {bid}: {len(rows)} lines (with any header) written to {args.out}, expiring {args.expires}")


def get_all_with_included(path, query=None):
    """get_all, plus every page's included resources by (type, id)."""
    items, included, q = [], {}, dict(query or {})
    q.setdefault("limit", 200)
    page = call("GET", path, query=q)
    while True:
        items += page.get("data", [])
        for inc in page.get("included", []):
            included[(inc["type"], inc["id"])] = inc
        nxt = page.get("links", {}).get("next")
        if not nxt:
            return items, included
        page = call("GET", nxt[len(API):])


def related_id(resource, name):
    return ((resource.get("relationships") or {}).get(name, {}).get("data") or {}).get("id")


def subscription_prices(sub_id):
    """Each territory's prices on a subscription, oldest first: {territory: [{start, price, point}]}.
    start is "" for a price with no start date (the first one)."""
    prices, inc = get_all_with_included(f"/v1/subscriptions/{sub_id}/prices",
                                        {"include": "subscriptionPricePoint,territory"})
    by = {}
    for p in prices:
        point = related_id(p, "subscriptionPricePoint")
        price = (inc.get(("subscriptionPricePoints", point)) or {}).get("attributes", {}).get("customerPrice")
        by.setdefault(related_id(p, "territory"), []).append(
            {"start": (p.get("attributes") or {}).get("startDate") or "", "price": price, "point": point})
    for entries in by.values():
        entries.sort(key=lambda e: e["start"])
    return by


def price_now(entries, today):
    """The price in effect today, and the latest one scheduled after it (or None)."""
    now = [e for e in entries if e["start"] <= today]
    later = [e for e in entries if e["start"] > today]
    return (now[-1] if now else None), (later[-1] if later else None)


def same_price(a, b):
    try:
        return a is not None and b is not None and float(a) == float(b)
    except ValueError:
        return False


PRICE_SAMPLES = ("USA", "CAN", "GBR", "DEU", "FRA", "JPN", "AUS", "IND", "BRA")


def cmd_subscription_price(args):
    """A subscription's price. With no --usd, shows it: the US price now and any scheduled change, and how
    many territories have one. With --usd, sets that US price and Apple's equalized price in every other
    territory the subscription has a price in, from --start; existing subscribers keep the price they
    have (preserveCurrentPrice). Territories already at the new price, or with it scheduled, are left as
    they are, so a second run finishes what a first one left. Then it reads every territory back."""
    sub = find_subscription(args.product)
    today = datetime.datetime.now(datetime.timezone.utc).date().isoformat()
    prices = subscription_prices(sub["id"])
    now, later = price_now(prices.get("USA", []), today)
    print(f"{args.product}: subscription {sub['id']}, a price in {len(prices)} territories")
    print(f"  USA now: ${now['price'] if now else '?'}" +
          (f"; ${later['price']} from {later['start']}" if later else ""))
    if not args.usd:
        return
    if not args.start:
        die("--usd needs --start: App Store Connect wants a day at least two days ahead (Dec 3 gave Dec 5)")
    points = get_all(f"/v1/subscriptions/{sub['id']}/pricePoints", {"filter[territory]": "USA"})
    point = next((p for p in points if same_price(p["attributes"].get("customerPrice"), args.usd)), None)
    if point is None:
        die(f"no US price point at ${args.usd}")
    equal, inc = get_all_with_included(f"/v1/subscriptionPricePoints/{point['id']}/equalizations",
                                       {"include": "territory"})
    target = {"USA": (point["id"], point["attributes"]["customerPrice"])}
    for e in equal:
        target.setdefault(related_id(e, "territory"), (e["id"], e["attributes"].get("customerPrice")))
    missing = sorted(t for t in prices if t not in target)
    if missing:
        die(f"no equalized price for {', '.join(missing)}; nothing changed")
    plan = []
    for t in sorted(prices):
        now, later = price_now(prices[t], today)
        latest = later or now
        if latest and latest["point"] == target[t][0]:
            continue
        plan.append((t, now["price"] if now else None, target[t]))
    print(f"set ${args.usd} in the US and its equalized price elsewhere: {len(plan)} territories to change, "
          f"from {args.start}; existing subscribers keep theirs")
    for t, old, (_, new) in plan:
        if t in PRICE_SAMPLES:
            print(f"  {t}: {old} -> {new}")
    if args.dry_run:
        print("dry run: nothing changed")
        return
    start = args.start
    plan.sort(key=lambda row: row[0] != "USA")   # the US first: if it's refused, nothing else is sent
    failed = []
    for t, _, (pid, _) in plan:
        try:
            call("POST", "/v1/subscriptionPrices", {"data": {
                "type": "subscriptionPrices",
                # An approved subscription's price needs a start date: with none, it's an initial price,
                # which App Store Connect refuses (409, 2026-12-03).
                "attributes": {"preserveCurrentPrice": True, "startDate": start},
                "relationships": {
                    "subscription": {"data": {"type": "subscriptions", "id": sub["id"]}},
                    "subscriptionPricePoint": {"data": {"type": "subscriptionPricePoints", "id": pid}},
                    "territory": {"data": {"type": "territories", "id": t}}}}})
        except ApiError as err:
            if t == "USA":
                die(f"App Store Connect refused the US price ({err.status}: {err}); nothing changed")
            failed.append(f"{t} ({err.status}: {err})")
    after = subscription_prices(sub["id"])
    wrong = []
    for t in prices:
        now, later = price_now(after.get(t, []), today)
        latest = later or now
        if not latest or latest["point"] != target[t][0]:
            wrong.append(t)
    if failed:
        print("refused: " + "; ".join(failed))
    if wrong:
        die(f"{len(wrong)} territories don't read back at the new price: {', '.join(sorted(wrong))}; "
            "run it again to finish")
    now, later = price_now(after["USA"], today)
    print(f"done: every territory reads back at the new price; USA ${(later or now)['price']}"
          f"{' from ' + later['start'] if later else ''}")


ACCESSIBILITY_FEATURES = {
    "voiceover": "supportsVoiceover", "voicecontrol": "supportsVoiceControl", "largertext": "supportsLargerText",
    "darkinterface": "supportsDarkInterface", "colour": "supportsDifferentiateWithoutColorAlone",
    "contrast": "supportsSufficientContrast", "reducedmotion": "supportsReducedMotion",
    "captions": "supportsCaptions", "audiodescriptions": "supportsAudioDescriptions"}
ACCESSIBILITY_DEVICES = {"iphone": "IPHONE", "ipad": "IPAD", "mac": "MAC"}


def accessibility_declarations():
    return call("GET", f"/v1/apps/{app_id()}/accessibilityDeclarations").get("data", [])


def show_declaration(d):
    at = d["attributes"]
    yes = [name for name, key in ACCESSIBILITY_FEATURES.items() if at.get(key) is True]
    print(f"{at.get('deviceFamily')}: {at.get('state')}, {', '.join(yes) or 'nothing declared'}")


def cmd_accessibility(args):
    """The App Store's accessibility labels (App Accessibility). With no --declare, lists each device's. With
    --declare and --device, marks those features supported on those devices and publishes them, which can't be
    taken back: only for a release that's live with them (docs/plans/1.1.md). Then reads them back."""
    decls = accessibility_declarations()
    for d in decls:
        show_declaration(d)
    if not args.declare:
        return
    if not args.device:
        die("--declare needs --device")
    try:
        keys = [ACCESSIBILITY_FEATURES[f] for f in args.declare.split(",")]
        families = [ACCESSIBILITY_DEVICES[x] for x in args.device.split(",")]
    except KeyError as err:
        die(f"unknown name {err}; features: {', '.join(ACCESSIBILITY_FEATURES)}; devices: iphone, ipad, mac")
    # Only a draft can be changed (409 on a published one, 2026-12-03): a family's draft is changed and published;
    # with none, a new draft copies the published one, takes the change and is published in its place.
    plan = []
    for family in families:
        mine = [d for d in decls if d["attributes"].get("deviceFamily") == family]
        draft = next((d for d in mine if d["attributes"].get("state") == "DRAFT"), None)
        live = next((d for d in mine if d["attributes"].get("state") == "PUBLISHED"), None)
        base = draft or live
        if base is None:
            die(f"no {family} declaration in App Store Connect; nothing changed")
        change = {k: True for k in keys if base["attributes"].get(k) is not True}
        if change or draft is not None:
            copy = {k: v for k, v in base["attributes"].items() if k.startswith("supports") and v is not None}
            plan.append((family, draft["id"] if draft else None, {**copy, **change}, change))
    if not plan:
        print("already declared and published; nothing to do")
        return
    for family, did, _, change in plan:
        names = [n for n, k in ACCESSIBILITY_FEATURES.items() if k in change]
        how = "in its draft" if did else "in a new draft"
        print(f"declare {', '.join(names) or 'nothing new'} on {family} {how}, then publish (it can't be taken back)")
    if args.dry_run:
        print("dry run: nothing changed")
        return
    for family, did, attrs, change in plan:
        if did is None:
            did = call("POST", "/v1/accessibilityDeclarations", {"data": {
                "type": "accessibilityDeclarations", "attributes": {"deviceFamily": family, **attrs},
                "relationships": {"app": {"data": {"type": "apps", "id": app_id()}}}}})["data"]["id"]
            change = {}
        call("PATCH", f"/v1/accessibilityDeclarations/{did}", {"data": {
            "type": "accessibilityDeclarations", "id": did, "attributes": {**change, "publish": True}}})
    after = accessibility_declarations()
    wrong = []
    for family in families:
        live = [d for d in after if d["attributes"].get("deviceFamily") == family
                and d["attributes"].get("state") == "PUBLISHED"]
        for d in live:
            show_declaration(d)
        if len(live) != 1 or any(live[0]["attributes"].get(k) is not True for k in keys):
            wrong.append(family)
    if wrong:
        die(f"{', '.join(wrong)} didn't read back declared and published")
    print("done: published")


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = p.add_subparsers(dest="command", required=True)
    sub.add_parser("check").set_defaults(fn=cmd_check)
    sub.add_parser("builds").set_defaults(fn=cmd_builds)
    sub.add_parser("users").set_defaults(fn=cmd_users)
    sub.add_parser("feedback").set_defaults(fn=cmd_feedback)

    w = sub.add_parser("wait-build")
    w.add_argument("--version", required=True)
    w.add_argument("--build", required=True)
    w.add_argument("--platform", choices=PLATFORMS, default="ios")
    w.add_argument("--timeout", type=int, default=1800)
    w.set_defaults(fn=cmd_wait_build)

    gp = sub.add_parser("group")
    gp.add_argument("--group", default="Internal")
    gp.add_argument("--all-users", action="store_true")
    gp.set_defaults(fn=cmd_group)

    t = sub.add_parser("testflight")
    t.add_argument("--version", required=True)
    t.add_argument("--build", required=True)
    t.add_argument("--platform", choices=PLATFORMS, default="ios")
    t.add_argument("--group", default="Internal")
    t.add_argument("--all-users", action="store_true")
    g = t.add_mutually_exclusive_group(required=True)
    g.add_argument("--notes")
    g.add_argument("--notes-file")
    t.set_defaults(fn=cmd_testflight)

    sc = sub.add_parser("screenshots")
    sc.add_argument("--platform", choices=PLATFORMS, required=True)
    sc.add_argument("--display-type", choices=DISPLAY_TYPES, required=True)
    sc.add_argument("--dir", required=True)
    sc.add_argument("--locale", default="en-US")
    sc.add_argument("--glob", default="*.png")
    sc.add_argument("--page", help="a custom product page's ID: its draft version's frames, not the version's")
    sc.add_argument("--replace", action="store_true")
    sc.add_argument("--dry-run", action="store_true")
    sc.set_defaults(fn=cmd_screenshots)

    md = sub.add_parser("metadata")
    md.add_argument("--subtitle")
    md.add_argument("--keywords")
    md.add_argument("--platform", choices=(*PLATFORMS, "all"), default="all")
    md.add_argument("--locale", default="en-US")
    md.set_defaults(fn=cmd_metadata)

    v = sub.add_parser("version")
    v.add_argument("--platform", choices=PLATFORMS, required=True)
    v.add_argument("--create")
    v.add_argument("--rename-to", help="give the one editable version this number instead")
    v.add_argument("--dry-run", action="store_true")
    v.set_defaults(fn=cmd_version)

    vt = sub.add_parser("version-text")
    vt.add_argument("--platform", choices=PLATFORMS, required=True)
    vt.add_argument("--locale", default="en-US")
    vt.add_argument("--whats-new-file")
    vt.add_argument("--description-file")
    vt.add_argument("--promotional-file")
    vt.add_argument("--dry-run", action="store_true")
    vt.set_defaults(fn=cmd_version_text)

    vs = sub.add_parser("version-text-show")
    vs.add_argument("--platform", choices=PLATFORMS, required=True)
    vs.add_argument("--version", required=True)
    vs.add_argument("--locale", default="en-US")
    vs.add_argument("--field", default="description", choices=["description", "promotionalText", "whatsNew", "keywords"])
    vs.set_defaults(fn=cmd_version_text_show)

    prr = sub.add_parser("previews-remove")
    prr.add_argument("--platform", choices=PLATFORMS, required=True)
    prr.add_argument("--preview-type", required=True)
    prr.add_argument("--locale", default="en-US")
    prr.add_argument("--dry-run", action="store_true")
    prr.set_defaults(fn=cmd_previews_remove)

    pr = sub.add_parser("previews")
    pr.add_argument("--platform", choices=PLATFORMS, required=True)
    pr.add_argument("--preview-type", required=True)
    pr.add_argument("--dir", required=True)
    pr.add_argument("--glob", default="*.mp4")
    pr.add_argument("--locale", default="en-US")
    pr.add_argument("--replace", action="store_true")
    pr.add_argument("--frame-time")
    pr.add_argument("--dry-run", action="store_true")
    pr.set_defaults(fn=cmd_previews)

    r = sub.add_parser("release")
    r.add_argument("--platform", choices=PLATFORMS, required=True)
    r.add_argument("--build")
    r.add_argument("--release-type", choices=("manual", "after-approval"))
    r.add_argument("--dry-run", action="store_true")
    r.set_defaults(fn=cmd_release)

    sb = sub.add_parser("submit")
    sb.add_argument("--platform", choices=PLATFORMS, required=True)
    sb.add_argument("--pages", action="store_true", help="send the custom product pages' drafts with it")
    sb.add_argument("--dry-run", action="store_true")
    sb.set_defaults(fn=cmd_submit)

    ir = sub.add_parser("iap-review-screenshot")
    ir.add_argument("--product", required=True)
    ir.add_argument("--file", required=True)
    ir.add_argument("--dry-run", action="store_true")
    ir.set_defaults(fn=cmd_iap_review_screenshot)

    ii = sub.add_parser("iap-image")
    ii.add_argument("--product", required=True)
    ii.add_argument("--file", required=True)
    ii.add_argument("--replace", action="store_true")
    ii.add_argument("--dry-run", action="store_true")
    ii.set_defaults(fn=cmd_iap_image)

    nm = sub.add_parser("nomination")
    nm.add_argument("--file", required=True)
    nm.add_argument("--submit", action="store_true")
    nm.add_argument("--update-submitted", action="store_true", help="edit a nomination already sent to Apple")
    nm.add_argument("--dry-run", action="store_true")
    nm.set_defaults(fn=cmd_nomination)

    oc = sub.add_parser("offer-codes")
    oc.add_argument("--product", required=True)
    oc.add_argument("--name")
    oc.add_argument("--duration", default="ONE_YEAR")
    oc.add_argument("--eligibility", default="NEW,EXPIRED")
    oc.add_argument("--one-time", type=int)
    oc.add_argument("--expires")
    oc.add_argument("--out")
    oc.add_argument("--dry-run", action="store_true")
    oc.set_defaults(fn=cmd_offer_codes)

    sp = sub.add_parser("subscription-price")
    sp.add_argument("--product", required=True)
    sp.add_argument("--usd", help="the new US price, such as 7.99; equalized everywhere else")
    sp.add_argument("--start", help="the day the new price starts, YYYY-MM-DD, at least two days ahead")
    sp.add_argument("--dry-run", action="store_true")
    sp.set_defaults(fn=cmd_subscription_price)

    ax = sub.add_parser("accessibility")
    ax.add_argument("--declare", help="features, comma separated: " + ", ".join(ACCESSIBILITY_FEATURES))
    ax.add_argument("--device", help="iphone, ipad, mac, comma separated")
    ax.add_argument("--dry-run", action="store_true")
    ax.set_defaults(fn=cmd_accessibility)

    args = p.parse_args(argv)
    try:
        args.fn(args)
    except ApiError as err:
        die(f"App Store Connect said {err.status}: {err}")


if __name__ == "__main__":
    main()

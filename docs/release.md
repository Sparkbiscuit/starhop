# Release

Adapt Lagoon Air's scripts:
- `/Users/nichris/Desktop/Lagoon Air/Tools/release/`: `archive.sh`, `upload-testflight.sh`, `asc.py`, `common.sh`, `version.sh`, `privacy-uses.json`
- `/Users/nichris/Desktop/Lagoon Air/docs/release.md`

Copy them into `Tools/release/` here and strip the variants, tvOS, ad hoc and Game Center parts. Don't edit anything in the Lagoon Air folder.

**Drop** `check-variant.py`, `scan-bundle.sh`, `adhoc.sh`, `install-ipad.sh`, `catalog-report.py` and the Game Center code in `asc.py`, and remove `archive.sh`'s calls to them.

**Settings to change:**
- `common.sh` and `asc.py` keep sourcing `~/.appstoreconnect/lagoonair.env`: it's the same team key. Don't open, print or copy it.
- Set `BUNDLE_ID=com.christoforakis.starhop`, `SCHEME=Starhop` and `PROJECT=Starhop.xcodeproj`.
- `APP_ID`: Lagoon Air hard-codes its own (6822121420). Starhop's comes from a new read-only `asc.py check`, which looks the app up by bundle ID once Nick has created the record.
- **Build number:** the plain commit count, with no variant digit.

## What the scripts do

1. Refuse uncommitted changes, or a commit that isn't on origin/main.
2. `xcodegen generate`.
3. `xcodebuild archive` per platform (iOS covers iPhone and iPad; macOS separately), with `-allowProvisioningUpdates` and the App Store Connect key. Since iCloud sync's entitlements (2026-11-18) the archive needs development profiles with iCloud and push, and the Mac's lists the Macs it runs on, so it also passes `-allowProvisioningDeviceRegistration`: this Mac is registered if the team has none (tell Nick if that happens).
4. Export with `testFlightInternalTestingOnly` (internal only, until Nick says yes to external).
5. `xcrun altool --validate-app`, then `--upload-app`.
6. Wait for processing, make sure the Internal group exists with Nick on it, and set "What to Test" (plain and short, in Nick's style).

## Facts about this Mac and account

- **Team** 8G2SF9YU87, Nick's individual membership. Xcode 27.2, XcodeGen 2.46.
- **The App Store Connect API key** is in `~/.appstoreconnect/`.
  - It has the App Manager role.
  - Only the release scripts may touch it.
  - Never read, print or commit that folder in any other way.
  - Nick's hard rule from Lagoon Air carries over.
- **Signing.** The archive signs with the key. The export signs through the Apple Account Xcode is signed in to (Nick, the Account Holder): App Manager keys can't use cloud-managed distribution certificates. The script tries the Apple Account first, then the key.
- **Version numbers.** The build number is the commit count on HEAD; the marketing version is in project.yml.
- **Encryption.** `ITSAppUsesNonExemptEncryption` is NO, so uploads skip the export-compliance question.

## Who does what

| Step | Who |
|---|---|
| App ID, iCloud container, app record | Done 2026-11-15 by Claude at Nick's go (Apple ID 6835251078) |
| Capabilities, subscription products, App Store metadata, submitting for review | Nick, or Claude when he asks in chat |
| Archive, validate, upload internal TestFlight builds, set What to Test | Claude (Nick's yes, 2026-11-15) |
| External TestFlight, App Review | Claude prepares; Nick says yes first |

## Testers

Internal testers must be App Store Connect users. Never put a tester's email in the repo, a commit message, a brief or chat; the scripts add only the Account Holder. Don't pass `--all-users` unless Nick asks: his App Store Connect team includes people who aren't Starhop testers. The API refused the tester step on the first upload (409), so Nick adds himself to `Internal` by hand once. External testers (about ten DJs) come through a public link or email invites that Nick sends.

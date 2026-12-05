# Release

Archive Starhop and upload it to internal TestFlight, for iPhone and iPad (one iOS build) and the Mac. Adapted from Lagoon Air's scripts. Everything they make goes to `build/release/<version>-<build>/`, which is gitignored.

## What only Nick can do

The App ID, the iCloud container and the app record exist (made 2026-11-15 at Nick's go, App Store Connect Apple ID 6835251078), so `asc.py check` should print 6835251078. What's still his:

1. Capabilities on the App ID, subscription products, App Store metadata and submissions, unless he asks a session to do one in chat.
2. Stay signed in to Xcode with his Apple Account (Xcode, Settings, Accounts). The export signs through it.
3. After the first upload, add himself to the `Internal` group once: App Store Connect, Starhop, TestFlight, Internal Testing, `Internal`, add testers. The API refused this one step for Lagoon Air, so expect the same here.
4. Install TestFlight on his iPhone, iPad and Mac.
5. Approve the What to Test text in `whats-to-test.txt`. It's a draft.
6. Say yes before a store build, external TestFlight or App Review. A store build (`--store`, below) is the only one of these the scripts can make, and only on his yes for that version. Only `asc.py submit` sends anything to App Review, and only on his yes for that version; nothing here opens external testing.

If the app record is ever missing, `archive.sh` and `upload-testflight.sh` stop at the check and build nothing.

## The commands, in order

| Step | Command | Needs |
|---|---|---|
| 1. See the version and build number | `Tools/release/version.sh` | project.yml. No key, no network |
| 2. See the plan | `Tools/release/upload-testflight.sh --dry-run` | project.yml. Reads no key, builds and sends nothing |
| 3. Check the app record | `python3 -I Tools/release/asc.py check` | the key and the network. Read only |
| 3b. Check the Mac app launches and stays up | `Tools/release/smoke-mac.sh` | Xcode, XcodeGen. Builds into build/DerivedData-smoke; run it before every upload (build 245's Mac build crashed at launch) |
| 4. Validate with Apple, upload nothing | `Tools/release/upload-testflight.sh --validate-only` | the app record, the key, Xcode signed in to Nick's Apple Account, XcodeGen |
| 5. Upload to internal TestFlight | `Tools/release/upload-testflight.sh` | everything in step 4, plus no uncommitted changes and HEAD on origin/main |
| 6. Make sure `Internal` exists with Nick on it | `python3 -I Tools/release/asc.py group` | the app record and the key. No build needed |
| 7. See builds and their state | `python3 -I Tools/release/asc.py builds` | the key |
| 8. Read TestFlight feedback | `python3 -I Tools/release/asc.py feedback` | the key. Read only |
| 9. Read the subtitle and keywords | `python3 -I Tools/release/asc.py metadata` | the key. Read only. `--subtitle` and `--keywords` (with `--platform`) set them and read them back; only at Nick's yes |

`check` prints the app ID. With no record it prints `no app record for com.christoforakis.starhop` and exits 2.

Platforms are `ios` (iPhone and iPad), `macos` or `all`, the default. `archive.sh` on its own archives and exports without uploading. Every script has `--help`.

While `archive.sh` or `upload-testflight.sh` runs, nobody edits or commits in this checkout. The run stops if HEAD moves, if a tracked file changes, or if an untracked file under `App/`, `Widgets/` or `Packages/` that git doesn't ignore appears, changes or goes away. Those are what the build compiles. The run doesn't check untracked files anywhere else, files git ignores, or anything outside this checkout, such as Xcode or downloaded packages. It checks before and after each archive and before each validate and upload, not in between, so an edit made and undone between two checks goes unseen.

## TestFlight feedback

`python3 -I Tools/release/asc.py feedback` lists what testers sent from TestFlight, newest first. It only reads.

Each entry gives the kind (crash or screenshot), the date, the build, the device model, the OS, how long the app had been open, and the tester's comment.

It saves each crash log to `build/feedback/<date>-<id>.ips`, or `.crash` for the older plain text format. To read one, symbolicate it with the dSYMs in that build's `build/release/<version>-<build>/` folder.

It doesn't download screenshots. See them in App Store Connect, Starhop, TestFlight, Feedback.

It never asks App Store Connect for a tester's email or name, so it can't print or save them. Anything shaped like an email in a comment or a log becomes `[email removed]`.

A freeze may come in as a screenshot and a comment only, with no crash log.

## App Store versions

`python3 -I Tools/release/asc.py version --platform ios` lists each iOS App Store version with its state, release type and any attached build. Use `--platform macos` for the Mac. Add `--create 1.0.1` to create that version if it is missing. Add `--dry-run` to see the plan without creating it.

## App Store version text

`python3 -I Tools/release/asc.py version-text --platform ios` shows text lengths on the editable version. Use `--whats-new-file FILE`, `--description-file FILE` and `--promotional-file FILE` to set one or more fields. Files must be UTF-8. The command removes one trailing newline and checks the limits of 4000, 4000 and 170 characters, respectively. It refuses characters in Unicode category `So` and the flat, natural and sharp signs. `--locale` defaults to `en-US`. Use `--dry-run` to compare old and new lengths before sending.

## App Store previews

`python3 -I Tools/release/asc.py previews --platform ios --preview-type IPHONE_67 --dir DIR` uploads `*.mp4` in filename order to the `en-US` localization. Use `--glob '*.mov'` for QuickTime files or `--locale` for another localization. A set holds up to three previews. `--replace` deletes the existing previews in that set before uploading. `--frame-time 00:00:05:00` sets the preview frame time. `--dry-run` lists the files and planned changes. Each upload waits up to 15 minutes for processing.

## App Store release settings

`python3 -I Tools/release/asc.py release --platform ios` shows the editable version's build and release type. Use `--build N` to attach a valid build uploaded with `upload-testflight.sh --store`. Use `--release-type manual` or `--release-type after-approval` to set the release type. `--dry-run` shows the plan. Submitting is `submit`, below.

## App Review submission

`python3 -I Tools/release/asc.py submit --platform ios --pages --dry-run` lists what goes: the editable version with its build, and with `--pages` each custom product page's draft version. Without `--dry-run` it creates a review submission (or reuses a draft, or one Apple sent back), adds each item, reads the items back, sends it, and reads the state back. It refuses a version with no build, and refuses while another submission for that platform is with App Review. Run it only on Nick's yes for that version (1.1: "submit it all under 1.1", Dec 2).

It doesn't send purchase changes yet. A purchase's new image or text, and the retention message, travel as `subscriptionVersions`, `inAppPurchaseVersions` and `retentionMessageVersions` in their own review items. For 1.1 (Dec 3) those four (Monthly, Yearly, Lifetime and the retention message, each version 2, DEVELOPER_REJECTED when 1.0.1 was pulled) went in a second iOS submission beside the version's. App Store Connect takes two submissions at once when the purchases are already approved.

## Prices and offer codes

`asc.py subscription-price --product <id>` shows a subscription's US price now and any change scheduled. With `--usd 7.99 --start YYYY-MM-DD` it sets that US price and Apple's equalized price in every other territory the subscription has a price in, from that day; existing subscribers keep theirs. An approved subscription's change has to start at least two days out (on Dec 3, App Store Connect wanted Dec 5). It skips territories already at the new price and reads every one back, so a second run finishes a first. Only on Nick's yes for the price (Monthly to $7.99 from Dec 5: "Whatever you guys think on price, do it", Dec 3).

`asc.py offer-codes --product <id>` lists a subscription's offer codes, each with its intro-offer rule. STACK_WITH_INTRO_OFFERS means a customer due the free trial gets it first, then the code's price.

## App Accessibility

`asc.py accessibility` lists the App Store's accessibility labels for each device. `--declare voiceover,voicecontrol --device iphone,ipad` marks those supported and publishes them. Only a draft can change, so a published label gets a new draft that's published in its place. Publishing can't be taken back: declare a feature only once a live release has it. On Dec 3, with 1.1 live, VoiceOver and Voice Control went up on iPhone and iPad. Larger Text waits for 1.1.1, and the Mac waits for its own walk.

## How it works

- **Build number:** the number of commits on HEAD, so the same commit always gets the same number. To upload a commit again, give it a higher one: `BUILD_NUMBER=58 Tools/release/upload-testflight.sh`.
- **One run, one set of values:** a run decides its version, build number, commit and folder once, when it starts. The folder is `build/release/<version>-<build>/`, or `<version>-<build>-dirty/` if the tree had uncommitted changes then. `upload-testflight.sh` passes these values to the `archive.sh` it starts. `archive.sh` ignores such values left over from any other run and decides its own.
- **Uncommitted changes:** edits to tracked files, staged or not, and untracked files under `App/`, `Widgets/` and `Packages/`. The app target, the widget extension and the local packages compile every file there, committed or not, so a new `.swift` file counts. git's own ignore rules decide what's untracked, so build outputs (`.build/`, `.swiftpm/`, `build/`, the generated project and `Info.plist`) never count. Untracked files anywhere else, such as a draft in `docs/`, don't count either.
- **A change stops the run:** nobody should edit or commit in this checkout while a release runs. The run records HEAD and the uncommitted changes when it starts, with the content of each untracked file. It checks them again before and after each archive, and before each validate and each upload. If HEAD moved or a file changed, the build may not match its commit, so the run stops. It names what changed and says what was already uploaded. If a file changed, undo or commit the change first. If nothing was uploaded yet, run it again. If one platform was already uploaded, App Store Connect would refuse that build number for it again, so the message gives the command for the platforms left, for example `Tools/release/upload-testflight.sh macos`. A failed validate or upload after one platform went up gives that command too. If HEAD moved, it also gives the build number the new commit gets. With `--allow-branch` a moved HEAD only warns, and with `--allow-dirty` a changed file only warns. `archive.sh` takes both flags too.
- **Reusing an archive:** a run exports an existing archive again, instead of archiving for 15 minutes, only when the tree is clean, the platform folder's `archive-commit.txt` names this exact commit, and there's no `tainted.txt`. A change during an archive leaves `tainted.txt`, so that archive is never reused.
- **Marketing version:** `MARKETING_VERSION` in project.yml. Change it with `Tools/release/version.sh set 0.2.0`, then commit.
- **App record:** no app ID is written down. The scripts and every `asc.py` command look the app up by bundle ID, and the scripts do it before any archive. Archiving with `-allowProvisioningUpdates` would register the bundle ID itself, and that's Nick's step.
- **Signing:** the archive signs through the API key. The export signs through the Apple Account in Xcode first, then the key. The key has the App Manager role, and only Admin keys can use cloud-managed distribution certificates.
- **Internal only, by default:** every export sets `testFlightInternalTestingOnly`, and `check-build.py` reads each export back for the `TFInternalTestingOnly` marker before anything is validated. App Store Connect won't attach such a build to an App Store version: its Add Build dialog greys it out.
- **Store builds (`--store`):** added 2026-11-29 at Nick's yes, for the 1.0 App Store build. `Tools/release/upload-testflight.sh --store` exports with `testFlightInternalTestingOnly` set to false, and `check-build.py export --store` reads each export back for the opposite: no marker in the app, and the option there and explicitly false (an .ipa and a .pkg alike). It refuses `--skip-verify`, `--allow-dirty` and `--allow-branch`, so a store build is always a verified, clean commit on origin/main. The build still joins the `Internal` group with its What to Test, so Nick can install the exact build he submits. A session runs `--store` only on Nick's yes for that version. Attaching the build to the version in App Store Connect is setup; submitting it for App Review is Nick's separate yes, and `asc.py submit` does it only then.
- **Guards:** the upload refuses uncommitted changes (as above, so a new file under `App/` counts) or a commit that isn't on origin/main. `--allow-dirty` and `--allow-branch` override them; `--validate-only` and `--dry-run` skip them. `--validate-only` still stops when something changes during the run; `--dry-run` checks nothing.
- **After the upload:** the script waits for processing, makes sure `Internal` exists (internal, every build, no public link) with Nick on it, and sets What to Test. If that fails for one platform, the next one still uploads, and the script exits 1 at the end naming what needs a look.
- **The key:** `~/.appstoreconnect/lagoonair.env` and its .p8, the same team key as Lagoon Air. Only these scripts read it, and they never print it.
- **Testers:** the scripts add only the Account Holder (Nick), so nobody types a tester's email. Don't pass `--all-users` unless Nick asks: it would invite everyone on his App Store Connect team, who aren't Starhop testers. On 2026-11-16 the API refused every tester with a 409 ("Tester(s) cannot be assigned"), so Nick adds himself by hand once. There's no `--tester` option.

## The verification gate

An upload needs proof that the commit passed `Tools/verify.sh`. Run it in a checkout of the commit, with a clean tree:

| Command | What it runs | About |
|---|---|---|
| `Tools/verify.sh --quick` | xcodegen; `swift test` in the four packages (Core 792 tests, Store 294, Sources 118, Analysis 45); the iOS build; `smoke-mac.sh`; `Tools/strings/check.py` | see docs/release.md |
| `Tools/verify.sh` | the same, then the UI smoke (`Tools/uitests/smoke.txt`) on starhop-phone and starhop-ipad | see docs/release.md |
| `Tools/verify.sh --full` | the same, with every UI class on both simulators in batches (`Tools/uitests/batches.sh`) | see docs/release.md |

It stops at the first failure and prints a one-screen summary. A pass of the default or `--full` mode writes `<git common dir>/starhop-verify/<full sha>.ok`, only if the tree was clean and HEAD never moved. `--quick` writes nothing. The record is in the common dir, so a pass in any worktree counts for the clean worktree the uploads run from (`build/release-wt`).

- `upload-testflight.sh` refuses, before it archives, any commit without a record. It also refuses a dirty tree (a record covers a clean commit), a record from `--quick`, and one with a failed stage.
- `--dry-run` prints what the check would say.
- `--skip-verify "reason"` goes on anyway, warns, and appends the date, commit and reason to `starhop-verify/skips.log` in the same folder. Use it only when Nick has asked for a build that hasn't passed.
- `verify-gate.sh` holds the record's format and the check; `tests/test_verify_gate.py` tests them.

## Files

- `archive.sh`, `upload-testflight.sh`, `version.sh`, with `common.sh` shared by all three; `verify-gate.sh` (the record and its check, used by `upload-testflight.sh` and `Tools/verify.sh`)
- `asc.py`: App Store Connect calls (standard library only)
- `check-build.py`: reads an archive or export back (no key, no network)
- `whats-to-test.txt`: the default What to Test text (a draft)
- `privacy-uses.json`: required-reason API uses, matching `App/Resources/PrivacyInfo.xcprivacy` (UserDefaults, reason CA92.1, and file timestamps, reasons 3B52.1 and C617.1, for the Mac-only djay import). Each use gets an entry with `file`, `category`, `symbol`, `count`, `reason` and `purpose`, the same shape as Lagoon Air's, so its privacy manifest test can be ported. Expect UserDefaults and file timestamps (folder scans), and no disk space (docs/spec/architecture.md). Nothing checks it until that test is ported.
- `tests/`: the tests below

## Tests

```bash
python3 -I -B -m unittest discover -s Tools/release/tests -t Tools/release/tests
```

They run the real scripts in a throwaway repo with stub `xcodebuild`, `xcrun`, `xcodegen` and `asc`, a fake HOME and its own origin. Nothing contacts Apple or reads the key. The throwaway repo has this repo's `.gitignore`, and the stubs leave what the real tools leave under `App/` and `Packages/`, so the tests also show that git ignores those.

## Changed from Lagoon Air

- No variants, tvOS, ad hoc, device registration or Game Center. `check-variant.py`, `scan-bundle.sh`, `adhoc.sh`, `install-ipad.sh`, `catalog-report.py` and `check-data.py` aren't here.
- `check-build.py` keeps the export read-back from `check-variant.py`, without the variant parts.
- The app ID is looked up by bundle ID, not hard-coded.
- Both platforms by default, for archive and upload.

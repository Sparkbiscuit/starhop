# What the shipped app actually does (for marketing claims)

Read from main's code at 1068d32e on 2026-12-03, after iOS 1.1 went live. Main's app code differs from the shipped 1.1 build (c1de8b50) only in Jot's layout at large text sizes (1.1.1, not shipped). Hard limit 4 (playbook/operations.md) checks every public claim against this file. Each fact names the file that proves it. UNCONFIRMED means the code and docs here don't settle it, so don't claim it. If the code changes, check again.

## Versions

- **iPhone and iPad run 1.1,** released Dec 3 at about 12:30 EST (docs/decisions.md, 2026-12-03 afternoon; project.yml, `MARKETING_VERSION`).
- **The Mac app is 1.0 (build 1171, the same build as iPhone 1.0), on sale since Dec 5** (docs/decisions.md, 2026-12-05 evening; the live Mac listing says "Requires macOS 26.0 or later"). There is no Mac 1.1: the Mac goes from 1.0 to 1.1.1 with iOS 1.1.1 (Nick's yes, docs/decisions.md, 2026-12-05). Until Mac 1.1.1 is live, nothing under "New in 1.1" is on the Mac. Its What's New is docs/marketing/app-store/whats-new-1.1.1-mac.txt; see "On the Mac from 1.1.1" below.
- **iOS and macOS 26 or later** (project.yml, `deploymentTarget`).
- **1.1.1 isn't shipped,** on iOS or the Mac. Jot's fix for large text is on main. The funnel (Open Set after an import that makes a set, Make a Set in Paste Notes and Read Screenshots, the rating prompt and paywall timing) is on the unmerged branch worktree-agent-a249270a476893579 (tip 40038910), not on main at 2f05ff36 (checked Dec 5). Claim none of it until it's live.

## Free and Pro

| Feature | Free | Pro |
|---|---|---|
| Transitions | 20 | Unlimited |
| Sets or chains | 1 | Unlimited |
| Songs | Unlimited | Unlimited |
| Star Map (Keys, Links, One Song), Try Next, the mix check, BPM and key with corrections and Tap Tempo | Yes | Yes |
| Every Apple Music feature (search, playlists, previews, full songs with a subscription, save a set as a playlist on iPhone and iPad) | Yes | Yes |
| Ways in: Jot, Listen, Paste Notes, Read Screenshots, Apple Music playlists, files (rekordbox XML, CSV, music files, a backup), djay on the Mac | Yes | Yes |
| Back up the whole library | Yes | Yes |
| Share cards (path, set, pair, week) and share links | Yes (a path card from Find a Path needs Pro; from a chain it's free) | Yes |
| Opening a share link someone sent | Yes (adding follows the free limits) | Yes |
| Widgets and controls (Try Next, Jot, Starhop; the Jot, Listen and Booth controls) | Yes (Booth itself is Pro) | Yes |
| Find a Path | Sample sky only | Yes |
| Booth | Sample sky only | Yes |
| Booth's Live Activity (Lock Screen, Dynamic Island; iPhone) | No (not in the sample sky either) | Yes |
| Flow chart | One set | Every set |
| Exports: set sheet, CSV, M3U8, rekordbox XML | No | Yes |
| iCloud sync | No | Yes |

Proof: Packages/StarhopCore/Sources/StarhopCore/Plans/FreePlan.swift (the limits, `ProFeature`, what's never gated); App/Features/Sets/SetShareMenu.swift (the image free, the four exports Pro); App/Sample/SampleSky.swift (`unlocksProFeatures`); App/Features/Booth/BoothLiveActivity.swift (`start()` never takes the sample's Booth; iPhone only in practice).

**Nothing is ever locked or removed.** A file, an Apple Music playlist or a backup always comes in whole, even past 20 transitions or one set. A paste comes in whole while the library is under 20; once it holds 20, a paste that adds transitions is stopped. When an import takes a free library past 20, the plans sheet offers "Keep all N transitions"; saying no removes nothing. Over a limit, everything stays visible, playable, editable and deletable. Each limit stops only its own kind: at 20 or more transitions, no new transition; with a set or chain already, no new one. This lasts until the library is back under that limit or on Pro (FreePlan.swift, `PlanAllowance.check`; App/Import/ImportModel.swift; App/Features/PasteNotes/PasteNotesSheet.swift).

## Prices and codes (US)

- **Monthly: $7.99 from Dec 5, 2026, $4.99 before.** Set in App Store Connect, with Apple's equalized prices elsewhere; existing subscribers keep theirs. Until Dec 5 the store charges less than the site says. Monthly has no trial (docs/decisions.md, 2026-12-03 afternoon; docs/spec/monetization.md, Products).
- **Yearly: $29.99, with two weeks free for new subscribers. Lifetime: $79.99 once** (docs/spec/monetization.md, Products).
- **The app never states a price or a trial in its own words.** The plans sheet shows App Store Connect's prices through StoreKit, so a price change needs no app update (App/Pro/PlansSheet.swift).
- **Family Sharing is on** for all three (docs/spec/monetization.md).
- **Students: the public code STUDENT, not an email to support.** Pro Yearly at $14.99 for the first year, paid up front, then $29.99. New and expired subscribers, 25,000 redemptions, no end date, and nothing checks that the person is a student. Redeem it from `https://apps.apple.com/redeem?ctx=offercodes&id=6835251078&code=STUDENT` or with Redeem Code in the app (docs/spec/monetization.md, Offers; site/index.html; site/press/index.html). It stacks with the intro offer, checked Dec 3 (the lead's `asc.py offer-codes` read, commit 84e56765; Tools/release/README.md, Prices and offer codes; docs/spec/monetization.md, Offers). So a new subscriber gets the two free weeks first, then pays $14.99 for the year. Anyone not due the trial, such as a lapsed subscriber who already had it, pays $14.99 up front.
- **DJFRIEND, the friend gift (public):** Pro Monthly, two weeks free, then the monthly price. New and expired subscribers, 25,000 redemptions, no end date (docs/spec/monetization.md, Offers). In the app since 1.1: see Give a Friend below.
- **Creator year (private, made Dec 2):** one-time codes for a free year of Pro Yearly, then $29.99 unless turned off. Each works once and expires June 1, 2027. The codes never go in the repo or anywhere public (playbook/operations.md, Offer codes; docs/decisions.md, 2026-12-02).
- **Redeem Code** is in About, the Library's More menu, the plans sheet and the Mac's Starhop menu (App/About/AboutPurchaseRows.swift; App/Features/Library/LibrarySorting.swift; App/Pro/PlansSheet.swift; App/Shell/StarhopCommands.swift).

## New in 1.1 (iPhone and iPad; the Mac gets it in 1.1.1)

**Four share cards, free, each marked "Made with Starhop".**
- Every card is a 1080 x 1920 PNG in the Star Map's look, always on the night. Its foot reads "Made with" and the Starhop wordmark, then "Free on the App Store" (App/Features/Share/CardViews.swift, `CardFooter`; App/Features/Share/ShareCard.swift, `size` and `scale`). No album art and no artist names (docs/design/share-card.md). Nothing shares from the sample sky.
- **Path card:** a path's songs lit on the sky, with their keys and BPMs. From Find a Path's Share button (Find a Path is Pro) or a chain's Share menu, Star Map (Image) (App/Features/Routes/RouteSheet.swift; App/Features/Sets/SetShareMenu.swift).
- **Set card:** a set's songs, numbered, with keys and BPMs; past 12 it lists 11 and "and N more". From the set's Share menu, Star Map (Image), for a set of two songs or more (App/Features/Sets/SetShareMenu.swift; Packages/StarhopCore/Sources/StarhopCore/Exports/ShareCardDetails.swift).
- **Pair card:** "Will A mix into B?" with the app's verdict (Should work, Needs a trick, Worth a try, Hard, Unlikely) and its reason, or Proven, with the rating and technique, for a pair already tested, played or rated. From a Try Next row's context menu on a Song page (Share as Image), a transition's page (Share) and the Mac's Transition menu (App/Features/Share/PairCard.swift; App/Features/Song/SongDetail.swift; App/Features/Transition/TransitionEditor.swift).
- **Week card:** "This week in Starhop": the last seven days' saves lit on the whole sky, with the week's counts and its best new mix. Offered only when the week has a save, as Share This Week in the Library's More menu and the Mac's File menu, never as a prompt (App/Features/Share/WeekCard.swift; App/Features/Share/WeekCardImage.swift; App/Features/Library/LibrarySorting.swift).
- **The link rides in the share sheet's message, never on the picture** (no QR code). Path, set and pair cards send "Made with Starhop:" (the pair card: "Will these mix? Made with Starhop:") and the card's share link. The week card sends "My week in Starhop:" and the App Store link. Stories and TikTok keep only the picture, so there the card's foot is the only way back (App/Features/Share/ShareCard.swift, `ShareMessage`; App/Features/Share/PairCard.swift; App/Features/Share/WeekCard.swift; docs/design/share-card.md).

**Share links.**
- A card's link, and the last line of a text set sheet (Pro), is `https://christoforakis.com/starhop/s#v1.` followed by the set or path. It rides after the `#`, so it never reaches a server. It carries the name, titles, artists, keys, BPMs, Apple Music IDs, the stars' places and techniques; never notes, ratings, play counts, dates, file names or anything about the sender (Packages/StarhopCore/Sources/StarhopCore/Sharing/SharedSelection.swift; App/Model/ExportFiles.swift).
- With Starhop installed, the link opens a sheet with the sky, the songs and Add. Viewing is free. Add brings the new songs, and the transitions as ideas. It follows the free plan: when Free has no room for what the link brings (a set link with Free's one set taken, or transitions that would take the library past 20), the plans sheet comes first. Continue Free then adds the songs and the transitions that fit, and the set only if Free has room for it. Closing the plans sheet adds nothing. With the one set taken, the sheet says so before Add: "Free holds one set, so this adds its songs and transitions." (App/Features/Share/ReceivedShareSheet.swift, `add()` and `commit()`; Packages/StarhopStore/Sources/StarhopStore/SharedSelectionImport.swift).
- Without the app, a web page draws the sky and the songs with an App Store badge (site/s/index.html; site/s/share.js; the page answered on Dec 3).

**Universal links.** `applinks:christoforakis.com` on iOS and the Mac (App/Supporting/Starhop-iOS.entitlements; App/Supporting/Starhop-macOS.entitlements). The association file is live and claims /starhop/s for the app (christoforakis.com/.well-known/apple-app-site-association, checked Dec 3). The app reads the link in App/Shell/Links.swift. Whether a tap inside TikTok or Instagram opens the app or the web page: UNCONFIRMED, not tested.

**Read Screenshots.** Up to ten screenshots of a playlist or tracklist, picked, pasted or dropped. Apple's Vision reads them on the device, and nothing leaves it. The songs land in Paste Notes' review, where Link Them in Order makes transitions; finding them on Apple Music then works as Paste Notes does. Ways in: Add Songs, the Add and File menus, onboarding's page 4, a drop on iPad and the Mac, and Paste Notes' Paste (App/Features/PasteNotes/ScreenshotReading.swift; Packages/StarhopSources/Sources/StarhopSources/Screenshots/ScreenshotReader.swift).

**The sample sky.**
- "Explore a Sample Sky" ("44 made-up songs, to try everything first.") comes last on onboarding's page 4 and on the empty Star Map's welcome (App/Onboarding/OnboardingView.swift).
- It's the store's demo library: 44 made-up songs, 53 transitions (one a mashup) and the set Friday at Kiln. Its songs have no previews, so nothing plays (App/Resources/Sample/sample.segue.json; docs/design/sample-sky.md).
- The Star Map, the Library and Sets say "Sample sky" under their titles. Leave the Sample ends it in one step, and it ends by itself when the person's first song of their own lands. While it's showing, it comes back after a relaunch (App/Sample/SampleSky.swift).
- Booth and Find a Path work in it for everyone. Nothing shares or exports from it, no widget reads it, and its Booth nights never count toward the rating prompt (App/Sample/SampleSky.swift; App/Features/Booth/BoothModel.swift).

**Give a Friend Two Weeks of Pro** (DJFRIEND). A row in About on iPhone and iPad, for everyone, free or Pro; on the Mac, the About panel and the Starhop menu (Give a Friend Two Weeks of Pro, a submenu of share services), from Mac 1.1.1. It opens the share sheet with "Two weeks of Starhop Pro, free. It maps the mixes you know and finds the way to any request:" and Apple's redeem link. No picture and no price. Never a prompt, banner or badge, and never on the plans sheet or a card's menu (App/Pro/GiftOffer.swift; App/About/AboutView.swift; App/About/AboutPanel.swift; App/Shell/StarhopCommands.swift).

**"Made with Starhop" elsewhere.** The text set sheet's last line, with the share link (Pro). A saved Apple Music playlist's description, "Made with Starhop." (free, iPhone and iPad). rekordbox XML names Starhop as its product (Pro). Not the CSV: a mark row breaks spreadsheets and DJ software (App/Model/ExportFiles.swift; App/Features/Sets/SetShareMenu.swift; Packages/StarhopCore/Sources/StarhopCore/Exports/RekordboxXML.swift; docs/plans/1.1.md).

**Also in 1.1:** the Star Map's names grow with Larger Text; Booth's options run beside the fader on a sideways iPhone; the empty welcome fits a sideways iPhone; Voice Control names; the iPad's VoiceOver row label (docs/plans/1.1.md; docs/marketing/app-store/whats-new-1.1.txt). The Larger Text and sideways-iPhone items are iPhone only and stay out of Mac copy.

## On the Mac from 1.1.1 (checked against main 2f05ff36, Dec 5)

Everything under "New in 1.1" is compiled for the Mac. How a Mac user gets to each, and the limits:
- **Read Screenshots:** File > Read Screenshots… (an open panel for images), a drop on the window, the Add Songs row, onboarding's page 4, or Paste in Paste Notes with an image copied. Up to ten per read; more are dropped without a message. Vision reads them on the Mac (App/Shell/StarhopCommands.swift; App/Features/PasteNotes/ScreenshotReading.swift).
- **Share links:** a set's link goes as the message text with its Star Map picture (the set's title menu, Share, Star Map (Image)); a path's goes from Find a Path's Share button (Pro). There's no Copy Link. Whether every Mac share service keeps the message text: UNCONFIRMED. Opening a link in the Mac app is entitled and coded (applinks in App/Supporting/Starhop-macOS.entitlements; App/Shell/Links.swift) but not yet tried on a Mac; Mac 1.0 has no entitlement, so a friend on Mac 1.0 gets the web page. Past the free limits, Add shows the plans first. The web page draws only the shared songs' stars, not the sender's whole sky, and lists 12 songs; a link carries at most 100 (site/s/share.js; Packages/StarhopCore/Sources/StarhopCore/Sharing/SharedSelection.swift).
- **Pair card:** only from a Try Next row (right-click, Share as Image), a saved transition's Share button, or Transition > Share as Image. Not "any two songs": an arbitrary pair has to be saved as a transition first. No card when neither tempo nor key is known for both songs, and none in the sample sky (App/Features/Share/PairCard.swift).
- **Week card:** File > Share This Week, shown only when the last seven days have a save, never in the sample sky (App/Shell/StarhopCommands.swift).
- **Sample sky:** offered only over an empty library (onboarding's page 4 and the empty Star Map), so Mac users who already have songs won't see it. It has Booth (View > Booth) and Find a Path free, but no sharing, exports or previews, so "try everything" overstates it; the in-app line "to try everything first" (sample.explore.line) is Nick's string and stays until he changes it. Help > Show Welcome shows the row to people with songs, and it does nothing for them (App/Sample/SampleSky.swift).
- **Gift:** Starhop > Give a Friend Two Weeks of Pro (after About Starhop), the About panel and Settings > About (App/Shell/StarhopCommands.swift; App/About/AboutPanel.swift).
- **Also new to Mac users since 1.0:** ratings as one star lit a point at a time, with Transition > Rating reading "N of 5"; Favorite and Unfavorite with a heart (was Star and Unstar); Booth's v3.1 layout in its own window (docs/decisions.md; App/Shell/StarhopCommands.swift).

## Since 1.0, still true

- **The Try Next widget** (small and medium, on the iPhone and iPad Home Screen, and the Mac's desktop): one untried pair from the library that should mix, a new one each morning at 6am. A tap opens Jot with both songs filled. Free, and never the sample's songs (Widgets/TryNextWidget.swift; App/Model/TryNextWriter.swift). Also: the Jot widget (Home Screen, and the Lock Screen on iPhone and iPad), the Starhop widget (Jot, Booth, the Star Map), controls for Jot, Listen (iPhone and iPad) and Booth, and Booth's Live Activity on iPhone (Widgets/StarhopWidgets.swift).
- **The paywall shows once at the end of onboarding:** 1.2 seconds after the Star Map shows the person's first songs with nothing over it, or 0.15 seconds after Not Now closes onboarding, over the empty map. After a way in it waits for their first songs, and the sample sky doesn't count. A free library past 20 transitions gets "Keep all N transitions" instead. A Pro DJ never sees it. After that it shows only at a free limit or a Pro feature, after an import takes a free library past 20, or when asked for (App/Onboarding/OnboardingHost.swift; App/Import/ImportModel.swift).
- **Onboarding's four pages:** "Your transitions, mapped." / "Find the way to any request." / "Every song gets its BPM and key." / "Bring your songs." (App/Onboarding/OnboardingSky.swift; App/Resources/Localizable.xcstrings). Page 4's ways in: Jot, Apple Music, Paste Notes, Read Screenshots, a file, djay on the Mac, then Explore a Sample Sky (App/Onboarding/OnboardingView.swift).
- **djay (Mac) brings songs with djay's BPM and key, not play history.** Its history becomes suggestions that wait for a review screen the app doesn't have yet (App/Import/DjayImport.swift). Page 4's djay line, "Your djay library and what you've played.", overstates it; don't repeat it. A rekordbox XML's history pairs do show in its review, each to keep (App/Import/FileImportSheet.swift).
- **BPM and key are estimates.** A song's BPM and key come from the person, their DJ software or the music file, else from Apple Music's preview, and the app says they're "yours to correct" (App/Resources/Localizable.xcstrings, `onboarding.keys.message`; docs/spec/bpm-key.md). On record for preview keys: 28 of 46 exact (60.9%) and 8 of 46 a clash (17.4%), from analyzer v1 on 71 Apple previews, Nov 15 (docs/plans/analyzer.md, The numbers on record). These are the Dec 3 plan's 61% and 17%. 1.1 reads preview keys the same way: previews still use version 1's key code, and they aren't reranked (Packages/StarhopAnalysis/Sources/StarhopAnalysis/Analyzer.swift, `versions`; Tools/analysis-train/MODEL.md). It's a small sample (46 keys, about 14 points either way): say "about 6 in 10", and never say a key is exact.
- **No analytics or tracking of any kind, still.** No third-party SDK: the only package is GRDB (Packages/StarhopStore/Package.swift). The privacy manifest says no tracking and nothing collected (App/Resources/PrivacyInfo.xcprivacy), and the App Store label is Data Not Collected (docs/status.md, 2026-11-29). The app's own requests go to Apple (Apple Music, its previews and artwork, the iTunes Search API) and iCloud. Share links keep it true, since the set never reaches a server. There's no account; sync uses the person's own iCloud (Packages/StarhopStore/Sources/StarhopStore/Sync/CloudSyncEngine.swift). The app can't tell how anyone found it.
- **Attribution comes only from App Store Connect and offer codes.** Campaign tokens: the week card's message `ct=weekcard`, the share page's badge `ct=sharelink`, a text set sheet with no songs `ct=setsheet`. `ct=sharecard` is never sent: 1.1's cards carry the share link instead (App/Features/Share/WeekCard.swift; site/s/index.html; App/Model/ExportFiles.swift; App/Features/Share/ShareCard.swift). STUDENT and DJFRIEND count as redemptions per code.
- **App Store accessibility labels** (iPhone and iPad): Dark Interface, Differentiate Without Color Alone, Sufficient Contrast and Reduced Motion, published with 1.0 (docs/status.md, 2026-11-29). VoiceOver and Voice Control were published on iPhone and iPad on Dec 3, with 1.1 live (docs/plans/1.1.md, Accessibility labels; Tools/release/README.md, App Accessibility). Larger Text waits for 1.1.1, and the Mac waits for its own walk.
- **The demo library** loads unmarked, as if it were the person's own, only in Debug builds with `-StarhopDemoStore YES` (App/Debug/DemoStore.swift; Tools/storeshots/demo/make_demo.py). Agents can record it in the simulator. In the shipping app it appears only as the sample sky, marked. Nick's phone runs his real library.

## The rating prompt, as the code has it

From App/Model/ReviewPrompt.swift and Packages/StarhopCore/Sources/StarhopCore/Review/ReviewPrompt.swift. Marketing never promises a prompt and never asks for ratings (hard limit 2).

It can ask at two moments only:
1. A Booth night ends with 3 or more transitions played (`minimumTransitionsPlayed`). Booth is Pro, and nights in the sample sky don't count.
2. The library's live transition count goes up by exactly one and then holds 10 or more (`minimumTransitionsSaved` is 10; `ReviewPromptHost`). Anything that raises the count by exactly one counts: a Jot, the editor, a Booth save, a Listen pair, and also a one-line paste, adding a two-song share link, an import that brings exactly one, or undoing a delete. Adds of several at once never count.

And only if all of these hold: at least 2 sessions (a new one starts after 30 minutes away) and a day since the first open; not yet asked in this app version; no onboarding or purchase screen up; Booth closed and the app in front. It waits 2.5 seconds and drops a moment after 2 minutes. Apple's own limit of three a year can still show nothing.

So a free user is asked after a single save that leaves the library at 10 to 20 transitions, in a second session or later, a day or more after first opening the app. At 20 or more, a free library can't save by hand, so only what's never gated can bring the prompt: an undo, or an import that adds exactly one transition. The Dec 3 plan's 1.1.1 would lower 10 to 3 and add moments for a checked set and for Try Next (docs/marketing/plan.md, move 3); none of it is on main.

UNCONFIRMED: a single save inside the sample sky may count too, since the prompt watches the library the window shows (App/Shell/RootView.swift puts its host above the sample's swap). Read from the code, not tested.

## Product asks from marketing

1. A share card: shipped in 1.1 as four cards (path, set, pair, week).
2. Universal links: shipped in 1.1.
3. "Made with Starhop" in the set sheet: shipped in 1.1. Not in the CSV, on purpose.
4. An easier student path than emailing for a code: the public code STUDENT (Dec 1).

What's next for the app is in the Dec 3 plan (docs/marketing/plan.md, move 3), not here.

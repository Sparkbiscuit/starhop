# Legal, licensing and privacy

Research: `docs/research/licensing.md`, `companion-direction.md`, `platform-facts.md`.

## Do

- Keep every Apple Music feature free: search, library and playlist import, previews, full-song playback and playlist export (DPLA 3.3.6(D); App Review 4.5.2).
- Stream previews only. Show each one with an Apple Music link, and keep play one tap away wherever artwork or song text appears (Apple's text and artwork may only be used with playback or playlist management).
- Link every ShazamKit result that's on Apple Music to Apple Music (DPLA 3.3.6(E)).
- Read the user's own files and other DJ apps' data only after they ask, read-only.
- Name other products only to say what we import from: "Import from djay", "Import a rekordbox collection", "Import a playlist exported from Spotify". Add a non-affiliation line in Settings and on the store page. (Built 2026-11-28: About Starhop says it on every device, and the import pages keep their own lines for djay and rekordbox.)
- Credit SoundCloud uploaders and link back wherever a SoundCloud URL shows.

## Don't

- Mix, overlap, crossfade, beatmatch, time-stretch, record or export audio from any service.
- Download, cache or save preview files, or Apple Music, Spotify or SoundCloud audio (App Review 5.2.3).
- Put anything that touches Apple Music behind payment.
- Use Spotify's API or logo.
- Upload preview-derived BPM/key to the community base.
- Name djay, rekordbox, Serato, Spotify or Mixgraph in the app name, subtitle or keywords.

## The gray area

BPM/key estimates from Apple previews:
- Nothing allows analyzing previews, and nothing names it.
- They're the last-resort source: free, in memory only, labelled "estimated", behind a switch.
- Describe them in the review notes of the first external TestFlight build, to get Apple's read early.
- If Apple objects, turn them off; songs fall back to the other sources and to "Tap to set" instead of breaking.

## Privacy

- **v1 label: "Data Not Collected."**
  - The library lives on the device and in the user's own iCloud, which we can't read.
  - No analytics or ad SDKs.
  - GRDB ships a manifest with no required-reason APIs.
- **1.1 community base:**
  - Opt-in contributions land in the public database with CloudKit's creator ID, which can't be stripped, so they count as collected.
  - The label becomes: **Data Linked to You: Other User Content and User ID, for App Functionality, no tracking.**
  - Nick decides whether that's worth it before 1.1.
- **Manifest:**
  - `PrivacyInfo.xcprivacy` with UserDefaults `CA92.1` and file timestamps `C617.1` and `3B52.1` (plus `DDA9.1` if file dates are shown).
  - System boot time `35F9.1` if tap tempo uses `systemUptime` or `mach_absolute_time`.
  - Keep `Tools/release/privacy-uses.json` in step with them.
- **Permission strings:** Apple Music (`NSAppleMusicUsageDescription`) and the microphone for Shazam capture in 1.1. The Music folder on Mac has no prompt: the sandbox entitlement grants it. Write them in plain words, as DRAFT, for Nick's approval.
- **Pages:**
  - A privacy policy, Terms of Use and a support page before external TestFlight. The App Store needs the URLs.
  - Where to host them is Nick's call. Lagoon Air's live under christoforakis.com, and starhopapp.com was open on 2026-11-15; Claude buys nothing.
  - Apple's standard EULA can serve as the Terms of Use.

## Before App Store submission

1. ~~Read Algoriddim's EULA; the djay importer depends on it.~~ Read 2026-11-28: reading a copy of the user's own library, with their consent, conflicts with nothing in it (docs/research/2026-11-28-presubmission.md).
2. ~~Email GetSongBPM about using it in a paid app, or leave it out.~~ Left out of 1.0 (2026-11-28): nothing in the app uses it.
3. A US trademark filing for STARHOP in classes 9 and 42 is optional, at about $350 a class. Get a lawyer's view before any EU filing, because of the French STARHOPE marks (research/naming-final.md).

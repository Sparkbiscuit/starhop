# What the shipped app actually does (for marketing claims)

Read from the main branch's code on 2026-12-01 (1.0 plus what's merged for 1.0.1; 1.0.1 was pulled Dec 2 and that work ships in 1.1). Use this table before claiming anything in public. If the code changes, re-check.

## Free and Pro

| Feature | Free | Pro |
|---|---|---|
| Transitions | 20 | Unlimited |
| Sets or chains | 1 | Unlimited |
| Star Map (Keys, Links, One Song), Try Next, BPM and key | Yes | Yes |
| Every Apple Music feature (search, playlists, previews, full songs with a subscription, save a set as a playlist on iPhone and iPad) | Yes | Yes |
| Back up the whole library | Yes | Yes |
| Find a Path | No | Yes |
| Booth (and its Lock Screen and Dynamic Island Live Activity) | No | Yes |
| Flow chart | One set | Every set |
| Exports: set sheet, CSV, M3U8, rekordbox XML | No | Yes |
| iCloud sync | No | Yes |

Prices (US): $7.99 a month from Dec 5, 2026 ($4.99 before; set in App Store Connect, not in the code), $29.99 a year with two weeks free for new subscribers, $79.99 once. Students today: two weeks free, then $14.99 for the first year, by emailing support for a code. Family Sharing is on. iOS and macOS 26 or later.

## Facts that shape marketing

- **The paywall shows once at the end of onboarding,** 1.2 seconds after the Star Map shows its first songs (App/Onboarding/OnboardingHost.swift). After that it appears only when a DJ hits a free limit or taps a Pro feature. Good: most trial starts happen on day 0.
- **Onboarding's four pages:** "Your transitions, mapped." / "Find the way to any request." / "Every song gets its BPM and key." / "Bring your songs." (App/Onboarding/OnboardingSky.swift).
- **Redeem Code** is in About, the Library's More menu and the Mac's Starhop menu. Offer codes work in-app.
- **The rating prompt** (App/Model/ReviewPrompt.swift) asks after a Booth night with 3 or more transitions played, or a transition saved with 10 or more in the library. Never in the first session (2 sessions and 24 hours first), once per app version, never over onboarding or a purchase.
- **No shareable image exists.** The set's Share menu sends text and files (set sheet, CSV, M3U8, rekordbox XML; Pro) and saves an Apple Music playlist (free). No route card, set card or Star Map picture. "Made with Starhop" appears only in a saved Apple Music playlist's description and in rekordbox XML's product field.
- **No universal links.** The `starhop://` scheme opens plans, a song, Booth, Listen and import, but a link shared on the web can't open the app.
- **No analytics or tracking of any kind.** The app can't tell how anyone found it. Attribution comes only from App Store Connect (sources, campaign links) and offer-code redemptions.
- **The demo library** (Tools/storeshots/demo/make_demo.py; 44 fictional songs, 52 transitions, the set "Friday at Kiln") loads only in Debug builds with `-StarhopDemoStore YES`. Agents can record it in the simulator; Nick's phone runs his real library.

## Product asks from marketing

1. A share card: a route or a set as an image, marked "Made with Starhop". Every share is free reach.
2. Universal links (christoforakis.com/starhop/...) so a shared route or set opens the app or the App Store.
3. "Made with Starhop" in the set sheet and CSV exports too.
4. An easier student path than emailing for a code.

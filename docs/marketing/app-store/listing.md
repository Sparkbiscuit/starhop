# App Store listing

**Entered in App Store Connect 2026-11-28** (iOS and macOS 1.0: promotional text, description, keywords, support and marketing URLs, copyright), at first without the sync lines. **The sync lines went in on 2026-11-29**, after the two-device soak passed: the descriptions, both versions' review notes and the three products' review notes, all read back after a reload, worded as below. App Store Connect refuses emoji in a description (it rejected the 🔥), so the Paste Notes line says "flame ratings", the app's own word. The review notes wait for Nick's contact details, which App Store Connect requires before it saves them.

**Changed in App Store Connect 2026-11-29**, at Nick's yes in chat, with `asc.py metadata`: the subtitle, from "Plan sets from mixes that work" to "Know what to play next", and "tap" to "set" in the iOS keywords. Both read back as sent. The Mac keywords are unchanged: they have no "tap", so the swap doesn't apply as written (see the Mac's Keywords).

Every App Store Connect field for Starhop 1.0, ready to paste. Counts are exact characters against Apple's limits (Apple counts spaces and punctuation). The sync soak passed on 2026-11-29, so the `[if sync ships]` text is now plain text; where a field gives two counts, the larger one (with sync) is the live one. Nothing here names a competitor, and third-party names appear only in the description's import and export lines (docs/spec/legal.md).

Where a field is shared or per platform: the name, subtitle, categories, age rating, privacy and in-app purchases are set once for the app. The promotional text, description, keywords, What's New, screenshots, URLs and App Review notes are set per platform version (iOS, then macOS).

## Description update for 1.0.1

Use this Paste Notes line in both the iOS and macOS 1.0.1 descriptions.

```text
• Paste Notes: paste the transitions from your notes app. Starhop finds the songs, the links and your ratings.
```

## App information (shared by iPhone, iPad and Mac)

### Name (30)

```text
Starhop: DJ Transition Map
```

**26 of 30.** Settled, and kept. It indexes "dj", "transition" and "map", none of which a direct competitor owns in its name, and "DJ Transition Map" says what it is to someone who's never heard the word Starhop. The four spare characters can't buy a useful word ("Set" would make it 30 and muddy the read). Two other apps start with "Starhop" (a game and a telescope app), so the descriptor does the work in search.

### Subtitle (30)

```text
Know what to play next
```

**22 of 30.** **Changed 2026-11-29 from "Plan sets from mixes that work"** (Nick's yes in chat). It's the lead message from [archive/strategy-2026-11-29.md](../archive/strategy-2026-11-29.md): the pain DJ teachers write about most, in DJs' own words, where "mixes that work" was our word for it. It drops "plan" and "sets" from the index, so "set" took "tap"'s place in the iOS keywords: "dj" from the name, "set" and "planner" from the keywords, and "dj set planner" still matches. Product Page Optimization can't test a subtitle, so this one is a judgment call.

### Primary category

**Music.** Where DJ tools live, and where every competitor files.

### Secondary category

**Productivity.** Starhop is a planner, and its people are prepping. Entertainment would put it beside games and streaming, which is the wrong neighborhood.

### Age rating questionnaire

Answer for what the app shows. Starhop shows song titles, artist names and album art from the user's own library and Apple Music's catalog, and some of those are explicit. App Store Connect works out the rating from these answers.

| Question | Answer | Why |
|---|---|---|
| Parental controls | No | |
| Age assurance | No | |
| Unrestricted web access | No | Links open in Safari or Apple Music; there's no in-app browser |
| User-generated content | No | Notes and transitions stay private to the user; nothing is shared or published |
| Messaging and chat | No | |
| Advertising | No | |
| Profanity or crude humor | Infrequent/Mild | Explicit song titles from the user's library and the catalog |
| Mature or suggestive themes | None | |
| Horror or fear themes | None | |
| Alcohol, tobacco or drug use or references | None | |
| Medical or treatment information, health or wellness topics | No | |
| Violence (cartoon, realistic, graphic, prolonged) | None | |
| Sexual content or nudity | None | |
| Gambling, simulated gambling, contests, loot boxes | None / No | |
| Made for Kids | No | |

Expect **9+** (third-party guides put infrequent profanity at 9+; confirm what App Store Connect shows). If you'd rather not think about catalog edge cases, setting a higher minimum of 13+ costs nothing with this audience.

### Copyright

```text
2026 Nicholas Christoforakis
```

Apple's format is the year then the owner, with no URL. It matches the seller name on Nick's individual membership.

### Content rights

Starhop shows third-party content (Apple Music's catalog through MusicKit, and the user's own files). Answer **Yes, it contains third-party content, and I have the necessary rights**: MusicKit covers the catalog display, and the user's files are their own.

### Privacy

- **Privacy Policy URL:** https://christoforakis.com/starhop/privacy/
- **App privacy label:** Data Not Collected (legal.md: no analytics, no ads, the library lives on the device and in the user's own iCloud, which we can't read).
- **Privacy choices URL:** leave empty.

### Accessibility Nutrition Labels

Claim a feature only if every common task works with it (Apple's rule). **Entered 2026-11-29 as drafts for iPhone, iPad and Mac**, after an agent's check of each (Apple's audit on every screen, AX5 and Increase Contrast shots on iPhone and iPad, the Mac's accessibility tree). Drafts publish only once a version is released, so press Publish on the App Accessibility page after launch.

| Feature | Claimed | Why |
|---|---|---|
| Dark Interface | Yes, all three | Every screen is dark, Booth and the plans sheet included |
| Sufficient Contrast | Yes, all three | Clean at dark with Increase Contrast on iPhone and iPad; the Mac uses the same palette |
| Differentiate Without Color Alone | Yes, all three | Key colors always carry their code; ratings are flames; relations and status are words |
| Reduced Motion | Yes, all three | Motion goes through `Motion` (a 0.2s fade); Booth, the map and the sky check `reduceMotion` (checked in code) |
| VoiceOver | Not yet | The audit raised no label or trait failures, but the common tasks haven't been walked with VoiceOver on. Walk Jot, a set, Booth and the plans screen on a device, then claim it |
| Voice Control | No | Jot's key button is labelled "Into plays in" but shows "11B"; the Mac's song rows' Play buttons are all named "Play" |
| Larger Text | No | The Star Map's names and cards stop at 1.25x, under Apple's 200% |
| Captions, Audio Descriptions | No | No video content |

## iPhone and iPad version (iOS)

### Promotional text (170)

Editable any time without a new version, and not indexed for search, so it carries news. Three versions to rotate:

**At launch (use this one now):**

```text
Save the transitions that work, see where they lead, and find the way to any request. Free to start, and every Apple Music feature is free for everyone.
```

**152 of 170.**

**New Year's Eve (from Dec 18):**

```text
Playing New Year's Eve? Save the transitions you trust, build the midnight run as a set, and keep Booth open beside you on the night.
```

**133 of 170.**

**Spring semester (from about Jan 18, once club codes are live):**

```text
Back on campus? Ask your DJ club for its Starhop code: two weeks of Pro free, then half off your first year.
```

**108 of 170.**

### Description (4,000)

The first three lines show before "more", so they carry the whole pitch: what it does, the three pillars, and that it isn't a DJ app. Apple doesn't index the description for search, so it's written for people. No prices (they vary by region); Pro features are marked (App Review 2.3.2); the Terms of Use link is in the text, because Apple asks for it in the metadata of apps with subscriptions.

```text
Starhop remembers every transition that works and shows you where to go next.

Save a mix in seconds, see your library as a night sky of songs, and find the way from what's playing to the song someone just asked for. Every song gets its BPM and key, read for you or set in a tap.

Starhop plans; your DJ app plays. It works beside the app you already use and never touches your audio.

SAVE WHAT WORKS
• Jot a Transition: type "Ritual > Saving Up" and both songs fill in. From the app, a widget, Control Center, the Action button or Siri.
• Listen: hear a great mix out? Tap Listen for each song and Shazam names them. The pair saves as Heard.
• Paste Notes: paste the transitions from your notes app. Starhop finds the songs, the links and your ratings.
• Rate every transition, and add the technique, cue points and a note. Mashups get their own kind.

SEE WHERE IT LEADS
• The Star Map shows every song as a star. Keys lays them around the key wheel, Links draws the transitions you've saved, and One Song shows what comes before and after any song.
• Try Next suggests what should mix next, with a plain reason, like 126 to 128 BPM, 8A to 9A, energy up 1.

BPM AND KEY ON EVERY SONG
• From your DJ app, your music files or Starhop's own reading. Each value shows where it came from.
• Fix any value in a tap, or use Tap Tempo.
• Keys show as Camelot codes, each in its own color.

PLAN THE SET
• Sets and chains with the transition between every pair: saved, or how well it should work.
• A flow chart of energy, BPM and key across the set.
• Find a Path between any two songs, proven mixes first. (Pro)

ON THE NIGHT
• Booth: big type, the screen stays on, and your proven next songs with your notes. Type a request and Booth finds a way to it from what's playing. (Pro)
• Booth on the Lock Screen and in the Dynamic Island. (Pro)

BRING YOUR MUSIC
• Search Apple Music and bring in your playlists. Preview any song, play full songs with an Apple Music subscription, and save any set as an Apple Music playlist. All free.
• Import a rekordbox collection (XML), a playlist exported from Spotify (CSV), notes or music files. On the Mac, import from djay.
• Export sets as rekordbox XML, M3U8, CSV or a set sheet. (Pro)
• Back up your whole library as one file, free, always.

IPHONE, IPAD AND MAC
One app on all three. The iPad and Mac add the sidebar, keyboard shortcuts and drag and drop. Pro bought on one works on all three with the same Apple Account.
iCloud sync keeps your library on every device. (Pro)

FREE AND PRO
Free: 20 transitions, one set or chain, the Star Map, BPM and key, Try Next, and every Apple Music feature.
Starhop Pro adds unlimited transitions, sets and chains, Find a Path, Booth, the flow chart for every set, exports and iCloud sync. Pay monthly, yearly with a two-week free trial for new subscribers, or once for life. If Pro ends, nothing's locked: your library stays visible, playable and exportable.

PRIVATE BY DESIGN
No account, no ads, no tracking. Your library stays on your device and in your own iCloud.

Terms of Use: https://christoforakis.com/starhop/terms/
Privacy Policy: https://christoforakis.com/starhop/privacy/

djay is a trademark of Algoriddim. rekordbox is a trademark of AlphaTheta. Spotify is a trademark of Spotify AB. Starhop isn't affiliated with any of them.
```

**3325 of 4,000 with the sync lines, 3232 without.**

### Keywords (100)

```text
bpm,key,harmonic,setlist,planner,mixing,tracklist,mashup,tempo,song,finder,notes,gig,cue,set,wheel
```

**98 of 100.** (It said 100 before; it's been 98 since "wheel" replaced "camelot". Two spare characters buy no word.) Commas, no spaces. No word from the name (starhop, dj, transition, map) or subtitle (know, what, to, play, next), no plurals of either, no category name ("music"), no "app", no brand names. `asc.py metadata` prints the count and flags any keyword that repeats a name or subtitle word.

Ranked, with the reason each earns its place:

| # | Keyword | Why |
|---|---|---|
| 2 | bpm | Pairs with "dj" from the name ("dj bpm") and with "song" and "finder" below. Every song shows one |
| 3 | key | "dj key", "song key", "key finder". Every song shows one |
| 4 | harmonic | "harmonic mixing", with "mixing" below. The craft Try Next serves |
| 5 | setlist | How DJs and performers search for set planning ("dj setlist") |
| 6 | planner | Completes "dj set planner" with "dj" from the name and "set" below |
| 7 | mixing | Completes "harmonic mixing" and "dj mixing" planning searches |
| 8 | tracklist | DJs' own word for a set's order |
| 9 | mashup | Starhop saves mashups as their own kind |
| 10 | tempo | "song tempo", "dj tempo" |
| 11 | song | "song key", "song bpm" |
| 12 | finder | "key finder", "bpm finder" |
| 13 | notes | "dj notes": the exact habit Starhop replaces |
| 14 | gig | "gig planner", "dj gig" |
| 15 | cue | "cue points", which every transition can carry |
| 16 | set | Completes "dj set planner" now that the subtitle no longer has "sets" (took "tap"'s place 2026-11-29) |
| 17 | wheel | "key wheel", in place of "camelot" (see below) |

Left out on purpose: "playlist" (huge, crowded, mostly the wrong intent), "music" (category name), "mix" (the subtitle no longer has "mixes", and "mixing" may or may not cover it; check rank before spending space on it), "tap" (gave its place to "set"; "tap tempo" no longer matches), "transitions" (plural of a name word), and every DJ app or service name.

**On "camelot" (dropped 2026-11-28 for "wheel"):** it's a common term and other approved apps use it, but Mixed In Key holds a CAMELOT WHEEL mark (third-party trademark listings, not checked at the USPTO). We use the single word only, for the notation, never "Camelot Wheel". Rather than risk a rejection on the first submission, 1.0 ships with "wheel" in its place; revisit after launch. The description still says "Camelot codes" for the notation.

**After launch:** check rank for each word in App Store Connect's search terms after two weeks. Drop any that brings impressions with no downloads, and test "playlist" or "mix" in the space.

### What's New in This Version (4,000)

```text
The first release of Starhop.

• Save transitions in seconds with Jot, Listen and Paste Notes.
• See them on the Star Map, in Keys, Links and One Song.
• BPM and key on every song, read for you or set in a tap.
• Sets and chains, with every transition checked.
• Find a Path and Booth get you from what's playing to any request. (Pro)

Thanks to the DJs who tested it. Tell us what you'd want next at christoforakis.com/starhop/support
```

**435 of 4,000.** Drop "Thanks to the DJs who tested it" if external TestFlight doesn't happen before submission.

**1.0.1** (entered by the lead, Dec 1):

```text
• Share any path or set as a picture of your Star Map, sized for Stories and TikTok. It's free.
• Ratings are a single star now, lit a point at a time.
• Booth is redesigned: a cue sheet with times, your notes as you wrote them, and a crossfader to mark each mix.
• The new Starhop wordmark in About.
• Fixes for iPhone and iPad.
```

The description's Paste Notes line says "your ratings" from 1.0.1 (rating-mark.md).

### URLs

| Field | URL |
|---|---|
| Support URL | https://christoforakis.com/starhop/support/ |
| Marketing URL | https://christoforakis.com/starhop/ |
| Privacy Policy URL | https://christoforakis.com/starhop/privacy/ |
| Terms of Use (in the description, and in the app) | https://christoforakis.com/starhop/terms/ |

All four must load before submission. If the terms page is Apple's standard EULA, it can link to https://www.apple.com/legal/internet-services/itunes/dev/stdeula/ instead (legal.md allows it), but our own page is better.

### App Review information

- **Sign-in required:** No.
- **Contact:** Nick's name, phone and email, which he types himself. Not written here.
- **Notes (4,000):** paste this. The lead fills the two bracketed lines from the M3 build and runs the sample notes through Paste Notes once before submitting.

```text
Starhop is a planning app for DJs. It never mixes, overlaps, records or exports audio. There are no decks and no crossfading; DJs play their sets in other apps.

No sign-in is needed. To see the app with songs:
1. Allow Apple Music when asked. It's optional, and songs still come in without it, with fewer matches.
2. Tap + to Jot a Transition, type "One More Time > Lady" and pick the two songs. Save.
3. Or open Add Songs, choose Paste Notes, paste the sample notes below and tap Import:

One More Time - Daft Punk > Lady (Hear Me Tonight) - Modjo 🔥🔥🔥
Cola - CamelPhat > Losing It - FISHER 🔥🔥
Latch - Disclosure > Ocean Drive - Duke Dumont 🔥🔥🔥🔥

BPM AND KEY ESTIMATES FROM PREVIEWS
When a song's BPM or key isn't available from the user's DJ software, music files or their own entry, Starhop estimates it from the song's 30-second Apple Music preview. The preview is fetched into memory over a connection with no cache, analyzed on the device and dropped. No audio is saved, cached, exported or shared, and previews are never mixed or overlapped. Estimates are labelled Estimate on the Song page, never replace a value from another source, and the user can correct any of them or use Tap Tempo. If you'd rather we didn't read previews, tell us and we'll turn it off; songs then fall back to Tap Tempo and manual entry.

APPLE MUSIC IS FREE
Every Apple Music feature is free for every user: catalog search, library playlists, previews, full-song playback for subscribers, and saving a set as an Apple Music playlist. Starhop Pro doesn't include, mention or gate any of it. Playback starts only when the user taps play, one song at a time, with standard controls and an Apple Music link.

STARHOP PRO (IN-APP PURCHASES)
Free: 20 transitions, one set or chain, the Star Map, BPM and key, Try Next and every Apple Music feature.
Pro: unlimited transitions, sets and chains, Find a Path, Booth, the flow chart for every set, and exports (set sheet, CSV, M3U8, rekordbox XML) and iCloud sync.
Products: Starhop Pro Monthly, Starhop Pro Yearly (two weeks free for new subscribers) and Starhop Pro Lifetime.
To reach the plans screen in the sandbox: the plans screen shows once at the end of onboarding; after that, open the Library's ⋯ menu and choose Starhop Pro (on the Mac, the Starhop menu > Starhop Pro…), save a 21st transition, open Booth, or use Find a Path. Restore Purchases and Redeem Code are on the plans screen, with the Terms of Use and Privacy Policy. Over the free limits, or after Pro ends, nothing is locked: the library stays visible, playable, editable and exportable.

OTHER NOTES
- Import from djay (Mac only) reads a copy of the djay library in the user's Music folder, read-only, and only when the user chooses it. Starhop isn't affiliated with Algoriddim.
- Listen uses ShazamKit and the microphone only after the user taps Listen. Every match that's on Apple Music links to it.
- Booth keeps the screen on only while Booth is open, and shows a Live Activity on iPhone.
- Privacy: no data is collected. The library lives on the device and in the user's own iCloud.
```

**3113 of 4,000 with the sync lines, 3068 without.**

## In-app purchases and the subscription group

Display names are at most 30 characters and descriptions at most 45 (App Store Connect's in-app purchase reference; Apple's product page guide says 35 and 55, so these fit both). No Apple Music in any of it, ever.

### Subscription group

| Field | Text | Count |
|---|---|---|
| Reference name (internal) | Starhop Pro | 11 |
| Display name (English U.S.) | Starhop Pro | 11 |
| App name display option | Use a custom name: **Starhop** (the subscription sheet then says Starhop, not the full store name) | 7 |

### Products

| Product | ID | Display name | Count | Description | Count |
|---|---|---|---|---|---|
| Monthly, $7.99 from Dec 5, 2026 ($4.99 before), no trial | com.christoforakis.starhop.pro.monthly | Starhop Pro Monthly | 19 | Unlimited transitions, Booth, paths, exports | 44 |
| Yearly, $29.99, 2 weeks free for new subscribers | com.christoforakis.starhop.pro.yearly | Starhop Pro Yearly | 18 | All of Pro for a year, renewing yearly | 38 |
| Lifetime, $79.99, non-consumable | com.christoforakis.starhop.pro.lifetime | Starhop Pro Lifetime | 20 | All of Pro, paid once and yours to keep | 39 |

The yearly description leaves the trial out on purpose: not everyone is eligible, and the plans screen shows it to those who are.

**Review notes for each product (4,000):**

```text
Starhop Pro unlocks unlimited transitions, sets and chains, Find a Path, Booth, the flow chart for every set, exports and iCloud sync. Apple Music features are free and not part of Pro. Reach the plans screen from the Library's ⋯ menu > Starhop Pro (on the Mac, the Starhop menu > Starhop Pro…), or by saving a 21st transition. Restore Purchases and Redeem Code are on the plans screen.
```

**319 of 4,000 with the sync lines, 302 without.**

**Review screenshot for each product:** the plans screen on iPhone with that plan selected, taken in the sandbox (Apple wants the purchase UI, not marketing art).

**Promoted in-app purchases (optional):** promote Yearly and Lifetime on the product page, each with a 1024 x 1024 image of the Star Map (no album art) and the gold hop. Skip if the art director runs out of time; it's a small lift.

### Offer codes

Set up after launch, since codes only redeem once the app is Ready for Sale. The first full program is in [../archive/launch-plan.md](../archive/launch-plan.md#the-offer-code-program); the live codes are in [../playbook/operations.md](../playbook/operations.md).

## Mac version (macOS)

The Mac shares the name, subtitle, categories, age rating, privacy and in-app purchases. These fields are its own.

### Promotional text (170)

Same as iOS at launch:

```text
Save the transitions that work, see where they lead, and find the way to any request. Free to start, and every Apple Music feature is free for everyone.
```

**152 of 170.**

### Description (4,000)

Leads with the Mac's own strengths: djay import on this Mac, music files read start to end, menus and shortcuts, several windows. No Lock Screen, Dynamic Island or Action button lines.

```text
Starhop remembers every transition that works and shows you where to go next.

Bring in your djay library on this Mac, see every song as a star, and find the way from what's playing to the song someone just asked for. Every song gets its BPM and key, read for you or set in a click.

Starhop plans; your DJ app plays. It works beside the app you already use and never touches your audio.

YOUR LIBRARY, READ FOR YOU
• Import from djay on this Mac, with djay's BPM and key. Starhop reads a copy and never changes djay's files.
• Drop in a rekordbox collection (XML), a playlist exported from Spotify (CSV), a folder of music files or a Starhop backup.
• Music files are read start to end on your Mac for BPM, key and energy.
• Search Apple Music and bring in your playlists. Preview any song and play full songs with an Apple Music subscription. All free.

SAVE WHAT WORKS
• Jot a Transition with ⌘N: type "Ritual > Saving Up" and both songs fill in.
• Paste Notes: paste the transitions from your notes app. Starhop finds the songs, the links and your ratings.
• Listen: click Listen for each song and Shazam names them. The pair saves as Heard.
• Rate with 1 to 5, add the technique, cue points and a note. Mashups get their own kind.

SEE WHERE IT LEADS
• The Star Map shows every song as a star. Keys lays them around the key wheel, Links draws the transitions you've saved, and One Song shows what comes before and after any song.
• Try Next suggests what should mix next, with a plain reason, like 126 to 128 BPM, 8A to 9A, energy up 1.

PLAN THE SET
• Sets and chains with the transition between every pair: saved, or how well it should work.
• A flow chart of energy, BPM and key across the set.
• Find a Path between any two songs, proven mixes first. (Pro)
• Booth: big type and your proven next songs with your notes. Type a request and Booth finds a way to it from what's playing. (Pro)
• Export sets as rekordbox XML, M3U8, CSV or a set sheet. (Pro)

BUILT FOR THE MAC
• A sidebar, a toolbar, menus for every command and keyboard shortcuts throughout.
• Several windows at once, and drag and drop from Finder.
• Widgets for your desktop.
• The same app on iPhone and iPad. Pro bought on one works on all three with the same Apple Account.
iCloud sync keeps your library on every device. (Pro)

FREE AND PRO
Free: 20 transitions, one set or chain, the Star Map, BPM and key, Try Next, and every Apple Music feature.
Starhop Pro adds unlimited transitions, sets and chains, Find a Path, Booth, the flow chart for every set, exports and iCloud sync. Pay monthly, yearly with a two-week free trial for new subscribers, or once for life. If Pro ends, nothing's locked: your library stays visible, playable and exportable.

PRIVATE BY DESIGN
No account, no ads, no tracking. Your library stays on your Mac and in your own iCloud.

Terms of Use: https://christoforakis.com/starhop/terms/
Privacy Policy: https://christoforakis.com/starhop/privacy/

djay is a trademark of Algoriddim. rekordbox is a trademark of AlphaTheta. Spotify is a trademark of Spotify AB. Starhop isn't affiliated with any of them.
```

**3153 of 4,000 with the sync lines, 3060 without.**

### Keywords (100)

```text
bpm,key,harmonic,setlist,planner,mixing,tracklist,mashup,tempo,song,finder,library,crate,set,wheel
```

**98 of 100.** Same core as iOS. "library" and "crate" replace "notes", "gig" and "set": Mac DJs search for library tools, and "crate" is how they talk about prepping. As in App Store Connect on 2026-11-29, unchanged.

**Changed 2026-11-29:** "set" took "cue"'s place (98 of 100), since the new subtitle reaches the Mac too and "dj set planner" needs "set" here as well. "library" and "crate" stay. "cue" went rather than the Mac list's own two words. Check its rank in the daily rank check; if "cue" searches turn out to matter, revisit.

### What's New (4,000)

Same as iOS, with "set in a tap" changed to "set in a click":

```text
The first release of Starhop.

• Save transitions in seconds with Jot, Listen and Paste Notes.
• See them on the Star Map, in Keys, Links and One Song.
• BPM and key on every song, read for you or set in a click.
• Sets and chains, with every transition checked.
• Find a Path and Booth get you from what's playing to any request. (Pro)

Thanks to the DJs who tested it. Tell us what you'd want next at christoforakis.com/starhop/support
```

**437 of 4,000.**

**1.0.1:** the same as iOS, with the last line "Fixes for the Mac."

### URLs and App Review notes

The same URLs as iOS. The same review notes, plus one line at the top: "On the Mac, Import from djay is on the Add Songs page and in the File menu; it needs djay's library in the Music folder, and without one it says so." In APPLE MUSIC IS FREE, the Mac's notes leave out "saving a set as an Apple Music playlist": the macOS SDK doesn't allow it, and the Mac hides the action.

### Mac screenshots

16:10, landscape. The script is in [screenshots.md](screenshots.md).

## Before you press Submit

1. The four URLs load.
2. The plans screen shows each plan's name, length and price, the trial and the price after it, Restore, Redeem Code, Terms and Privacy, and a clear close button (monetization.md, 3.1.2 checklist).
3. The sync lines are in (the soak passed 2026-11-29); the build must have `SyncLaunch.isOnInRelease = true`.
4. The two bracketed lines in the review notes are filled.
5. Screenshots mark Pro features, show no prices and name no third-party apps in captions.

<!-- Research report, 2026-11-15. Music services: what a paid DJ-planning app may do. Kept verbatim; dated facts may change. -->

**Scope note.** Segue today gets BPM, key, auditions and megamixes from iTunes Search API previews, which is the part most exposed below. Nothing was edited. Several pages would not load (Apple's DJ announcement, TIDAL's developer portal, Beatport's partner pages, Apple's `assetURL` and iTunesLibrary docs), so those points are marked unverified.

## 1. Apple Music / MusicKit

**(a) Previews: yellow, leaning red for mixing.**
- The iTunes Search API terms allow previews only "to promote store content and not for entertainment purposes". They must sit next to a store badge, carry "provided courtesy of iTunes", and be "streamed only, and not downloaded, saved, cached, or synchronized with video". They may not be "used for independent entertainment value". https://performance-partners.apple.com/search-api
- MusicKit's `Song.previewAssets` are DRM-free and playable with AVFoundation, per an Apple engineer (forum, Jul 2021). https://developer.apple.com/forums/thread/685311
- The license agreement, section 3.3.6(D), still bars you from letting users "download, upload, or modify any MusicKit Content" and says it "cannot be synchronized with any other content". It also requires that "full songs must be enabled for playback". https://developer.apple.com/support/terms/apple-developer-program-license-agreement/
- Nothing expressly permits analysing or beatmatching previews. A one-preview listen next to an Apple Music link is defensible; a megamix built from previews is the hardest feature to defend.

**(b) Full tracks: red.** Developers on Apple's forums report that subscription playback is DRM-protected and rendered outside the app's audio graph. That means no PCM access, EQ, time-stretch, analysis or two-deck control. Three threads asking for a supported DJ path (Jun–Aug 2026 and later) have no Apple reply. https://developer.apple.com/forums/thread/843627, https://developer.apple.com/forums/thread/854096

**(c) DJ integrations.**
- djay got Apple Music first (Feb 1, 2024, Algoriddim press release).
- "DJ with Apple Music" launched Mar 25–27, 2025 with AlphaTheta/rekordbox, Serato, Engine DJ, Denon DJ, Numark and RANE. https://musicbusinessworldwide.com/apple-music-integrates-with-dj-apps-to-let-subscribers-mix-their-entire-music-library
- It is streaming only with a subscription, no offline; rekordbox blocks stems on Apple Music tracks and, on iOS, recording (rekordbox FAQ, via search summary).
- I found no public application, entitlement or SDK. It is a private partnership, so treat it as unavailable.

**(d) Clauses that matter.**
- 3.3.6(D): "You agree not to require payment for or indirectly monetize access to the Apple Music service (e.g. in-app purchase, advertising, requesting user info)".
- 3.3.6(D): album art and text "may not be used separately from music playback or managing playlists".
- App Review 4.5.2 repeats both and adds "Do not download, upload, or enable sharing of music files sourced from the MusicKit APIs".
- So the subscription must sell Segue's own features (graph, sets, sync, local-file analysis), never Apple Music access.

**(e) Tokens and limits.** Native MusicKit for Swift generates the developer token automatically once the MusicKit app service is enabled on the App ID (WWDC21 session 10294). Apple publishes no rate-limit number; it only says excess requests get a temporary 429. https://developer.apple.com/documentation/applemusicapi/generating-developer-tokens The iTunes Search API is about 20 calls a minute.

## 2. Spotify

- **Mixing ban.** Developer Policy (effective May 15, 2025) III.7: "Do not permit any device or system to segue, mix, re-mix, or overlap any Spotify Content with any other audio content". III.13: "Do not analyze the Spotify Content or the Spotify Service for any purpose". https://developer.spotify.com/policy
- **Commercial use.** Under IV.2–3, streaming apps may not be sold or carry in-app payments. A non-streaming app may be sold ("the sale of, or sale of access to, a Non-Streaming SDA"). III.9 allows transferring "the metadata of the user's playlists to another service".
- **Design rules.** Spotify metadata must be attributed and linked back, and "should never be seated next to content from similar services". https://developer.spotify.com/documentation/design
- **2020.** Third-party DJ app access ended July 1, 2020 (Algoriddim's announcement, via Engadget, Mar 20, 2020).
- **Sept 24, 2025.** Spotify Premium returned to rekordbox, Serato and djay in 51 markets, with mobile on Dec 11, 2025. These are partner deals. https://newsroom.spotify.com/2025-09-24/dj-software-integration-premium
- **Nov 27, 2024.** New apps lost Audio Features, Audio Analysis, Recommendations, Related Artists and 30-second preview URLs. https://developer.spotify.com/blog/2024-11-27-changes-to-the-web-api
- **Access caps.** Since May 15, 2025, extended quota is organizations only: a registered business with "at least 250k MAUs". Since Feb 11 / Mar 9, 2026, development mode needs the owner on Premium, one client ID, and at most five allowlisted users. https://developer.spotify.com/documentation/web-api/concepts/quota-modes, https://developer.spotify.com/blog/2026-02-06-update-on-developer-access-and-platform-security
- **iOS SDK.** It remote-controls the Spotify app rather than streaming in-app. Using it for playback would likely make Segue a streaming app, which cannot be sold.
- **Net.** A paid, metadata-only playlist import is permitted on paper. In practice an individual cannot serve more than five users, so it is red for launch.

## 3. SoundCloud

- **Registration.** Reopened as self-serve on May 18, 2026, but requires an Artist Pro subscription. https://developers.soundcloud.com/blog/vibe-coding-ai-agent-docs-self-serve-api-keys
- **API Terms (Mar 30, 2024).** https://developers.soundcloud.com/docs/api/terms-of-use
  - Commercial use is allowed for "some commercial purposes", but not "in-app purchases which allow access to content or features already available via the SoundCloud platform", and no ads around content.
  - No file saving or offline; caching is session-only.
  - No "playback experience which aggregates and streams User Content with content from other services".
  - No modifying content without the uploader's consent, no fingerprints, and no use "as input to any artificial intelligence technology".
  - Go-subscriber content needs "a separate written agreement".
  - Limit of 15,000 stream requests per day per client ID.
- **DJ integrations.** Announced Oct 2018 (Serato, Traktor, VirtualDJ and others, on Go+). The SoundCloud DJ plan with offline followed in Oct 2020 at $19.99. Deal terms are not public; the terms text implies written agreements.
- **Net.** Importing likes and playlists as metadata with attribution and backlinks is yellow. Streaming into a mixer or analyser is red.

## 4. DJ-licensed programs

- **Beatport/Beatsource:** integrated in about 17 products, including small ones (DJ.Studio, Tribe XR, future.dj). https://stream.beatport.com/ There is no public application; access looks brokered by business development (secondary sources, low confidence). This is the most realistic one to email.
- **TIDAL:** the DJ Extension works through named partners; I found no public developer route (unverified).
- **Deezer:** API terms limit use to "a non-commercial purpose"; no DJ program found. https://developers.deezer.com/termsofuse
- **Apple:** see 1(c).
- **Realistically:** none are available at launch. Segue plans rather than performs, so it can point users to djay for licensed streaming.

## 5. Local files

- **User files: green.** Use the file importer on iOS and iPadOS, and user-selected file access with security-scoped bookmarks in the macOS sandbox. Full decode, analysis, EQ and time-stretch are fine. Bookmarks are per device, so iCloud should sync analysis and notes, not audio.
- **Music app library.** `MPMediaItem.assetURL` returns nil for Apple Music and other DRM or cloud-only items (long-standing forum reports; doc page did not load). https://developer.apple.com/forums/thread/7791 On macOS, the iTunesLibrary framework is read-only (from general knowledge; doc page did not load).
- **Other DJ libraries.** rekordbox XML is a user-initiated export and Segue already reads it. Serato crates and the djay library are undocumented formats: I found no legal blocker to reading a user's own data, but I did not research this and the formats can change. In the sandbox the user must grant the folder.

## 6. App Review

Quotes are from https://developer.apple.com/app-store/review/guidelines/ (fetched today).

- **3.1.1 / 3.1.2(a):** unlocks must use in-app purchase. Subscriptions "must provide ongoing value" and "work on all of the user's devices where the app is available". iCloud sync and ongoing analysis updates fit.
- **4.5.2 with 5.2.2 / 5.2.3:** the largest risk. 5.2.2 requires you be "specifically permitted" by each service's terms, with proof "upon request". 5.2.3 bars any ability to "save, convert, or download media" from sources including Apple Music and SoundCloud. Do not cache previews or export a megamix made from them.
- **4.2:** ship real native features, not a web wrapper.
- **4.8:** not triggered if there is no primary account (CloudKit only). Spotify or SoundCloud as optional connections are not a primary login.
- **5.1.1(v):** allow use without login; offer disconnect for linked services. Apple Music data needs a clear purpose string (4.5.2(iii)).
- **2.1(b):** in-app purchases must be visible and working for review.
- **TestFlight.** Internal testing does not go through App Review, so today's build is not blocked by any of this. The proven path here is `/Users/nichris/Desktop/Lagoon Air/docs/release.md` and `Tools/release/` (`archive.sh`, `upload-testflight.sh`), using the key in `~/.appstoreconnect/`.

## Bottom line

- **Green:** local files (full analysis and real mixing), rekordbox XML import, iCloud sync, and Apple Music via native MusicKit for search, library and playlist import, playlist export, and ordinary one-at-a-time playback, never behind the paywall.
- **Yellow:** Apple previews for single listening with attribution and a link (analysing or crossfading them is unlicensed grey area, so mark it optional or drop the megamix), and SoundCloud metadata import (needs Artist Pro; no paywalled SoundCloud features).
- **Red:** mixing or analysing full Apple Music tracks, anything Spotify beyond a five-user test, SoundCloud streaming into a mixer, Deezer, and the partner DJ programs (Apple, Spotify, TIDAL; Beatport only by negotiated deal).
- **Product meaning:** plan with metadata, mix with local files. Sell the graph, sets, sync and local-file analysis, treat streaming services as catalogs to import from and link to, and keep preview auditioning as a free extra that can be removed without breaking the paid product.

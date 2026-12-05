Archived Dec 3, 2026. Superseded by docs/marketing/plan.md; kept for history.

# Starhop marketing strategy (agent version)

Written 2026-12-01 by the marketing lead session, from four research passes made before reading any Starhop internal doc (research/01 to 04), an App Store check (research/05), and then the repository (research/06 and the older kit). Nick's human version is the Claude Doc "Starhop Marketing Strategy" (link in README.md). Where this disagrees with strategy-2026-11-29.md, strategy.md or launch-plan.md, this file wins; reuse the older kit's drafts where they still fit.

## 1. The bet in one line

A beginner college DJ learning in public on @starhopapp, face and voice, posting real transitions, pointing everything at one App Store page that ranks for "dj set planner" because it earned the niche's first real ratings.

## 2. The situation (2026-12-01)

- iOS 1.0 live since Nov 30 (quiet release), 0 ratings. Mac 1.0 in App Review (it releases itself on approval); on Dec 2 Nick said to list the Mac everywhere now (docs/decisions.md). 1.0.1 was rejected on Dec 2 (an App Preview framed the screen capture) and pulled at Nick's word; its work (Booth v3.1, the one-star rating mark, the share card, new store art) ships in 1.1 with share links, the pair card, Read Screenshots, the sample sky and the week card. 1.1 went to App Review at 02:25 EST Dec 3 and releases itself on approval, expected around Friday Dec 4; no "out now" wording on its features until the lead says it's live. Featuring nomination in for Dec 8 to 15 (the 1.0 launch).
- Not indexed for its own name on Dec 1 (research/05). Link straight to the app until it is.
- Rivals: about a dozen small DJ planner apps, 0 to 6 ratings each. Prediction ("what mixes well") is crowded: rekordbox Radar, Mixed In Key, KeyMatch, Mixgraph, DJ.Studio, now djay Pro 6's TrackSense. Memory of the DJ's own working transitions is nearly empty: only Wezeejay (0 US ratings). Nobody markets privacy, or a route to a request through the DJ's own mixes (research/04).
- Demand: a djay forum request (May 2026) for a button to save pairs that work; Digital DJ Tips teaches "mini playlists" of pairs that mix. Beginners' most repeated fear is blanking on what's next (research/03).
- The DJ wave: r/Beatmatch 97.9K (Oct 2021) to 218.9K (Oct 2026), growth slowing from 25% to 17% a year; SoundCloud DJ-set uploads +39% in 2025; Apple Music (Mar 2025) and Spotify (Sep 2025, mobile Dec 2025) inside DJ apps. Gen Z-specific evidence is anecdotal; the biggest DJ census puts the average DJ over 45. College is the beachhead because Nick is in it, not because it's proven to be the majority.
- Measurement: no SDK, by design. Use App Store Connect sources and cohorts (since Mar 2026), campaign links and offer-code redemptions (research/02).

## 3. Who, in order

1. **Beginners learning to mix.** r/Beatmatch, Crossfader's audience, Digital DJ Tips readers. They fear blanking; Try Next and the free tier serve them on day one. Nick is one of them (one pregame played, learning key mixing first), so his episodes are theirs.
2. **College and party DJs.** Open-format, requests all night, transitions in a notes app, phones out. Reached one at a time: @starhopapp's videos, TikTok Campus Hub at Middlebury, and the friend who sends them the clip.
3. **Mobile and wedding DJs.** Requests every night, heavy prep, off-season in January and February. Booth is built for them. Reach: mobile DJ podcasts and groups, Rekwest's audience.

Later: club DJs (long blends, fewer requests, wary of crutches).

## 4. The message

| Where | Line |
|---|---|
| Headline: subtitle, first store frame, site hero, every bio | Know what to play next |
| Second line | Starhop remembers every transition that worked and shows you where to go next. |
| Request hook | Playing [this]. They asked for [that]. Here's the way there. |
| Notes hook | Every transition you know lives in your notes app. Paste it in and see the map. |
| Learner hook | Will these two mix? Try Next says why. |
| Trust line | No account. Nothing collected. Free to start. |
| Bio (live on X since Dec 1; retired Dec 3, new lines for Nick's yes, voice.md) | Know what to play next. Starhop remembers the transitions that worked and maps your library as a night sky. Made by Nick, a college DJ learning in public. |
| Bio, TikTok (80 characters; retired Dec 3, voice.md) | Know what to play next. The DJ transition map. A college DJ learning in public. |

Words that work (DJs' own): what to play next, worked, mixes well, goes with, X into Y, the way there, request, transition, set, crate. Avoid: AI, algorithm, picks for you, autopilot, revolutionary, game-changer, and every word in the my-writing-style skill's don'ts. Starhop is a DJ's own memory, not a robot DJ; the research says AI talk costs trust now (Gartner 2026: 57% trust brand messaging less because of AI content).

Claims must match research/06-app-facts-from-code.md. Pro features say Pro on screen.

## 5. Channels

### 5.1 The App Store page (rank 1; agents and the lead; $0)

Apple: nearly 65% of downloads happen right after a search. The page is the only thing every channel shares.

- **Keywords** (iOS, 98 of 100): `bpm,key,harmonic,setlist,planner,mixing,tracklist,mashup,tempo,song,finder,notes,gig,cue,set,wheel`. Keep for now. After two weeks of data, drop any keyword with impressions and no downloads; candidates to test: `mix`, `playlist`, `camelot` (dropped over a trademark worry; revisit only if the lead judges the review risk low). Never other apps' names.
- **Screenshot captions** for 1.1 (Thursday's reshoot) carry search words ("Plan a DJ set", "Know what to play next", "BPM and key on every song", "Find the way to any request"). Whether Apple indexes caption text is unproven; it costs nothing.
- **Custom product pages** (up to 70; keywords can be assigned per page): three, with 1.1 (docs/plans/1.1.md): Requests for The Route (`ct=series-route`), Notes for Notes to Night Sky (`ct=series-notes`), Beginners for Will These Mix? and Learning in Public (`ct=series-mix`). Each series links to its page with its token and page ID (links in operations.md). They go to review with 1.1; until then the links show the default page.
- **Product Page Optimization:** the Frame B test Nick approved was to start with 1.0.1, which was pulled; ask the lead whether it starts with 1.1. 30 days.
- **Promotional text** rotates (app-store/listing.md has launch, New Year's Eve and semester versions).
- **Ratings:** the in-app prompt already waits for a good moment (research/06). Nick personally asks the first real users, his DJ friends included, to rate honestly, with nothing in return. Target: 10 ratings averaging 4.5+ in 30 days.
- **Student offer:** the public `STUDENT` code, live since Dec 1: "Two weeks free, then $14.99 for your first year" (Pro Yearly, about half price). In bios, captions and on the site (live Dec 1), instead of emailing support. Redeem link and terms: operations.md.
- **Featuring:** the 1.0 launch nomination covers Dec 8 to 15. A 1.1 app-enhancement nomination (the student-developer angle, the Star Map, iPad and Mac, accessibility, New Year's Eve prep) is drafted in app-store/featuring-1.1.md for Nick's yes; the lead submits it.

### 5.2 Nick's short videos (rank 2; $0; about 15 minutes of his time a week, an hour if on camera)

- **Accounts:** @starhopapp on TikTok, Instagram, YouTube and X, as **Creator** accounts (not Business), with Nick as the face and voice: a beginner DJ learning in public, building the app he wished he had. College students rank small creators far above brand posts (Fizz 2026: 27% vs 2% as what makes them try something), and Instagram's head says the feeds shift to "who says something". X and YouTube have their photo, banner, bio and App Store link (Dec 1); TikTok's web editor refused saves, so Nick sets its photo and bio in the phone app; Instagram is parked (Dec 1): its new-account checks blocked Chrome and Nick's phone, so launch week runs on TikTok, YouTube Shorts and X. Nick retries the phone app around Dec 5; until it works, he can upload Reels from Safari on his Mac himself (agents hand him the file and caption). Art: docs/marketing/social/.
- **Five series** (series.md has full specs): Will These Mix?, Learning in Public, Notes to Night Sky, The Route, Road to My First Party. The frame for all of them: "I'm learning, and this is how I keep track of what works."
- **Cadence:** about four real posts a week in all (Nick, Dec 3: "fourish"; voice.md), each uploaded natively to TikTok, Reels and Shorts (no watermarks; originality rules punish reposts of others, not your own cross-posting). One Instagram carousel a week (a Notes to Night Sky still sequence, or a key-wheel cheat sheet) for saves.
- **Testing:** Instagram Trial Reels show a Reel to non-followers first; use them to test two hooks for each new series before posting to followers.
- **Each post:** motion and words in the first second, the drop within 5 seconds, search words said and shown, zero to three hashtags (none on X), the bio link with its campaign token, and Nick's own replies to comments (voice.md). A comment naming a request becomes the next episode of The Route.
- **Music:** real songs, real transitions (Nick's Dec 1 decision). Post from Creator accounts; boosts need cleared audio.

### 5.3 How it spreads: one DJ, then a friend ($0)

Nick, Dec 1: "Literally nobody does clubs for this sort of thing. It's individuals and maybe a couple friends, across the board." So no club emails, club codes or club battles. The channel is the one-to-one send:
- Captions don't ask for sends (retired Dec 3: a stock call to action, voice.md). Sends come from posts worth sending; Instagram still weighs sends most for reaching strangers, and 70% of college students have sent a product to a friend or group chat.
- The share card (a route or set as an image, "Made with Starhop") ships in 1.1 (live around Dec 4 or 5), so the send is one tap.
- `DJFRIEND` (live Dec 1) gives the friend two weeks of Pro free, then $7.99 a month (from Dec 5, 2026; $4.99 before). Nick can mention it in his own words; an in-app share for it comes with 1.1.
- Share links (1.1): a shared route opens in the friend's Starhop, or a web page with the store badge (`ct=sharelink`).
- TikTok Campus Hub at Middlebury puts episodes in a feed of verified students: individuals, not clubs.
- Mobile and wedding DJs still get attention in January and February, when they're off and prepping, through podcasts and Rekwest, not groups.

### 5.4 DJ communities (rank 4; $0; about 20 minutes a week of Nick's time)

- Where: r/Beatmatch (219K), r/DJs (317K), r/DJSetups, r/Rekordbox, the djay community forum (where the save-pairs request lives), DJ TechTools forum, Crossfader's Discord (13K).
- How: Nick is a beginner, so he asks as much as he answers. Agents draft questions and answers in his voice; they go in the Sunday email, and after his yes agents post them from his Chrome (his six-year-old Reddit account has plenty of karma). Starhop comes up only when it answers the question. Launch posts only where moderators say yes: r/iosapps, r/macapps and r/SideProject in launch week (content/posts.md, updated); r/Beatmatch and r/DJs after three weeks of real participation.
- Read Reddit through PullPush; post only approved items.

### 5.5 DJ creators (rank 5; $90)

- **Gift first, December:** free Pro (a creator-only code, free year or lifetime) to 15 to 20 small DJ creators (5K to 100K followers) who make transition or beginner content; no strings, plus a code for their audience. Show women and nonbinary DJs in this list on purpose.
- **Paid, January or February:** one YouTube tutorial segment ($90, paid after it's live, marked as paid) with a beginner or party-DJ educator; only if the store page converts at 5% or better. YouTube tutorials keep sending viewers for years.
- **Partnership asks** (Nick sends): Crossfader (465K TikTok, member-perks program: Pro codes as a member perk), Digital DJ Tips (teaches the save-the-pairs habit; covers small tools; a review plus school codes), Rekwest (song requests come in through Rekwest, Booth finds the way there: joint content), DJ.Studio (20% affiliate precedent; Starhop as the phone-side companion to its desktop mix builder).
- Rates for scale: Collabstr 2026 average $186 per TikTok collab; nano creators $200 to $500 at agency rates (research/01).

### 5.6 Press and Apple (rank 6; $0)

- Three personal pitches once there are ratings: 9to5Mac's Indie App Spotlight, DJ TechTools, Digital DJ Tips (outreach/press-release.md and fact-sheet.md, updated). Never a wire.
- Featuring nominations as above.

### Not now

X (keep the handle; a Grok digest is optional), Threads and Bluesky (Nick won't use them), Product Hunt (one low-effort listing at most), paid ads (Apple Ads at the Music median of $1.92 per install and a 2.1% freemium download-to-paid rate is about $91 per paying user against a $23 median first-year revenue per payer). The exception: Apple's free $100 credit for new advertisers as a two-week keyword test. Nick said yes (Dec 1) as long as it stays free: he creates the Apple Ads account (Apple requires a card), the budget is capped at the credit, and it starts once the first ratings exist.

## 6. Money ($150, all on Nick's yes)

| When | What | Amount | Condition |
|---|---|---|---|
| First 30 days | Nothing | $0 | |
| Jan to Feb | One YouTube tutorial segment | $90 | Store page converts at 5% or better |
| Jan to Feb | One small TikTok creator post | $60 | One of our own series has passed 10K views, so we know the format |
| After the first ratings | Apple Ads keyword test | $0 (the $100 new-advertiser credit, capped) | Nick creates the account |

Free tools only (native schedulers or Buffer free, F5Bot, Google Alerts, PullPush).

## 7. The 90 days (day 0 = Dec 7)

| Phase | Dates | What happens |
|---|---|---|
| Set up | Dec 1 to 6 | X and YouTube profiles done; TikTok's photo and bio from Nick's phone (Instagram parked); STUDENT code (live Dec 1); 1.1 captions and store reshoot (Dec 3); Nick films episodes 1, 2 and 4 on Dec 5 or 6 (kit: https://claude.ai/artifact/W5sgkHJUKTkT7VkNnQSLDy); agents record episode 3 in the simulator; moderator notes for launch-week subreddits in the first Sunday email |
| Launch week | Dec 7 to 13 | An episode every other day; the share card and pair card once 1.1 is live (around Dec 4 or 5); Campus Hub; launch posts where moderators said yes; review replies; featuring window Dec 8 to 15 |
| Finals | Dec 14 to 18 | Nick's load drops to the Sunday email; queued episodes keep posting; creator gifting |
| Winter break | Dec 19 to Jan 10 | Nick's main filming window: key mixing, New Year's Eve, the road to his first party; press pitches once ratings exist; the Apple Ads credit test |
| Back to campus | Jan 11 to Feb 14 | Campus Hub at Middlebury; the paid YouTube segment and the small TikTok creator; mobile DJ off-season push; r/Beatmatch and r/DJs posts with moderators' yes; aim for Nick's first real set |
| Double down | Feb 15 to Mar 7 | Cut what didn't work; give its time to the best series and to whatever gets sent most |

**Checkpoints**

- Day 14 (Dec 21): store page conversion from search 3% or better? If not, change the first frame and recheck captions.
- Day 30 (Jan 6): 4% or more of downloads start a trial? If not, fix onboarding and the plans screen before more marketing.
- After 12 episodes: drop the weakest hook. If nothing has passed 1,000 views, change the format before posting more.
- Day 60 (Feb 5): one series past 10K views? Keep it, drop the weakest.
- Day 90 (Mar 7): pick the one channel to double.
- Any channel with nothing after three honest tries stops.

## 8. Targets (first 30 days after Dec 7)

| What | Where | Base | Stretch |
|---|---|---|---|
| Downloads | App Store Connect | 250 | 600 |
| Store page conversion from search | App Analytics | 5% | 8% |
| Ratings | App Store Connect | 10, avg 4.5+ | 20 |
| Trial starts per download | Subscriptions | 7% | 10% |
| Rank for "dj set planner" and "dj transition map" | Daily rank check | Top 3 | Top 1 |
| Episodes | Platforms | 16 posted, one past 10K views | One past 100K |

For scale: the median subscription app converts 2.6% of App Store downloads to paid in 35 days and makes about $72 a month a year after launch (RevenueCat 2026). The first 90 days are for finding the channel that works.

## 9. Product asks (to the lead)

1. **A share card** (route or set as an image, "Made with Starhop"): in 1.1, live around Dec 4 or 5 (Nick, Dec 1, night: "fold it into 1.0.1, and ship it ASAP"; 1.0.1 was then rejected and pulled on Dec 2, and everything ships as 1.1). Spec: docs/milestones.md. Sends are the strongest distribution signal on Instagram and the way college students pass things on (70% have sent a product to a friend or group chat).
2. **Universal links** so a shared route or set opens the app or the store.
3. "Made with Starhop" in set sheet and CSV exports.
4. A student path without email (the STUDENT code covers it for now).

## 10. Decisions (Nick, Dec 1)

1. On camera: yes, face and voice. Frame: a beginner learning in public (his girlfriend's idea).
2. Accounts: @starhopapp on TikTok, Instagram, YouTube and X, as Creator accounts.
3. Approvals: approve each series once, then a Sunday batch he can veto.
4. Posting: agents post approved items from his signed-in Chrome, Reddit included ("the less work I have to do the better").
5. Money: $0 for 30 days, then $150 behind checkpoints.
6. Apple's $100 ad credit: yes if free; capped at the credit; he creates the account.
7. Public STUDENT code: yes.
8. Share card: ship it now, not in 1.1 ("can ship literally tomorrow... no reason not to"). Then: "fold it into 1.0.1, and ship it ASAP." On Dec 2 App Review rejected 1.0.1 and Nick pulled it: the share card ships in 1.1 (review Dec 3).
9. The Sunday batch: an email from the mirror Gmail to his own address.

Also from Nick: FLX4, mostly house and EDM; one pregame played, learning key mixing first; no parties before finals, which end Dec 18; Middlebury can be named; in no DJ communities yet; Reddit account six years old with plenty of karma; someone can film him.

## 11. Risks

- **Indexing lag:** Starhop missing from search for weeks. Mitigation: direct links everywhere; watch daily.
- **Nick's time during finals:** the plan assumes only the Sunday email from Dec 14 to 18; winter break (Dec 19 to Jan 10) is the filming window.
- **Free tier generosity:** freemium converts about 5x worse than a hard paywall at 35 days (RevenueCat). Watch trial starts at day 30 before changing anything; the paywall already shows at the end of onboarding.
- **Request fatigue on r/Beatmatch:** request-collection apps spam it. Frame Booth as routing, never as another request app.
- **Backlash against the casual-DJ guy:** sell craft, not clout; show a range of DJs.
- **A muted clip:** the worst case for real-song posts. Accept it.

# Operations: how agents run Starhop's marketing

Written 2026-12-01 by the marketing lead session. This is the page an agent reads before doing anything. docs/marketing/plan.md says what we're doing and why; this page says who may do what, when, and how it's logged.

## The one-paragraph version

Agents research, draft, cut, caption, schedule, post and measure. Nick films about an hour a week on camera (face and voice), approves each new format once, and answers yes or no on each item. Agents post what he approved from his signed-in Chrome. Nothing goes out in his name without his yes, and nothing costs money without it. Everything that goes out is logged.

## What agents do without asking

- Research: forums, comments, competitors, App Store ranks, creator lists.
- Drafts: captions, posts, replies, review replies, emails (as Gmail drafts only), moderator notes, press pitches.
- Video: cutting episodes of an approved series from Nick's recordings or the simulator's demo library; the art director gates every cut at phone size.
- Store copy within the approved message (promotional text rotation, screenshot captions, custom product page text). The lead session makes the App Store Connect changes; agents send it the exact text.
- Numbers: the Monday note, the daily rank check, the log.
- Internal docs in docs/marketing/.

## What needs Nick's yes

| Thing | How he says yes |
|---|---|
| The first episode of any new series or format | Explicitly, once. After that, each episode goes out only after his explicit yes on its exact text, in the batch |
| Each post's line (Dec 3) | A yes, no or rewrite on each proposed line, one at a time or in a batch (voice.md). Silence isn't a yes |
| Every email or DM sent | Its exact text in the nightly message (or a batch he asks for); agents send it after his yes |
| Every review reply | His explicit yes on its exact text, in the batch, or the same day if urgent. Comments on posts he answers himself (Dec 3) |
| Moderator notes, launch posts in communities | Explicitly, per community |
| New accounts, free tools included | Explicitly; he creates them himself |
| Any money | Explicitly, per spend |
| His face, name or school in a new context | Explicitly |
| The app's name, subtitle or lead message | Explicitly |
| Paid partnerships and their terms | Explicitly |

Nick's standing words (decisions.md, 2026-11-18): "Don't let asking me for approval slow you down, especially not for something as trivial as words." So never ask about wording inside an approved format. Batch every ask. The Sunday batch is an email from the mirror Gmail (the Gmail connector) to Nick's own address (the userEmail Claude Code is given; never write it into the repo). Keep it to one numbered list, about ten items, each with what, where, when and the exact text or a link to the exact video. He replies yes all, no 3, or 3: change X. Nothing is sent or posted on silence: an item goes out only after his yes on its exact text, and a yes all counts only for items whose full text he saw. An approved item that hasn't gone out in seven days comes back once for a fresh yes.

## Hard limits

These protect the app and Nick's accounts. They aren't preferences; breaking one can get the app pulled or an account banned.

1. **Agents post only what Nick approved,** from his signed-in Chrome (Claude in Chrome), at a human pace: X, TikTok, Instagram, YouTube and Reddit (Nick, Dec 1). They never sign in as him, type a password, create accounts, run bots (no automated likes, follows, comments or DMs) or use second accounts. If a platform asks for a login, a code or a captcha, stop and tell Nick.
2. **Ratings come only through Apple's own prompt.** Never ask for five stars, never trade a code or anything else for a rating, never show the prompt only to happy users (App Review guidelines 3, 5.6.1, 5.6.3).
3. **Store metadata:** no prices in screenshots; no other app's name in the subtitle or keyword field (2.3.7). Other apps can be named in the description's import and export lines with the non-affiliation note, as today.
4. **Every claim is true of the shipped app.** Check research/06-app-facts-from-code.md. Pro features say Pro. No made-up reviews, numbers, users or testimonials.
5. **Paid posts are disclosed** (#ad or the platform's paid-partnership label), and a paid boost uses audio cleared for ads.
6. **Never put Nick's personal details** (address, phone, personal email) into an outside service or a draft. Middlebury, his school, can be named in public (Nick, Dec 1). The public contact is support@christoforakis.com.
7. **Never publish** `DJ notes.segue.json` or `DJ notes.enriched.segue.json` (his real library).
8. **Reddit is careful territory,** even though Nick lets agents post there (Dec 1: "the less work I have to do the better"). His account is six years old with plenty of karma. Post only approved items; put "I made this" in the first line of anything about Starhop; follow each subreddit's rules and ask moderators where they require it; and mostly ask and answer as a beginner learning to mix, mentioning Starhop only when it truly answers the question. At most one Starhop post per subreddit every few weeks. A ban there sticks to his name.

## Rules loosened on 2026-12-01 (Nick's words)

The archived docs (docs/marketing/archive/) still carry the old rules; this page wins.

- **Agents may post (Dec 1),** from Nick's Chrome, approved items only, Reddit included. See hard limit 1.
- **Music in videos: allowed.** Nick: "nobody follows that rule... we mustn't cripple ourselves by adhering to arbitrary restrictions." Real transitions with real songs are the content. Mechanics that still matter: TikTok Business accounts can only use the Commercial Music Library, so Nick's accounts are Creator accounts; a paid boost needs cleared audio; TikTok LIVE mutes copyrighted music. The worst case for an organic post is a muted clip.
- **djay and the tagline.** Nick: "nobody really uses djay Pro, so we don't need to change our tagline." "Know what to play next" stays. Don't rewrite positioning in reaction to a competitor's launch.
- **"Proven" isn't banned.** The site and store already use it. Use whatever reads naturally; DJs mostly say "worked", "mixes well", "goes with".
- **Other DJ apps can be named in content** when it helps a DJ ("for rekordbox users", "works beside djay"). Never trash-talk, never in the subtitle or keywords, never their logos.
- **Album art:** the Star Map has none. In close-ups of a Song page, blur covers if a shot will be boosted with money; in organic posts it's a judgment call, and nobody has been penalized for it that we know of.

## Nick's taste rules (from his notes, several said twice)

- Professional, never AI-made. "Really clean and professional, but not vibecoded claude-y."
- App footage and real DJ footage are the only pictures. No generated people, scenes, voices, AI art or stock.
- Captions sit directly on the picture, with a subtle drop shadow at most. No plates, bars, boxes or glow behind text ("looks like a powerpoint").
- The nebula from the app's Star Map is the signature. In social stills (Dec 3) it shows only at the app's own strength, with no painted clouds or extra glow (voice.md). No radial, symmetric gold-star emblems (they read as religious to him). Stars look like Starhop's own stars, never four-pointed sparkles or lens flares.
- Social cuts: the drop lands within 5 seconds. Trailers and ads: the camera only flies forward.
- A new kind of promo piece goes past Nick before release. The art director gates every visual.

## The week

| Day | Who | What |
|---|---|---|
| Monday | Agents | The five numbers to Nick (template below). Read the week's forum threads and comments; pick 3 threads worth his answer and write him notes (facts and gist, not a finished post). Pick the week's songs and requests for episodes. |
| Once a week | Nick | Films about an hour in one sitting on his FLX4, face and voice: four episodes' worth. At parties, a friend films. Drops files in ~/Desktop/Starhop Footage/Session [n] (session 1's kit: https://claude.ai/artifact/W5sgkHJUKTkT7VkNnQSLDy; agents write each session's kit as a Claude Doc). |
| Wed to Fri | Agents, art director | Cut about 4 posts, a proposed line for each (voice.md), search words, campaign link. The AD gates each at phone size. |
| Every evening | Agents | One message to Nick with the next day's items: each post's exact text per platform, any email or reply, numbered. |
| Every evening | Nick | Replies yes or no on each item (about 5 minutes). Agents post only the items he said yes to, from his Chrome, at uneven times. |
| Daily | Agents | Check comments, reviews and ranks. Flag the comments Nick should answer (he replies himself, Dec 3); draft review replies. Only something urgent (a bad review, a viral comment, a moderator reply) reaches Nick, by email. |

Nick's yes, Dec 5 ("I agree with your recommendation on all starhop decisions, whatever they may be"): the nightly message replaces the Sunday email; at most one agent-made post a week; X only carries his Sunday check-ins; 5 to 7 clips of him a week over winter break.

During finals (Dec 14 to 18) Nick approves the finals clips in one batch on Dec 13 and nothing else; agents post them. Winter break (Dec 19 to Jan 10) is his main filming window.

## The Monday note (five lines, nothing else)

```text
Week of [date]
First-time downloads: [n] this week, [n] since Dec 4. Trial starts [n], payers [n].
Ratings: [n], avg [x.x]. Outside users still saving after a week: [n of n].
Clips: [n] of [n] planned; best [n], median [n] views; median watch [x.x] s; new follows [n]; comment picks [n].
Creators and press: [n] sent, [n] replied, [n] posted; codes redeemed [n].
Moved most: [x]. Did nothing: [y]. Nick's minutes: [n].
```

Numbers come from App Store Connect through the lead (Analytics: Acquisition, Sources and campaigns; Subscriptions; Offer codes). Video numbers come from each platform's own analytics, which Nick can screenshot or agents read if he grants access; the Clips line says which ones count.

### The Jan 10 and Mar 1 rules

**Checkpoints**
- **Sun Dec 6, 9pm:** no footage means a 20-minute, 3-pair mini-session by Thu Dec 10.
- **Sun Dec 20:**
  - TikTok median under 200 views with average watch under 3 seconds: change the first frame before posting more.
  - Median of 1,000 or more: post a clip a day.
  - Apple Ads brand ad: only if clips are getting views, the morning rank check still shows the game first for "starhop", and the first rating exists.
  - Mac 1.0 not live by Dec 19: Digital DJ Tips gets the iPhone pitch on Dec 21, and Spinelli, Crossfader and the djay history screen wait.
- **Sun Jan 3:** video stays the main channel if 2 of these 4 hold: one clip at 5K+ views; a TikTok median of 500+; 150+ new followers; 10+ first-time downloads in one week.

**Sat Jan 10 decision,** on totals from Dec 4 to about Jan 8. First check that the minimum test ran: about 15 of your clips, about 15 creator sends (your DMs included), 1.1.1 live, and the first outside users asked. If it didn't run, extend once, to Jan 24.
- **Push:** 600+ first-time downloads with trial starts at 4% or more of downloads, or one source bringing 100+ in a week, twice. Then keep the break cadence into spring, spend the $150 on the best creator (format first), run Apple's free ad credit as a keyword test, look at a tier for gigging DJs, and keep meeting Middlebury DJs one by one.
- **Small app:** 150 or more downloads with trial starts at 2% or more, short of the push bar. Then one hour a week on the best channel, fixes only, Middlebury DJs one by one, and the Mar 1 check.
- **Pivot probe:** 150+ downloads but trial starts under 2%. If the payer calls passed, spring leads with "I play out" (Booth, requests, djay history). If they didn't: small app, no marketing.
- **Maintenance:** under 150 downloads, or none of the outside DJs still saving after a week and no channel near its bar.

**The payer calls pass** if 2 or more of the 3 to 5 DJs start the trial on the call or use Booth at a real gig within two weeks. What they say they'd pay doesn't count.

**Mar 1** (your Dec 3 rule): under 500 downloads means maintenance; 2,000+ downloads or 40+ payers means keep pushing; in between, a small app at an hour a week, looked at again Jun 1.

**What maintenance means:** the app stays live on iPhone, iPad and Mac. The lead fixes crashes and OS breakage only. Support email gets a weekly look. Agents stop marketing. Your time goes to pre-med, and no new app starts until one earns $500 in a month. You can still show it to any DJ you meet. If the clips found an audience but the app didn't convert, keep the channel: the audience is the asset.

## The log

Every item that goes out gets one line in `docs/marketing/log.md` (create it on the first post): date, what, where, link, campaign token, who approved. Nothing goes out twice, and the Monday note can trace results to posts.

## Campaign links and offer codes

- **Campaign link:** `https://apps.apple.com/app/apple-store/id6835251078?pt=129157358&ct=[CAMPAIGN]&mt=8`. The provider token is 129157358 (App Store Connect, Analytics, Campaigns; the lead, Dec 1). One `ct` per place. Live: `x` and `youtube` (profile links, Dec 1), `instagram` and `tiktok` (their bio links, once set), `web`; with 1.1 (live around Dec 4 or 5): `sharecard` (the share card's message; 1.0.1 was pulled). Planned: `sharelink` (the badge on the share page, live since Dec 1 at christoforakis.com/starhop/s/; the app starts sending these links in 1.1), `series-route`, `series-notes`, `series-mix` (the three custom product pages, below), `reddit-[sub]` (Dec 2: `reddit-sideproject`, `reddit-iosapps`), `friends` (Nick's texts to DJs he knows), `instagram-story` (link stickers on @starhopapp's Story), `nick-story` (Nick's own Instagram Story), `web-mix` (the site's mix checker), `press` (the press kit page), `discord-[server]`, `creator-[name]`, `press-[outlet]`, `campushub`. Apple shows a campaign once it has 5 first-time downloads.
- **Short links (Dec 2, Nick: "let's make it a little more stealth"):** in public, use `https://christoforakis.com/starhop/<code>`, never a raw apps.apple.com campaign link. Each code sends people straight to the App Store with its token (a 302 from the site's `_redirects`). The list is site/links.txt (code, token, optional page id); to add or change one, edit it and the lead runs site/deploy.sh. Codes on Dec 2: `ig` instagram, `tt` tiktok, `yt` youtube, `x` x, `igs` instagram-story, `me` nick-story, `hey` friends, `sp` reddit-sideproject, `ios` reddit-iosapps, `bm` reddit-beatmatch, `djs` reddit-djs, `campus` campushub, `route` / `notes` / `learn` the three series pages.
- **Custom product pages** (created Dec 1 by the lead; in App Review with 1.1 since Dec 3, and until a page is approved its link shows the default page, so the links are safe to use now):

  | Page | Series | Page keywords | Link |
  |---|---|---|---|
  | Requests | The Route | gig, set, cue, planner | `https://apps.apple.com/app/apple-store/id6835251078?pt=129157358&ct=series-route&mt=8&ppid=34a7a5cd-9870-48be-9ff9-8c7ea935dcb9` |
  | Notes | Notes to Night Sky | notes, tracklist, setlist, mashup | `https://apps.apple.com/app/apple-store/id6835251078?pt=129157358&ct=series-notes&mt=8&ppid=93b341d1-93d0-4503-90d5-8c29f0f1dfe2` |
  | Beginners | Will These Mix? and Learning in Public | harmonic, mixing, key, bpm, wheel, tempo | `https://apps.apple.com/app/apple-store/id6835251078?pt=129157358&ct=series-mix&mt=8&ppid=3e7a627e-ed52-484d-b359-aa3c894345ea` |

- **Offer codes** (the lead creates them in App Store Connect; the first full program is in docs/marketing/archive/launch-plan.md):
  - `STUDENT` (public, **live since Dec 1**): Pro Yearly at $14.99 for the first year, paid up front, after the two-week free trial; new and expired subscribers; 25,000 redemptions, no end date. Say it as: "Two weeks free, then $14.99 for your first year." Redeem link: `https://apps.apple.com/redeem?ctx=offercodes&id=6835251078&code=STUDENT`. Nothing checks that the person is a student, so it's fine in public bios and captions. Track redemptions (App Store Connect, Offer codes). On the site's landing page since Dec 1 ("Use the code STUDENT.", linking to the redeem URL).
  - `DJFRIEND` (public, **live since Dec 1**, Nick's yes): Pro Monthly, two weeks free, then $7.99 a month from Dec 5, 2026 ($4.99 before); new and expired subscribers; 25,000 redemptions, no end date. It's the code for the friend: say it as "Two weeks of Pro free, then $7.99 a month." Redeem link: `https://apps.apple.com/redeem?ctx=offercodes&id=6835251078&code=DJFRIEND`. Nick can mention it in his own words (voice.md); the in-app share for it is being specced for 1.1.
  - **Creator year** (one-time codes, made Dec 2 by the lead): Starhop Pro Yearly free for one year, for new and expired subscribers. After the year it renews at $29.99 unless the person turns it off, and every message carrying one says so. Each code works once and expires June 1, 2027. A code redeems only while the app is on sale, and can take up to an hour to start working. For creators, press and TestFlight testers. The codes live outside the repo, in Nick's Documents ("Starhop private/offer-codes", README.txt first). Use creator-year-50.csv only, and fill in "given to" and "date" as each one goes out. The other 450 in the batch (Apple's smallest is 500) stay untouched; ask the lead for more. Never paste a code anywhere public or into the repo. Sending one is sending a message, so it goes out only with Nick's yes.
  - Still planned: one public code per creator for their audience, and `FOUNDINGDJ` for early testers. No club codes: Nick says DJs adopt tools as individuals and a couple of friends (Dec 1).
  - Custom code names appear in sales reports, so each code is its own attribution.
  - Redemption: the code's redeem link (`https://apps.apple.com/redeem?ctx=offercodes&id=6835251078&code=<CODE>`), or in Starhop, Starhop Pro, then Redeem Code. Put one of those in every message carrying a code.

## Scheduled tasks to set up after Nick's yes

| Task | When | What it does |
|---|---|---|
| Pulse | Daily, 8am | Read DJ forums (djay community, DJ TechTools, Digital DJ Tips comments), Reddit through Arctic Shift (arctic-shift.photon-reddit.com) and alert emails; flag threads and comments worth answering |
| Rank check | Daily | App Store web search for: starhop, starhop dj, dj transitions, dj transition, dj transition map, dj set planner, dj planner, harmonic mixing, camelot wheel, bpm key, song key finder (Tools/marketing/rankcheck.py). Log positions |
| Monday note | Mondays, 9am | The five lines above |
| Competitor watch | Weekly | New DJ planner apps and updates; djay, rekordbox and Serato feature news |

## Tools

- **App Store Connect** through the lead (analytics, codes, store changes).
- **The App Store's web search** for ranks (no account).
- **Arctic Shift** (arctic-shift.photon-reddit.com) to read Reddit posts and subreddit sizes; Reddit itself blocks automated reading, and PullPush's archive stops at Oct 13, 2026.
- **Gmail connector** (the mirror Gmail): urgent notes to Nick; approved outreach.
- **Claude in Chrome** in Nick's signed-in Chrome: posting approved items, and the platforms' own schedulers (TikTok Studio, Meta Business Suite, YouTube Studio, X). Since Dec 2 all four are signed in as @starhopapp in Nick's Chrome. Instagram's bio link and pinning, and TikTok's pinning, exist only in the phone apps, so those go to Nick. **Reddit is off limits to agents' browsers:** Claude in Chrome and the built-in browser both refuse reddit.com, so agents draft and Nick pastes.
- **Nick OS** is optional; its writes failed on Dec 1.
- **Grok** (Nick's) for an optional daily X digest; agents write the prompt, Nick sets it up.
- **Codex** for rote code work (see HANDOFF.md).

## Writing as Nick

For social posts, voice.md decides: a proposed line per post, his yes, nothing invented about him. Captions, replies and emails go out under his name, so write them in his voice: the `my-writing-style` skill (its Social posts section covers captions). In short: point first, short sentences, contractions, plain words, dry humor now and then, no em or en dashes (a hyphen, comma or parentheses instead), no "AI", "algorithm", "delve", "elevate", "game-changer" or any of the profile's banned words, no exclamation-mark runs. Emails open "Hi [name]," and sign off "Best," then "Nick". He's a college DJ talking to DJs; never sound like a brand.

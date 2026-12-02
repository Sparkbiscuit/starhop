# The plans screen

Starhop Pro's paywall, everywhere it appears. Written 2026-11-28 for track A2 (branch `m3-onboarding`), on top of track A1's `ProStore` and `presentPlans(_ reason: PlansReason, onPro:)` (branch `m3-storekit`; `onPro` runs when the sheet closes with Pro on). Products, prices, gating and the 3.1.2 rules are docs/spec/monetization.md; this is how it looks and what it says. Onboarding, which ends on it, is [onboarding.md](onboarding.md).

## The idea

A quiet sheet that says what Pro adds, for the moment that brought the DJ here, with Apple's own purchase controls under it. No countdowns, no struck-out prices and no per-day maths. The DJ should leave either paying or reassured that nothing they made is locked.

## Decisions

Art director's calls; Nick may overrule.
- **StoreKit's own controls** (`SubscriptionStoreView`) do the plans, the prices, the trial wording and the buttons. They're localized, they read eligibility, and they meet 3.1.2 as Apple draws it. We add a header and lifetime; we don't redraw prices.
- **No per-month figure anywhere.** The yearly plan is "$29.99 a year", never "$2.50 a month". The billed amount is then the only price, so it's the most prominent by definition.
- **The headline follows the reason.** A DJ who hit the 21st transition reads about transitions, not about Booth.
- **"Continue Free" only in onboarding,** and where the free plan can carry on (a shared set's Add over Free's limits, share-links.md): there it takes the close's place on iPhone and iPad, as onboarding's does, and Not Now's on the Mac (the art director, 2026-12-01). Only Continue Free carries on; a swipe down, or Esc on the Mac, backs out and nothing is added (the 1.1 review). Everywhere else, `.upgrade` included, the close is the system's close button: the DJ came to do one thing and knows how to leave.
- **The reassurance line is always there:** free keeps what you made. It's the most persuasive sentence on the screen for a DJ who's worried about lock-in.

## Layout

A sheet on every device: iPhone `.presentationDetents([.large])`, so a swipe down also closes it; iPad and the Duo open `.presentationSizing(.form)`; the Mac a sheet 540 × 760. Always night (nightNavy, dark scheme), like the rest of the app.

From the top:
1. **The close** (top trailing). In onboarding, a text button **Continue Free** (`.body.weight(.semibold)`, ink1, glass capsule). Elsewhere, the system close button (`Button(role: .close)`, the glass ×). On the Mac it's at the foot's leading edge, "Continue Free" or "Not Now" (`.body.weight(.semibold)`, ink1), the system's glass button at `.controlSize(.large)` as on iPhone and iPad (2026-11-29; a bare word until then, which read unfinished beside StoreKit's buttons: a glass button is the native control, not the filled pill art-bar.md 16 means), with Esc, in a row of our own under the plans: the sheet toolbar's cancellation place showed only one of two buttons, so Not Now went missing (the group A gate, 2026-11-28).
2. **The mark.** `StarhopMark(animated: true, size: 64)`, lit; its hop draws on once (Reduce Motion: shown drawn). 28pt from the top.
3. **The headline.** `.largeTitle.bold()`, ink1, centred, up to two lines, 16pt under the mark.
4. **The line under it.** `.body`, ink2, centred, at most 340pt wide, 8pt under.
5. **What Pro adds.** Five rows, 24pt under the line, in a column at most 360pt wide, leading-aligned: a 28pt-wide glyph in ink2 (`.body` scale; the subscribe button is the screen's one gold, rows.md 6), then the words in `.body` ink1. 12pt between rows. The reason's own row goes first and its words are `.semibold`; the others keep their order.
6. **The reassurance.** `.footnote`, ink2, centred, 20pt under the rows.
7. **Lifetime.** 32pt under the reassurance, `ProductView(id: lifetimeID)` with `.productViewStyle(.compact)`: its name, its description and its price button, from StoreKit, on the night with no hairline and no tile (the audit, 2026-11-28). A lifetime owner never sees this screen.
8. **The plans** (the store view's controls, pinned at the bottom by `SubscriptionStoreView` itself): Yearly then Monthly, yearly selected.

Items 2 to 7 are the store view's marketing content (`SubscriptionStoreView(groupID:) { … }`), so they scroll together above the pinned controls.

**The edges** (the audit, 2026-11-28). No drawn bar or hairline at either end. Above the pinned plans the words fade to nightNavy over 32pt: a gradient mask, with 32pt of content margin so the end of the scroll sits clear of it, and no row ever shows cut flat. At the top the same mask is clear across the bar that holds Restore Purchases and the close, and the words fade in under it over as far as they've scrolled, up to 32pt (at rest nothing is faded), so a title scrolled up dissolves under the buttons instead of showing between them. Both fades are a smoothstep over 24pt, then night for the 8pt nearest the control, so no line of text shows faintly against a card (2026-11-29: ended at the edge itself, Lifetime's description still showed, cut by the cards' corners; the top fade ran the wrong way, night only at the bar's edge itself, until the same day). With the plans pinned, the words themselves also end where that night starts, 8pt above the cards: with the mask alone, the top of Lifetime's line still showed faintly there, past the mask (drawn, it seems, by the bar's hard edge effect), until the words were cut at the source. The Mac's sheet has its buttons at the foot, so its top fade sits under the sheet's own top edge, the same 32pt as the words scroll (2026-11-29: scrolled, "Starhop Pro" was cut flat by that edge); its hard edge draws the plans' bar a shade lighter than the night, which nothing the app sets reaches (hiding the edge lets Lifetime show between the cards), so there the words fade to the night just above a lighter bar. The fades are measured from the controls, not the scroll view's frame, which runs under them (the group A gate, 2026-11-28, in onboarding.md): the foot fade is fully night at the plan cards' top edge (the Mac: the bar's top edge), and the top fade fully clear across the button row's height, then 32pt of fade under it, so no word meets a control half-drawn. **No block is cut or half-faded at rest** (2026-11-29): the cut never falls through the reassurance or Lifetime. At rest the foot fade is none, as the top's is, and the cut is the cards' top edge; the fade deepens to 32pt as the words scroll, its 8pt of night with it; a block the cut would go through, or, scrolling, one that reaches into the fade, is held back whole, night like the fade, until it has scrolled clear, then shows. At rest on iPhone Lifetime's price button had been cut in half (its glass draws past the mask, so the cut alone took it), and on iPad the reassurance faded mid-line. StoreKit's own Liquid Glass was tried first the same day (no control background or card fill of ours, the soft edge at the foot): the cards are see-through, so Lifetime's description and the Terms and Privacy line showed through them on iPhone, and on the Mac the bar's edge stays hard and sliced Lifetime's description. So the bar stays night and the cards surface2.

**Gold** (rows.md 6): Try It Free is the one gold fill. The glyphs are ink2, Lifetime's price button and the iPhone's × are ink1, and the Terms and Privacy links ink2. StoreKit tints the picker's plan names and selected ring with the subscribe button's tint, so the names stay gold: an ink1 tint turns Try It Free white, a button style turns the cards into gold capsules, and a custom picker (`SubscriptionPicker`) redraws them as tall list rows, which is redrawing StoreKit's controls.

### The store view's settings

- `SubscriptionStoreView(groupID: ProStore.groupID)` with the marketing content above.
- `.subscriptionStoreControlStyle(.prominentPicker)` where available, else `.picker`: the two plans as cards.
- **Yearly pre-selected.** Use StoreKit's selection API for the group if the SDK has one (check the docs; don't guess a name). If it doesn't, order the products so yearly comes first, which the picker selects.
- `.storeButton(.visible, for: .redeemCode, .policies)`. Redeem Code shows as the store view draws it, under the plans. **Restore Purchases is ours** (2026-11-28), in the toolbar across from the close (on the Mac, at the foot's trailing edge, across from Not Now, in ink1, the same large glass button): StoreKit's Restore hands nothing back, so it couldn't say when there was nothing to restore.
- `.subscriptionStorePolicyDestination(url: termsURL, for: .termsOfService)` and `(url: privacyURL, for: .privacyPolicy)`, with `https://christoforakis.com/starhop/terms` and `https://christoforakis.com/starhop/privacy` (track E publishes both).
- **The subscribe button is the screen's one gold fill:** starGold with goldInk words. Set `.tint(.starGold)` and check the label. If StoreKit draws white on gold (a blocker under art-bar.md), give it a button style that draws goldInk on starGold, as `.glassProminent` does elsewhere in the app. Keep StoreKit's own button words ("Try It Free", "Subscribe"); don't override them.
- `.subscriptionStoreControlBackground` plain: surface1, no gradient mask.
- **Trial eligibility** is StoreKit's: an eligible DJ sees two weeks free, then $29.99 a year; a DJ who has had the trial sees $29.99 a year. Our own copy never states a price or a trial, so it can't disagree with StoreKit's.

### Not on this screen

- No Apple Music, Spotify or SoundCloud, in words or glyphs (App Review 4.5.2; monetization.md).
- No trial toggle, no "most popular" badge, no struck-out price, no timer.
- No feature that's free shown as Pro. The map, BPM and key, the mix check, Apple Music, the JSON backup and one set are free, and stay out of the rows.

## Headlines

| Reason | Headline | Line under it | First row |
|---|---|---|---|
| `.onboarding` | Starhop Pro | Every transition, every set, and the way to any request. | (the usual order) |
| `.transitionLimit` | Save your 21st transition. | Free holds 20. Pro holds every one you jot. | Unlimited… |
| `.setLimit` | Make your second set. | Free holds one set. Pro holds as many sets and chains as you make. | Unlimited… |
| `.paths` | Find the way to any request. | Pro finds the hops from what's playing to what they asked for. | Paths… |
| `.booth` | Take Starhop to the decks. | Booth shows what can follow, with your notes, in type you can read in the dark. | Booth… |
| `.export` | Take your set anywhere. | Print it, or open it in rekordbox or any app that reads a playlist. | Exports… |
| `.sync` | Your library, on every device. | iPhone, iPad and Mac, kept in step through iCloud. | iCloud sync… |
| `.bigImport(transitions: n)` | Keep all n transitions. | Free holds 20. Pro keeps everything you brought in, and everything after. | Unlimited… |
| `.upgrade` (Starhop Pro… in the menus, the locked flow chart) | Starhop Pro | Every transition, every set, and the way to any request. | (the usual order) |

**The rows**, in their usual order:

| Glyph | Row |
|---|---|
| `infinity` | Unlimited transitions, sets and chains |
| `point.topleft.down.to.point.bottomright.curvepath` | Paths to any request |
| `headphones` | Booth, for the night itself |
| `square.and.arrow.up` | Set sheets, CSV, M3U8 and rekordbox exports |
| `icloud` | iCloud sync across iPhone, iPad and Mac |

The glyphs are the ones those features already use in the app (Find a Path, Booth, Share).

**The reassurance:** "Free keeps 20 transitions and one set. Nothing you make is ever locked away."

## What happens after

- **A purchase** closes the sheet with the store's own confirmation, then a success haptic. If a gate brought the DJ here, what they were doing carries on: the 21st transition saves, the second set is made, the path opens, Booth opens, the export runs, sync turns on. That's A1's `presentPlans` completion; A2 wires each caller.
- **The close** returns the DJ to where they were. The blocked action doesn't happen and nothing else changes; the gate can be hit again.
- **Restore** that finds Pro closes the sheet as a purchase does.
- **When it doesn't work,** an alert says so in one line, and the sheet stays: a failed purchase ("Couldn't finish the purchase. Try again in a moment."), one waiting for approval, Ask to Buy ("Waiting for approval. Starhop Pro turns on once it's approved."), and a restore that finds nothing ("Nothing to restore on this Apple Account.") or can't reach the App Store. A cancelled purchase says nothing.
- **iCloud sync is listed only when this launch would sync on Pro.** A Release build before sync ships (`SyncLaunch.isOnInRelease`) leaves the row out, so a reviewer never sees a feature that isn't there.
- **Onboarding's** plans screen closes onto the DJ's map (onboarding.md, How it ends).

## Ways in, besides the gates

- **The Mac:** Starhop ▸ Starhop Pro…, under About. **iPhone and iPad:** the Library's More menu, "Starhop Pro…", after Tempo Range. Both open it as `.upgrade`: onboarding's words, the system close.
- **A Pro DJ** who opens it sees the store view's own current-plan state, which offers Manage Subscription. A lifetime owner sees a short page instead: the mark, "You have Starhop Pro for good.", and Done.

## The free plan's own surfaces

Where Free meets a Pro feature without a gate's sheet in the way (A1 made these; this is how they look).

### The locked flow chart (every set but the first)

- **The same card** the chart lives in, at the chart's own height, so the set page doesn't jump between a free and a Pro set.
- **Inside it:** the set's real chart drawn at 20% opacity with no points, labels or interaction, so the DJ sees the shape their set would have; over it, centred, one line in `.subheadline` ink1, "See this set's energy, BPM and key with Starhop Pro.", and 12pt under it a **See Plans** button, the system's glass button at `.controlSize(.large)` (ink1 words, a gold `chart.xyaxis.line` glyph; a hand-filled surface2 capsule until 2026-11-29). Not a gold fill: the set page keeps its own.
- **VoiceOver:** the card is one element, "Flow chart, with Starhop Pro", with See Plans as its action. The dimmed chart isn't read.
- See Plans opens `presentPlans(.upgrade)`; `onPro` draws the chart in place with `Motion.standard`.

### Sync's status line

- Where the status line says iCloud sync is off or paused for a free DJ, a **See Plans** text button follows it on the same line (wrapping under it if it must), in `goldText`, `.subheadline.weight(.semibold)`. Gold words, not a fill. It opens `presentPlans(.sync)`; `onPro` turns sync on, as the gate does.

### "Keep all N transitions" after an import

- No new surface: when the import's last sheet has closed and the library is over 20, `presentPlans(.bigImport(transitions: n))` opens 0.6s later, once. It never comes up mid-review and never blocks the import, which has already landed.

### Strings for these

| Key | Text |
|---|---|
| `plans.locked.flowChart` | See this set's energy, BPM and key with Starhop Pro. |
| `plans.locked.flowChart.spoken` | Flow chart, with Starhop Pro |
| `plans.seePlans` | See Plans |

(If A1 already added a See Plans key, use it and drop `plans.seePlans`.)

## App Store Connect text

For the lead to enter (track F). Display names at most 30 characters, descriptions at most 45.

| Product | Display name | Description |
|---|---|---|
| Group | Starhop Pro | |
| Monthly | Starhop Pro Monthly | Every Pro feature, billed monthly. |
| Yearly | Starhop Pro Yearly | Every Pro feature, billed yearly. |
| Lifetime | Starhop Pro Lifetime | Pay once. Every Pro feature, for good. |

## Strings

All approved (sprint-2026-11-28). A2 adds them to the catalog and to `Tools/strings/approved.txt` under "# The plans screen, 2026-11-28 (docs/design/plans-screen.md)". `plans.headline.bigImport` takes the count (`%lld`); it's always over 20, but give it the catalog's plural variations anyway.

| Key | Text |
|---|---|
| `plans.headline.onboarding` | Starhop Pro |
| `plans.line.onboarding` | Every transition, every set, and the way to any request. |
| `plans.headline.transitionLimit` | Save your 21st transition. |
| `plans.line.transitionLimit` | Free holds 20. Pro holds every one you jot. |
| `plans.headline.setLimit` | Make your second set. |
| `plans.line.setLimit` | Free holds one set. Pro holds as many sets and chains as you make. |
| `plans.headline.paths` | Find the way to any request. |
| `plans.line.paths` | Pro finds the hops from what's playing to what they asked for. |
| `plans.headline.booth` | Take Starhop to the decks. |
| `plans.line.booth` | Booth shows what can follow, with your notes, in type you can read in the dark. |
| `plans.headline.export` | Take your set anywhere. |
| `plans.line.export` | Print it, or open it in rekordbox or any app that reads a playlist. |
| `plans.headline.sync` | Your library, on every device. |
| `plans.line.sync` | iPhone, iPad and Mac, kept in step through iCloud. |
| `plans.headline.bigImport` | Keep all %lld transitions. |
| `plans.line.bigImport` | Free holds 20. Pro keeps everything you brought in, and everything after. |
| `plans.row.unlimited` | Unlimited transitions, sets and chains |
| `plans.row.paths` | Paths to any request |
| `plans.row.booth` | Booth, for the night itself |
| `plans.row.exports` | Set sheets, CSV, M3U8 and rekordbox exports |
| `plans.row.sync` | iCloud sync across iPhone, iPad and Mac |
| `plans.reassurance` | Free keeps 20 transitions and one set. Nothing you make is ever locked away. |
| `plans.continueFree` | Continue Free |
| `plans.notNow` | Not Now |
| `plans.lifetimeOwned` | You have Starhop Pro for good. |
| `command.starhopPro` | Starhop Pro… |

## Shots that prove it

With the `.storekit` file in the scheme (A1's) and a debug flag `-StarhopPlans <reason>` that opens the sheet at launch (`bigImport:143` for the big import):
- `phone|plans-onboarding|dark|-StarhopPlans onboarding`, and the same for `transitionLimit`, `booth` and `bigImport:143`.
- `phone|plans-onboarding-ax5|dark|…` at AX5: the headline wraps whole, the rows wrap under their glyph, the pinned controls stay usable.
- `ipad|plans-paths|dark|-StarhopPlans paths`.
- `mac|plans-sync|dark|-StarhopPlans sync` (a hand check if the Mac is asleep).
- One shot after the trial is used (StoreKit Transaction Manager, or a second `.storekit` configuration), to show "$29.99 a year" with no trial.

Each must show: the billed amount as the only price on the plans; the trial and the price after it on yearly when eligible; Restore, Redeem Code, Terms and Privacy visible without hunting; goldInk on gold; the close where this doc puts it; no clipped words.

## What a person checks

- A sandbox purchase of each product on a device, and Restore on a second device.
- Redeem Code opens Apple's sheet (codes only work once the app is live; a sandbox code before that).
- That the Terms and Privacy links open the published pages.

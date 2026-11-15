<!-- Research report, 2026-11-15. Monetization plan. Kept verbatim; dated facts may change. -->

# Monetization plan for Segue (working name)

**Bottom line:** ship freemium with every music-service connection free, show a trial paywall right after the user sees their own map, and keep "Continue free" on it. Year one will most likely net a few thousand dollars, not a living.

`docs/app-plan.md` is now stale: it still says 50 transitions, Family Sharing off, and includes local-file mixing. I edited nothing.

## 1. Paywall model
- **Benchmarks.** RevenueCat's 2026 report (Mar 19, 2026) puts median download-to-paid by day 35 at 10.7% for hard paywalls and 2.1% for freemium. Revenue per install at day 60 is $3.09 against $0.38, and year-one retention of yearly subscribers is 27% against 28%. https://www.revenuecat.com/blog/growth/subscription-app-trends-benchmarks-2026
- **Why not a hard paywall anyway.** Those figures skew toward apps that buy high-intent traffic. Here it would put Apple Music behind payment (section 2), and Mixgraph and KeyMatch are both free to download.
- **Day 0 matters most.** Roughly 82% (RevenueCat) to 90% (Adapty) of trial starts happen on day 0, per secondary summaries, so the paywall belongs in onboarding.
- **Free-tier size.** 20 transitions and one set is about right, and 50 was too loose: your own `DJ notes.segue.json` holds 32 tracks and 14 links, so you would never hit either cap. The count alone won't convert; feature gates must do the work.
- **Free:** all service connections, Camelot/BPM everywhere, the basic "can these mix?" score, the before/after tree, 20 transitions, one set.
- **Pro:** unlimited transitions and sets, paths to a requested song, the network view, energy/BPM/key set flow, exports, iCloud sync.
- **Lapsed subscribers** keep everything readable and exportable and just can't add more. DJs are hostile to subscriptions, and holding data hostage will earn one-star reviews.

## 2. The Apple Music question
- **The text.** Guideline 4.5.2(i), fetched today: "your app may not require payment or indirectly monetize access to the Apple Music service (such as in-app purchase, advertising, requesting user info, etc.)." https://developer.apple.com/app-store/review/guidelines/
- **Precedent.**
  - Marvis Pro is $9.99 up front and is purely an Apple Music client. https://apps.apple.com/us/app/marvis-pro/id1447768809
  - Longplay is $7.49 up front and plays Apple Music libraries. https://apps.apple.com/us/app/longplay/id1495152002
  - Albums is free with Premium at $1.99/month, $18.99/year or $89.99 lifetime. Premium sells its own features (listening reports, scrobbling, release feed, credits). https://apps.apple.com/us/app/albums-music-library-player/id1469948986
- **Not precedents.** I found no sign that Mixgraph or KeyMatch use Apple Music; both import from rekordbox. I could not confirm Soor, Cs Music Player or MusicBox.
- **No ruling from Apple.** A developer asked this exact question on Apple's forums and got zero replies. https://developer.apple.com/forums/thread/776766
- **My read of the line.** Apple tolerates paid apps that use MusicKit when the money buys the app's own features. The exposed design is an in-app purchase that gates the Apple Music connection itself; "in-app purchase" is the first example the clause names. A hard subscription paywall is exactly that shape, and a new individual developer has no track record to lean on.
- **Rule to follow.** Search, library import, playback and playlist export stay free, and paywall copy never mentions Apple Music.
- **Same rule for the others.** SoundCloud's terms bar in-app purchases for features already on SoundCloud. Spotify's five-user cap means it can't be a marketed feature at all.

## 3. Pricing and packaging
- **$4.99 monthly and $29.99 yearly hold.** Yearly undercuts KeyMatch and djay ($49.99) and Mixgraph ($69.99). It is on the cheap side; raising prices later for new subscribers is easy, lowering looks bad.
- **Drop the 6-month plan at launch.** At $19.99 it is dominated by yearly ($10 more for double the time) and adds a third product to explain. The one argument for it is a "semester plan" for college DJs; an offer code does that better.
- **Default to yearly**, pre-selected and labelled with the per-month price.
- **Trial: 14 days on yearly only.** It covers one prep-and-gig cycle. Trials of 17–32 days convert at a 42.5% median against 25.5% for under 4 days (RevenueCat 2026, which flags this as correlation). A customer gets one introductory offer per subscription group. https://developer.apple.com/app-store/subscriptions/
- **Lifetime at $79.99: add it at launch.** With median yearly retention near 28%, an average yearly subscriber is worth roughly $45–50 over time (my estimate), so $79.99 beats it. Lifetime and one-time purchases rose from 6.4% to 10.3% of revenue between 2023 and 2025 (Adapty 2026). https://adapty.io/state-of-in-app-subscriptions-report/
- **Regional prices.** Let Apple equalize from the US price, then hand-check Germany and the UK, since German party rap is your audience.
- **Family Sharing.** Apple says turning it on "can't be undone." For a solo tool the revenue effect is small either way; I found no published before-and-after numbers.
- **Students.** Apple has no student verification, so use custom offer codes.

## 4. Apple's tools
- **Offer codes.** Custom codes (for example a club's name) allow up to 25,000 redemptions per batch and 10 active offers per subscription, and can target new, existing or expired subscribers. https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-subscription-offer-codes
  - One code per DJ school, college club and creator.
  - Redemptions are counted per code, which gives attribution with no tracking.
- **Win-back offers.** They need iOS 18 / macOS 15 for the in-app sheet, are targeted by paid duration and months lapsed, and allow five active per storefront. Set one up around month six. https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-win-back-offers
- **Promotional offers.** Skip until there are churned subscribers to target.
- **Paywall.** Use `SubscriptionStoreView` with the policy-link and restore-button modifiers. Its terms and privacy links come from App Store Connect, which removes the commonest 3.1.2 rejection. It covers one subscription group, so the lifetime button sits beside it as a custom element.
- **No third-party SDK at launch.** By my arithmetic an A/B test needs about 3,400 paywall viewers per arm to detect a 30% lift on a 5% baseline, which is more than a year of traffic. Revisit RevenueCat or Superwall past roughly 2,000 downloads a month.
- **Product pages.** Product page optimization needs the same traffic, so wait. Custom product pages are worth two now: one for set planning, one for harmonic mixing.
- **In-app events.** Minor; use one for the launch.

## 5. Onboarding
Sequence:
1. Three screens built from the real UI.
2. Connect Apple Music (skippable).
3. Bring songs: paste notes, pick a playlist, or open a rekordbox XML.
4. The aha moment: their own map appears with a first chain.
5. Paywall with "Continue free".

- **Import everything, then cap.** If the import exceeds 20, show the whole map, then say "Keep all 143 transitions." That is the strongest pitch the app has.
- **Later paywalls are contextual:** the 21st transition, a second set, path-finder, export, turning on sync.
- **Multi-page paywalls.** Superwall measured 12.41% conversion against 9.07% for single-page across 40M opens (Feb–May 2026). https://superwall.com/blog/new-postmulti-page-onboarding-paywalls-convert-37-better-than-single-page-heres-why
- **Review safety.**
  - Make the billed price the most prominent text, and state what is charged and when the trial ends.
  - Keep Restore visible without scrolling.
  - Put terms and privacy links in both the app and the store listing.
  - Don't use a toggle that hides the trial terms, and keep the close button clearly visible.

## 6. Retention and growth
- **Expect churn.** About 35% of annual cancellations happen in month one (RevenueCat 2026).
- **What keeps people.** The map grows in value with every gig. The core loop is: plan, play, then log what worked.
- **Notifications.** Local and opt-in only, tied to a set's date: "Friday's set: 3 songs have no saved way out," and a morning-after "Which transitions worked?"
- **ASO.** Name it "<Name>: DJ Set Planner"; Mixgraph already uses that phrase, so the subtitle should carry "transitions, Camelot key, BPM". Keep competitor brand names out of visible metadata.
- **Channels.**
  - Your own short videos of "path from this song to that request," which is the most demoable feature.
  - The live web prototype with an App Store banner.
  - College DJ clubs, via codes.
  - Reddit and Discord: I didn't check each community's self-promotion rules; ask the moderators first.
- **Referral.** Per-creator codes, plus set sheets and map images that carry a small wordmark.
- **Launch.** TestFlight with 20–50 DJs, collect quotes, then release at the start of a semester or before formals and festival season.

## 7. Expectations (year one, after Apple's 15%)
Assumptions are mine, anchored to the benchmarks above. Payers are 70% yearly and 30% monthly (averaging four paid months), about $27 gross or $23 net each. Yearly renewals land in year two.

| Case | Downloads | Trials | Payers | Net revenue |
|---|---|---|---|---|
| Low | 1,500 | 60 (4%) | 22 | about $500 |
| Base | 5,000 | 350 (7%) | 150 | about $3,400 |
| High | 15,000 | 1,500 (10%) | 750 | about $17,000 |

- **Trial conversion assumed:** 30%, 38% and 45%, plus a few direct monthly buyers. Adapty's averages are 10.9% install-to-trial and 25.6% trial-to-paid.
- **Reality check.** Secondary reports of RevenueCat's 2026 data put the median new subscription app near $72 a month after a year, with about 17% reaching $1,000 a month within two years. I couldn't confirm those in the report itself.
- **The 15% is not automatic.** You must enroll in the Small Business Program. https://developer.apple.com/app-store/small-business-program/

## 8. Measurement
- **App Store Connect** gives impressions, downloads, product-page conversion, trial starts, trial-to-paid, retention by plan, and offer-code redemptions.
- **StoreKit 2** on the device handles entitlements. With no SDK, the privacy label can be "Data Not Collected."
- **Paywall views** can't be counted without your own telemetry. Use trial starts divided by downloads as the proxy.
- **Review monthly:** download-to-trial, trial-to-paid, yearly share, month-one cancellations, redemptions per code.

## One-page plan
1. Enroll in the Small Business Program today.
2. Create one subscription group: monthly $4.99, and yearly $29.99 with a 14-day trial. Add lifetime $79.99 as a non-consumable. Turn Family Sharing on.
3. Build the gates: 20 transitions, one set, the Pro features in section 1. Keep all service connections free.
4. Build onboarding in the section 5 order, with the system subscription view and "Continue free".
5. Publish terms and privacy pages and link them in App Store Connect.
6. Run TestFlight with 20–50 DJs. Beta App Review is the first outside read on the Apple Music line.
7. Create offer codes for each club, school and creator, plus a student code.
8. Launch at the start of a semester with two custom product pages and one in-app event.
9. At month three, review the five numbers. At month six, add a win-back offer.
10. Past about 2,000 downloads a month, consider RevenueCat or Superwall for testing.

## Decisions for you
1. Drop the 6-month plan (my recommendation), or keep it as a semester plan.
2. Lifetime at $79.99 at launch, later, or never.
3. Path-finder fully Pro, or a few free uses per month as a taste.
4. Student code: three months free, or 50% off the first year.
5. Whether to accept "no paywall-view counts" in exchange for a clean privacy label.
6. Launch window: spring semester 2027, or earlier.

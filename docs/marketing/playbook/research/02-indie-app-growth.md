# Research brief 02: How indie iOS apps get users (as of 2026-12-01)

Web research by a subagent on 2026-12-01, without access to any Starhop internal docs. Tags: [Apple] = Apple doc/announcement; [Dataset] = large vendor dataset; [Self-rep] = developer's own numbers; [Vendor] = someone selling the service (treat as hype until tested).

## 1. Organic playbooks: named cases

Data-grade or close:
- HabitKit (solo dev Sebastian Röhl, post Dec 31, 2025) [Self-rep]: 2025 = 272k App Store downloads, 6,630 ratings (4.8), $602k revenue, $28k MRR, 25.1k active subs. Drivers: New Year demand + a feature in a YouTube video by "The Studio" (January alone $112k), top-5 US rank for "habit tracker", Starter Story podcast, building in public. RevenueCat write-up (Jan 28, 2026): building in public helped early, not the long-term engine; ranking rise had "no obvious trigger."
- Elite Hoops (Jordan Morgan; RevenueCat Dec 31, 2025): App Store search + seasonality drove most success; "Some paid campaigns were offering little real impact." Deep Dish Swift 2025 talk: split time ~50/50 marketing vs product; email signup on onboarding slide 3-4; paid ads only work for indies at >= $30/day for at least a month.
- Teleprompter Pro (RevenueCat Apr 22, 2026): email list = "the single most important thing I ever did for my career."
- Plinky (RevenueCat Jul 15, 2026): 50%-off sales with 3 emails (announce, remind non-openers, final 24h); last email drives most sales. "Definitely reach out to press, you idiot."
- Flowfy / Alberto Pérez (Tap & Swipe podcast Jun 24, 2026) [Self-rep]: 100k+ downloads, ~$8k/month across two apps, 2-5M TikTok views/month, no paid ads. Slideshows built from app screenshots across several accounts; tests 5-6 formats in 2 weeks per new account; ~15k views = signal to repeat a format. Viral hit rate ~1 in 6 posts in Spain, 1 in 30-35 in the US. (Publisher sells marketing tools.)
- Focus Friend (RevenueCat May 6, 2026): 20k downloads week one, #1 on App Store — but launched to Hank Green's existing audience. Removed ad tracking IDs for privacy, which "ended their ability to run paid user acquisition" (direct precedent for Starhop's privacy stance).
- Cal AI (TechCrunch Mar 16, 2025): claimed 5M downloads in 8 months, $2M+ in one month; TechCrunch "couldn't validate." Funded influencer operation; not a fit for a solo student.
- Söka (Jun 2023, older): ~270 TestFlight testers; 300+ downloads in first 2 days mostly from social; pitched 20 journalists, zero coverage; Product Hunt comments were spam.
- Product Hunt (dev.to Mac dev, year not shown): a spike, "never my biggest traffic source."
- Reddit (Product Hunt forum ~Aug-Sep 2025) [Self-rep]: ~300 downloads in 48h from two story-framed posts in niche subreddits after a 4-week TestFlight.

Hype / vendor-grade:
- UGC creator rates (UGCJobs 2026) [Vendor]: creator-posted videos $25-50 base + view bonuses; slideshow accounts $1-2 per 1,000 views; delivered ad creative $50-800+.
- Slideshow conversion (NexSlide) [Vendor]: "~5 downloads per 1,000 views," own apps only, undated.
- Faceless content farms (Digiday Jun 30, 2025): 1,000+ pieces/day, "phone farms." TikTok rules effective Sep 13, 2025: all commercial content including self-promotion must use the disclosure setting; serious evasion can get all of a person's accounts banned.
- DJ niche sponsorships (SponsorRadar estimates from views, not confirmed deals): DJ.Studio sponsored DJ Cummerbund (375k subs, Jul 2026, ~$620-1.4k), Nick Spinelli (110k, Aug 2025, ~$163-366), EDM Tips (414k, Feb 2025, ~$1.1-2.1k). Digital DJ Tips channel (406k subs, 7.8k avg views) est. $62-140 per sponsored video (Nov 26, 2026). Digital DJ Tips writes news posts on DJ library tools (Lexicon mobile, Oct 30, 2024).

## 2. ASO in 2026
- Ranking [Apple]: text relevance (title, subtitle, keywords, primary category) + user behavior (downloads, ratings, reviews). Keyword field 100 chars, commas no spaces; don't repeat words from name/subtitle/category; plurals count as duplicates. Promotional text doesn't affect ranking. Popular terms highly competitive for new apps. Guideline 2.3.7 bars trademarked terms / popular app names in metadata.
- App Store tags [Apple]: AI-generated from metadata, human-curated; US/en_US only; shown in search results and as tappable entities; you can deselect but not add.
- Screenshot captions: Appfigures (Jun 2025, mod. Nov 2026) says Apple ranks on caption text; AppTweak (Feb 4, 2026) "no conclusive proof"; Apple hasn't confirmed. Unproven but harmless.
- Custom product pages (Oct 29, 2025) [Apple]: up to 70; keywords can be assigned per page so it shows in search for those keywords.
- In-App Events: event cards show in search only to prior downloaders; little acquisition value at launch.
- More search ads [Apple]: extra ad slots lower in search results since Mar 3, 2026 (iOS 26.2+). Apple: "nearly 65 percent" of downloads happen directly after a search.
- Ratings [Apple]: system prompt max 3 times/365 days, ask after a completed action; 5.6.1 disallows custom review prompts; Section 3 bans paid/incentivized/filtered/fake feedback ("filtered" = gating happy users is risky). Stars show only with "enough" ratings per territory (no number given). AI review summaries on iOS 18.4+.
- New apps: Appfigures claims a "7-day boost" [Vendor, unverified].

## 3. Apple's own tools
- Apple Ads (renamed from Search Ads Apr 14, 2025). Basic: pay per install, cap up to $10k/app/month, top of search only, $100 credit for new advertisers. Advanced: pay per tap, own keywords, Today/Search tab/results/product pages; "Maximize Conversions" bidding Feb 25, 2026.
- Costs (AppTweak Aug 19, 2026; US 2025 medians, ~2,800 advertisers): Music $1.14 per tap / $1.92 per install / 61.4% conversion; Utilities $1.23 / $2.25; Entertainment $2.42 / $4.99; Productivity $1.74 / $3.58. Global median $0.92 / $1.80.
- Campaign links [Apple]: pt= (provider, fixed), ct= (campaign, up to 30 chars), mt=. A campaign appears after >= 5 first-time downloads; each metric needs >= 5 in range. 24h attribution window, last link wins. Per campaign: impressions, product page views, downloads, usage, sales, subscriptions. Source types: App Store search, browse, web referrer, app referrer, App Clip, institutional. Usage only from opted-in users. Promo-code downloads show source "Unavailable."
- App Store Connect Analytics overhaul (Mar 25, 2026): 100+ new metrics incl. IAP, subscriptions, offers; cohorts by download date, download source, offer start date; peer benchmarks for download-to-paid and proceeds per download.
- Offer codes (Oct 29, 2025): now for all IAP types incl. non-consumables (lifetime). Old IAP promo codes can't be created after Mar 26, 2026. Up to 1M codes/quarter. Custom named codes with optional cap (up to 25,000); one-time-use codes in batches of 500-25,000. Eligibility: new, existing, lapsed. Pricing: free, pay as you go, pay up front. Sales reports carry the offer's reference name.
- Win-back offers: target lapsed subs by paid duration (1-24 months) and time since lapse; shown in Manage Subscriptions iOS 14.3+, in-app and App Store on iOS 18+ if promoted.
- Featuring nominations: minimum two weeks notice, up to three months ahead. Editors weigh UX, UI, innovation, uniqueness, accessibility, localization, product page incl. ratings. "Whether you're an indie developer or a household name."
- Apple Design Awards 2026: 6 categories, ~36 finalists; long shot, no open submission found.

## 4. Subscription benchmarks
RevenueCat State of Subscription Apps 2026 [Dataset] (115k+ apps, $16B, mostly 2025 data):
- Download-to-paid within 35 days: median 2.0% overall; App Store 2.6% vs Google Play 0.9%. Hard paywall 10.7% vs freemium 2.1% (top quartile 20.0% vs 4.5%). Year-1 retention about equal.
- Download-to-trial within 30 days: Media & Entertainment 4.0%, Utilities 6.5% (Music not broken out).
- Trial-to-paid: App Store median 32.6%, North America 34.2%; M&E spread 11.5-69.5%. By length: <=4 days 25.5%, 5-9 days 37.4%, 17-32 days 42.5%. Day-0 cancellations: 55.4% of 3-day trials, 39.8% of 7-day.
- Prices: monthly most common $10 (median $8); yearly most common $30 (median $34.80).
- Annual share fell 41.4% -> 33.6%. Lifetime on 23.2% of apps (sub + lifetime); 5-18% of paywalls; 4-18% of subscription sales.
- Yearly Y1 retention median 20-40%; low-priced yearly 36% vs high-priced 23%.
- Revenue reality: median monthly revenue one year after launch ~$72 (top 10%: $2,574). 17.3% of new apps reach $1k/month within two years; 4.6% reach $10k. Median realized revenue per payer after Y1 = $23.
Adapty State of In-App Subscriptions 2026 (16k apps, $3B; Mar 13, 2026): top 10% take 94.5% of revenue; 89.4% of trial starts on Day 0; Utilities trial subs bring 85.1% more LTV than direct buyers; weekly plans 55.5% of revenue.

## 5. Measurement without an SDK
- App Store Connect: impressions, product page views, downloads, conversion, proceeds, subscriptions by source and territory; cohorts by download source (Mar 2026).
- Web referrer: reports referring domain (last URL in redirect chain).
- Campaign links: one ct= per channel/post/creator/club; works for links tapped inside apps (TikTok, Reddit, Discord).
- Smart App Banner: pt/ct in affiliate-data reportedly works (forum report; undocumented).
- Apple Ads Basic reports installs natively.
- Offer codes: custom code names appear in sales reports -> a code per creator/club doubles as attribution.
- Limits: usage/retention only from opted-in users; campaigns need >= 5 downloads; no user-level attribution.

## 6. Launch mechanics
- Featuring needs >= 2 weeks notice -> a "launch" update mid-Jan to Feb fits.
- First ratings: system prompt after a success moment; personally ask real users; no incentives, no filtering (Sections 3, 5.6.3).
- Early-adopter discounts via custom offer codes.
- Referrals: allowed in-app (3.2.2(x)) but no manipulation; with no server, referrals must be manual (hand out offer codes).
- Product Hunt: a one-day spike.

## 7. Students
- No Apple-native student pricing for third-party subs; no UNiDAYS/SheerID App Store integration found. Feasible: offer code on annual plan, pay-up-front 1 year at $14.99, new subscribers. One-time-use codes resist leaking better than one shared custom code.
- Campus ambassadors (a16z May 2022, older): one campus lead + 2-3 ambassadors per school; pay models per task, hourly, stipend+bonus, per download. No rigorous 2025-26 ROI data found.

## Implications the researcher drew
1. Don't scale Apple Ads: Music median $1.92/install x 2.1% freemium download-to-paid = ~$91 per payer vs $23 median Y1 revenue per payer. Use the $100 credit as a test only.
2. ASO as a core channel (long-tail terms; no rekordbox/Serato/djay in metadata; captions with search terms; review AI tags).
3. Keyworded custom product pages per angle.
4. Replace "email for student code" with one-time offer codes / per-club codes on the annual plan.
5. Campaign-link table now: one ct per subreddit, Discord, creator, club, outlet.
6. System rating prompt after a real success moment; personal asks; no gating.
7. File a featuring nomination for a launch update >= 2 weeks out.
8. Founder-led short video; test 5-6 formats, repeat what hits ~15k views; TikTok commercial disclosure on. Skip faceless multi-account farms.
9. Small DJ YouTubers (DJ.Studio precedent, ~$160-1.4k/video) with ct link + offer code; pitch Digital DJ Tips, DJ TechTools, Apple-indie press.
10. Email list from the website (a hosted form is a third-party processor -> disclose in privacy policy).
11. Pricing: $29.99/yr matches the most common annual price; $4.99/mo below $8 median (Dec 3: monthly is $7.99 from Dec 5, about at the median); 2-week trial in the better band; freemium converts ~5x worse than hard paywall at 35 days -> watch whether 20 free transitions is too generous; show paywall in onboarding (89% of trial starts on Day 0).
12. Expectations: median new app ~$72/month after a year. iOS 26 is on 86% of iPhones introduced in the last four years (Jun 2026).

## Open questions
Caption indexing; new-app boost; ratings needed before stars show; offer-code download source; real CPT for "dj" keywords; r/DJs and r/Beatmatch self-promo rules (Reddit blocked fetch); UNiDAYS/Student Beans access; ambassador ROI; slideshow view-to-download rates; RevenueCat Music-specific numbers; holiday App Review slowdown.

## Sources (opened)
- https://www.revenuecat.com/state-of-subscription-apps-2026/
- https://www.revenuecat.com/state-of-subscription-apps-2026-utilities/
- https://adapty.io/blog/mobile-app-monetization-2026/ (Mar 13, 2026)
- https://developer.apple.com/app-store/search/
- https://developer.apple.com/help/app-store-connect/manage-app-information/manage-app-tags
- https://developer.apple.com/news/?id=gf6mgrs6 (Oct 29, 2025)
- https://www.iclarified.com/98906/apple-expands-app-store-marketing-tools-with-more-custom-pages-offer-codes (Oct 29, 2025)
- https://appfigures.com/resources/guides/app-store-algorithm-update-2025
- https://www.apptweak.com/en/aso-blog/ai-reshaping-app-store-relevance (Feb 4, 2026)
- https://apptweak.com/en/aso-blog/apple-ads-benchmarks (Aug 19, 2026)
- https://www.macrumors.com/2026/01/23/more-app-store-ads-coming-soon/ (Jan 23, 2026)
- https://ads.apple.com/news
- https://ads.apple.com/app-store/help/apple-ads-basic/0001-compare-apple-ads-solutions
- https://ads.apple.com/app-store/basic
- https://ads.apple.com/app-store/help/attribution/0028-measuring-ad-performance
- https://developer.apple.com/help/app-store-connect-analytics/acquisition/campaign-links/
- https://developer.apple.com/help/app-store-connect-analytics/acquisition/acquisition
- https://developer.apple.com/help/app-store-connect-analytics/engagement/app-usage
- https://9to5mac.com/2026/03/25/apple-announces-major-update-to-analytics-in-app-store-connect/ (Mar 25, 2026)
- https://developer.apple.com/news/?id=hh6v4b55 (Mar 25, 2026)
- https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-subscription-offer-codes
- https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-win-back-offers
- https://developer.apple.com/app-store/ratings-and-reviews/
- https://developer.apple.com/help/app-store-connect/monitor-ratings-and-reviews/ratings-and-reviews-overview
- https://developer.apple.com/app-store/getting-featured/
- https://developer.apple.com/app-store/review/guidelines/ (Oct 16, 2026)
- https://techcrunch.com/?p=2979629 (Mar 16, 2025)
- https://www.swiftjectivec.com/three-key-takeaways-from-my-deep-dish-swift-talk-on-indie-marketing
- https://www.revenuecat.com/blog/growth/jordan-morgan-launched-podcast-2025 (Dec 31, 2025)
- https://www.revenuecat.com/blog/growth/sebastian-rohl-habitkit-launched-podcast-2026.md (Jan 28, 2026)
- https://sebastianroehl.substack.com/p/2025-the-year-that-changed-everything (Dec 31, 2025)
- https://www.revenuecat.com/blog/growth/bria-sullivan-focus-friend-launched-podcast-2026.md (May 6, 2026)
- https://www.revenuecat.com/blog/growth/joe-allen-teleprompter-pro-launched-podcast-2026 (Apr 22, 2026)
- https://www.revenuecat.com/blog/growth/joe-fabisevich-plinky-launched-podcast-2026 (Jul 15, 2026)
- https://roddymunro.substack.com/p/soka-launch-retrospective (Jun 4, 2023)
- https://tap-and-swipe.com/episodes/alberto-tiktok-slideshows (Jun 24, 2026)
- https://digiday.com/media/wtf-is-behind-the-explosion-of-faceless-creators/ (Jun 30, 2025)
- https://www.tiktok.com/safety/en/policies-and-engagement/accounts-features?cgversion=2025H2update
- https://ugcjobs.com/ugc-jobs/apps
- https://nexslide.online/
- https://sponsorradar.com/brands/dj-studio/get-sponsored
- https://sponsorradar.com/channels/digitaldjtips (Nov 26, 2026)
- https://www.digitaldjtips.com/lexicon-music-library-tool-for-djs-now-on-mobile/ (Oct 30, 2024)
- https://dev.to/hiyoyok/product-hunt-launch-for-an-indie-mac-app-what-i-did-and-what-happened-5d6f
- https://www.producthunt.com/p/self-promotion/i-got-300-users-from-two-reddit-posts-here-s-what-worked
- https://future.a16z.com/college-ambassador-program-how-to-for-startups/ (May 18, 2022)
- https://appfigures.com/resources/guides/your-first-1000-users
- https://www.macrumors.com/2026/06/09/ios-26-adoption-stats-wwdc/ (Jun 9, 2026)

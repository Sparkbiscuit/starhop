# Sources

Where the rules and best practices in this kit came from, grouped by topic, with the file that uses each. Apple's own pages come first and win any disagreement. Third-party guides fill in where Apple is silent; treat their numbers as rough. Everything was read on 2026-11-28 unless noted.

Product facts (features, labels, prices, limits) come from the repo, not the web: `docs/spec/product.md`, `docs/spec/monetization.md`, `docs/spec/legal.md`, `docs/spec/bpm-key.md`, `docs/spec/mix-check.md`, `docs/spec/design.md`, `docs/research/platform-facts.md`, `docs/research/naming-final.md`, `docs/research/licensing.md`, the status notes, and the app's own strings (`App/Resources/Localizable.xcstrings`).

## App Store product page

| Source | What it gave us | Used in |
|---|---|---|
| [Apple: Creating your product page](https://developer.apple.com/app-store/product-page/) | What each field does, which fields are searched, screenshot and preview advice, IAP display limits | listing.md, screenshots.md |
| [App Store Connect: required, localizable and editable properties](https://developer.apple.com/help/app-store-connect/reference/app-information/required-localizable-and-editable-properties) | Field limits: name 30, subtitle 30, promotional text 170, description 4,000, keywords 100, What's New 4,000 | listing.md |
| [App Store Connect: app information](https://developer.apple.com/help/app-store-connect/reference/app-information/app-information) | Categories, content rights, copyright | listing.md |
| [App Store Connect: screenshot specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/screenshot-specifications) | iPhone 6.3" class required (1206 x 2622 or 1179 x 2556), iPad 13" (2064 x 2752), Mac 16:10 (2880 x 1800), 1 to 10 per device | screenshots.md |
| [App Store Connect: app preview specifications](https://developer.apple.com/help/app-store-connect/reference/app-information/app-preview-specifications) | 15 to 30 seconds, 886 x 1920 on iPhone, 30 fps, up to 3 | screenshots.md |
| [Apple: App previews](https://developer.apple.com/app-store/app-previews/) | In-app footage only, no hands or device frames, poster frame, disclose IAP, licensed music only | screenshots.md |
| [Apple: Custom product pages](https://developer.apple.com/app-store/custom-product-pages/) and [configuring them](https://developer.apple.com/help/app-store-connect/create-custom-product-pages/configure-multiple-product-page-versions) | Up to 70 pages, what can vary, keyword assignment for search, deep links, the conversion lift Apple reports | screenshots.md, archive/launch-plan.md |
| [Mobile Action: Apple doubles the custom product page limit](https://www.mobileaction.co/blog/apple-doubles-the-custom-product-page-limit/) | Confirms 70 pages and keyword assignment | screenshots.md |
| [Appfigures: the 2025 App Store algorithm update](https://appfigures.com/resources/guides/app-store-algorithm-update-2025) | Screenshot captions now appear to affect search; keep captions short and on topic | screenshots.md |
| [SplitMetrics: App Store screenshots guide](https://splitmetrics.com/blog/app-store-screenshots-aso-guide/) and [AppTweak: optimizing screenshots](https://www.apptweak.com/en/aso-blog/how-to-optimize-your-app-screenshots) | Most visitors never scroll past the first three frames; short benefit headlines | screenshots.md |
| [AppTweak: optimizing the iOS keyword field](https://www.apptweak.com/en/aso-blog/how-to-optimize-your-ios-keyword-field) and [Mobile Action: the iOS keyword field](https://www.mobileaction.co/blog/ios-keywords-field/) | Commas and no spaces, no repeats of the name or subtitle, no plurals, no category names, no trademarks | listing.md |
| [Apple: Marketing resources and identity guidelines](https://developer.apple.com/app-store/marketing/guidelines/) | The App Store badge rules, how to write "iPhone", "iPad" and "Mac", the Smart App Banner | web-copy.md, press kit |

## App Review rules

| Source | What it gave us | Used in |
|---|---|---|
| [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) | 2.3.2 (mark IAP features in the description, screenshots and previews), 2.3.7 (no prices in names, subtitles, screenshots or previews; no other apps' names in metadata), 3.1.2 (subscription terms and the Terms of Use link), 4.5.2(ii) (album art and metadata only in screenshots that show the app working, not in other marketing without the rights-holders' permission), 5.2 (trademarks) | archive/strategy.md, listing.md, screenshots.md, archive/short-videos.md, web-copy.md |
| [Apple's standard EULA](https://www.apple.com/legal/internet-services/itunes/dev/stdeula/) | The fallback Terms of Use link | listing.md |
| [App Store Connect: age ratings](https://developer.apple.com/help/app-store-connect/reference/age-ratings), [Apple news on the new ratings](https://developer.apple.com/news/?id=ks775ehf) and [MacRumors on the change](https://www.macrumors.com/2025/07/25/apple-overhauls-app-store-age-ratings/) | The 4+, 9+, 13+, 16+ and 18+ ratings and the new questions. The 9+ guess for infrequent profanity comes from third-party write-ups, so confirm in App Store Connect | listing.md |
| [App Store Connect: Accessibility Nutrition Labels](https://developer.apple.com/help/app-store-connect/manage-app-accessibility/overview-of-accessibility-nutrition-labels) and [WWDC25 session 224](https://developer.apple.com/videos/play/wwdc2025/224) | The nine features, and claim one only when every common task works with it | listing.md |
| Competitor listings on the App Store (their own advisories and descriptions) | How similar DJ apps rated themselves; see Competitors below | listing.md, archive/strategy.md |

## Subscriptions, offers and codes

| Source | What it gave us | Used in |
|---|---|---|
| [App Store Connect: in-app purchase information](https://developer.apple.com/help/app-store-connect/reference/in-app-purchases-and-subscriptions/in-app-purchase-information) and [auto-renewable subscription information](https://developer.apple.com/help/app-store-connect/reference/auto-renewable-subscription-information) | IAP display name and description limits, review notes, the subscription group display name | listing.md |
| [App Store Connect: set up subscription offer codes](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-subscription-offer-codes) | One-time codes (500 to 25,000 a batch) and custom codes, 10 active offers per subscription, codes work once the app is Ready for Sale and can take up to an hour | archive/launch-plan.md |
| [App Store Connect: offer codes for in-app purchases](https://developer.apple.com/help/app-store-connect/manage-in-app-purchases/create-offer-codes-for-in-app-purchases) | Codes on the lifetime purchase are possible (the tester free-lifetime option) | archive/launch-plan.md |
| [StoreKit: supporting offer codes in your app](https://developer.apple.com/documentation/storekit/supporting-offer-codes-in-your-app) | In-app redemption and the redemption URL | archive/launch-plan.md, web-copy.md |
| [App Store Connect: introductory offers](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-introductory-offers-for-auto-renewable-subscriptions) and [Apple: Auto-renewable subscriptions](https://developer.apple.com/app-store/subscriptions/) | The two-week trial, one introductory offer per person per group, how offers stack | archive/launch-plan.md, listing.md |
| [Apple news: enhancements to help you submit and market your apps](https://developer.apple.com/news/?id=gf6mgrs6) | Reported in search results: promo codes for in-app purchases can't be created after March 26, 2026, so offer codes replace them. Check before relying on it | archive/launch-plan.md |
| [StoreKit: requesting App Store reviews](https://developer.apple.com/documentation/storekit/requesting-app-store-reviews) and [HIG: ratings and reviews](https://developer.apple.com/design/human-interface-guidelines/ratings-and-reviews) | The prompt shows at most three times in 365 days; ask after a success, never mid-task | archive/launch-plan.md |

## Featuring and in-app events

| Source | What it gave us | Used in |
|---|---|---|
| [Apple: Getting featured](https://developer.apple.com/app-store/getting-featured) and [App Store Connect: nominate your app for featuring](https://developer.apple.com/help/app-store-connect/manage-featuring-nominations/nominate-your-app-for-featuring) | Nominate in App Store Connect, at least 2 to 3 weeks ahead and up to 3 months | archive/launch-plan.md |
| [Apple: In-app events](https://developer.apple.com/app-store/in-app-events/) and [App Store Connect: offer in-app events](https://developer.apple.com/help/app-store-connect/offer-in-app-events/offer-in-app-events) | Name 30, short description 50, long description 120; up to 31 days; promoted up to 14 days ahead; the badge types; no price promotions | archive/launch-plan.md |
| [Apple: App Store Connect update](https://developer.apple.com/news/releases?id=10202026a) | Holiday submission timing | archive/launch-plan.md |

## Social and community channels

| Source | What it gave us | Used in |
|---|---|---|
| [Product Hunt: build your product page](https://help.producthunt.com/en/articles/17834537-4-build-your-product-page) and [preparing for launch](https://www.producthunt.com/launch/preparing-for-launch) | Field limits (name 40, tagline 60, description 500), the maker comment, the promo code field, never asking for upvotes | posts.md, archive/launch-plan.md |
| r/DJs rules ([subreddit](https://www.reddit.com/r/DJs/), read through a public mirror because Reddit blocked automated reading) | Self-promotion only in the weekly thread | posts.md |
| r/Beatmatch rules ([subreddit](https://www.reddit.com/r/Beatmatch/), read through a public mirror) | No unsolicited links or promotion | posts.md |
| r/iosapps and r/macapps rules (from search snippets, not the live sidebar) | The developer self-promotion flair, no asking for codes, disclose that you made it | posts.md |
| [Redship: Reddit self-promotion rules for 2026](https://redship.io/blog/reddit-self-promotion-rules-2026) | The 9:1 norm (one post about your own thing for every nine that aren't) and asking moderators first | posts.md, archive/launch-plan.md |
| [Social Media Today: Instagram's new hashtag limits](https://www.socialmediatoday.com/news/instagrams-implementing-new-limits-on-hashtag-use/808309/) and [Business Today on the five-hashtag cap](https://www.businesstoday.in/technology/news/story/no-more-hashtag-stuffing-instagram-limits-hashtag-usage-to-just-5-per-reel-and-post-507444-2025-12-19) | Five hashtags a post at most on Instagram | archive/short-videos.md, posts.md |
| [Opus Clip: what viral TikToks do in the first 3 seconds](https://www.opus.pro/blog/viral-tiktoks-first-3-seconds-2026) and [TikTok hooks that go viral](https://www.opus.pro/blog/tiktok-hooks-that-go-viral-2026) | Motion and on-screen text in the first second, no intros, captions for muted viewing | archive/short-videos.md |
| [FTC: Disclosures 101 for social media influencers](https://www.ftc.gov/business-guidance/resources/disclosures-101-social-media-influencers) (a standing reference, not re-read tonight) | Creators who get a free year label the post as a gift or an ad | creators-email.md, archive/launch-plan.md |

## Paid acquisition

| Source | What it gave us | Used in |
|---|---|---|
| [Adapty: Apple Ads guide](https://adapty.io/blog/apple-search-ads/) and [MBADV: how much Apple Ads cost](https://www.mbadv.agency/apple-ads/how-much-do-apple-ads-cost) | No minimum spend; roughly $1 to $2 a tap in small categories; start with exact-match keywords | archive/launch-plan.md |
| [AppTweak: Apple Ads guide](https://www.apptweak.com/en/aso-blog/guide-to-apple-search-ads) | Campaign structure for a tiny budget | archive/launch-plan.md |

## Trademarks and names

| Source | What it gave us | Used in |
|---|---|---|
| [Trademarkdir: Mixed In Key LLC](https://trademarkdir.com/owner/mixed-in-key-llc) and [Justia: Mixed In Key LLC marks](https://trademarks.justia.com/owners/mixed-in-key-llc-1352393) | Mixed In Key reportedly holds marks on CAMELOT WHEEL and related terms. Third-party listings, not checked at the USPTO; hence the "camelot" keyword warning and the fallback | listing.md, archive/strategy.md |
| `docs/spec/legal.md` | Third-party names only as "Import from djay" style lines, with a non-affiliation line, never in the name, subtitle or keywords | every file |

## Competitors (their own App Store listings, via the iTunes Search API)

| App | Listing |
|---|---|
| Mixgraph: DJ Set Planner | [id6762545406](https://apps.apple.com/us/app/mixgraph-dj-set-planner/id6762545406) |
| KeyMatch: Harmonic DJ Sets | [id6754589333](https://apps.apple.com/us/app/keymatch-harmonic-dj-sets/id6754589333) |
| CUE: DJ MAP | [id6759575893](https://apps.apple.com/us/app/cue-dj-map/id6759575893) |
| DJ Transitions | [id6802288136](https://apps.apple.com/us/app/dj-transitions/id6802288136) |
| Transition Finder | [id6504779282](https://apps.apple.com/us/app/transition-finder-learn-dj/id6504779282) |
| Camelot Wheel Explorer | [id6759480775](https://apps.apple.com/us/app/camelot-wheel-explorer/id6759480775) |

These are for our own positioning only (archive/strategy.md). None of them is named in anything public.

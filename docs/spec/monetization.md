# Monetization

The research is in `docs/research/monetization.md` and `platform-facts.md` sections 1 to 3. This is the spec.

## Products (App Store Connect; Nick creates them, Claude drafts the details)

| Product | ID | Price | Notes |
|---|---|---|---|
| Subscription group, reference name "Starhop Pro" | assigned by App Store Connect when Nick creates it (the `.storekit` file's ID until then) | | `SubscriptionStoreView(groupID:)` takes that assigned ID |
| Monthly | `com.christoforakis.starhop.pro.monthly` | $7.99 from Dec 5, 2026 ($4.99 before) | No trial |
| Yearly | `com.christoforakis.starhop.pro.yearly` | $29.99 | Introductory offer: 2 weeks free, new subscribers |
| Lifetime (non-consumable) | `com.christoforakis.starhop.pro.lifetime` | $79.99 | |

- **Family Sharing** is on for all three. Apple: once on, it can't be turned off.
- **Prices:** Apple equalizes from the US price; hand-check Germany and the UK.
- **No 6-month plan** (decided 2026-11-15).

## Entitlement

- **Pro** = an active or grace-period subscription in the group, or the lifetime purchase, read from `Transaction.currentEntitlements` and kept current with `Transaction.updates`. StoreKit caches, so it works offline.
- **Family-shared transactions** count.
- **A lifetime buyer who still has a subscription:**
  - iOS: show `manageSubscriptionsSheet`.
  - macOS 26: link to the App Store subscriptions page (the sheet arrives in 27.3).

## Gating

The table is in spec/product.md. Free is 20 transitions and one set or chain. Pro adds:
- unlimited transitions, sets and chains
- paths to a request
- the set flow chart beyond the one set
- booth mode
- exports (set sheet, CSV, M3U8, rekordbox)
- iCloud sync

**Always free:**
- every Apple Music feature (App Review 4.5.2: no payment for, or indirect monetizing of, access to Apple Music)
- BPM/key and corrections
- the mix check and the map tree
- the JSON backup and export

Paywall copy never mentions Apple Music, SoundCloud or Spotify.

- **Over the limit:** everything stays visible, playable, editable and deletable, but nothing new can be added. Pro lapses the same way: data is never locked, sync pauses, and export works.

## The plans screen

- **Built with** `SubscriptionStoreView` for the group:
  - marketing content on top
  - the yearly plan pre-selected
  - `.storeButton(.visible, for: .restorePurchases)` and `.storeButton(.visible, for: .redeemCode)`
  - policy links (from App Store Connect, or `subscriptionStorePolicyDestination`)
- **Lifetime** is a `ProductView` or a custom button with `product.purchase()` beside it; the view takes one group only.
- **3.1.2 checklist:**
  - plan names, durations and what's included
  - the full renewal price, localized, with **the billed amount as the most prominent price** ("$29.99 a year"; any per-month figure smaller)
  - the trial length and the price after it
  - Restore visible
  - Terms of Use and Privacy Policy links in the app and in the store listing
  - a clear close button
  - no trial toggles
- **When it appears:**
  1. At the end of onboarding, after the map appears, with "Continue free".
  2. In context: the 21st transition, a second set, paths, booth mode, export, turning on sync.
  3. After a big import, it leads with "Keep all N transitions".
- **Copy** is DRAFT until Nick approves (spec/design.md).

## Offers

**Student offer** (decided 2026-11-15; Nick picked this over a one-month trial for everyone). Nick had asked for "1 month free plus 50% off the first year", which one code can't do:
- A custom offer code on yearly, **pay up front $14.99 for one year**, with "stacks with the introductory offer" set to Yes.
- Students get two weeks free, then $14.99 for their first year, then $29.99.
- Pitch: "Two weeks free, then $14.99 for your first year."
- **Live since 2026-12-01** (the lead, Nick's yes on the public code): offer "Student" on Pro Yearly, pay up front for the first year at $14.99 (equalized, about half the yearly price in every storefront), stacking with the introductory offer, for new and expired subscribers. Custom code `STUDENT`, 25,000 redemptions, no end date. Redeem link: `https://apps.apple.com/redeem?ctx=offercodes&id=6835251078&code=STUDENT`.

**The friend gift** (Nick's yes, 2026-12-01; marketing's ask): offer "DJ friend gift" on Pro Monthly, free for the first 2 weeks, then the Monthly price ($7.99 from Dec 5, 2026; $4.99 before), for new and expired subscribers (Monthly has no introductory offer; Yearly's new subscribers already get two weeks free). Custom code `DJFRIEND`, 25,000 redemptions, no end date. Redeem link: `https://apps.apple.com/redeem?ctx=offercodes&id=6835251078&code=DJFRIEND`. In 1.1 the app offers it as a share ("Give a Friend Two Weeks of Pro"), so a send has a reason to install.

**Clubs, schools and creators:** custom codes (for example `CLUBNAME`), up to 25,000 redemptions per batch. Redemptions are counted per code, which shows where people came from without tracking.

**Other offers:**
- Codes can't be redeemed until the app is on the App Store (sandbox codes for testing).
- Codes can also discount lifetime.
- **Win-back offer** around month six, once there are lapsed subscribers.

**Redeeming in the app:** `offerCodeRedemption(isPresented:)` on OS 26, and the version with `options:` on OS 27 (`#available`), plus the redeem button inside the store view.

## Measurement

No third-party SDK at launch. App Store Connect shows:
- impressions, downloads, conversion
- trial starts, trial-to-paid
- retention by plan
- redemptions per code

**Review monthly:**
- download to trial
- trial to paid
- the yearly share
- first-month cancellations
- redemptions per code

Consider RevenueCat or Superwall only past about 2,000 downloads a month.

**Expectations, year one, after Apple's 15%:**

| Case | Downloads | Net |
|---|---|---|
| Low | 1,500 | about $500 |
| Base | 5,000 | about $3,400 |
| High | 15,000 | about $17,000 |

## Growth

- **App Store:** the name "Starhop: DJ Transition Map", and the subtitle "Plan sets from mixes that work" or "Song-to-song mix planner" (Nick picks; research/naming-final.md). Keep competitor and DJ-app brand names out of the metadata. Two custom product pages: transitions, and harmonic mixing.
- **Short videos** of the path from a song to a request, which is the most demoable thing.
- **The web version** with an App Store banner.
- **College DJ clubs, through codes.**
- **Reddit and Discord,** after asking the moderators.
- **Launch:** external TestFlight with about ten DJs first, then launch at the start of a semester.

<!-- Research report, 2026-11-15. Apple platform facts (offer codes, StoreKit, ShazamKit, MusicKit, CloudKit, privacy, iTunesLibrary, bookmarks). Kept verbatim; dated facts may change. -->

I checked all nine items against Apple's own docs and help pages, read live today (Nov 15, 2026). No files edited. Anything I couldn't confirm is marked **(unconfirmed)**.

## 1. Offer codes
- **Offer types:** Free, Pay as you go, or Pay up front. The offer-code help page doesn't list durations. The App Store Connect API duration list matches the intro-offer table:
  - Free: 3 days to 1 year.
  - Pay up front: 1, 2, 3 or 6 months, or 1 year.
  - Pay as you go: 1–12 months on the monthly plan; on the yearly plan, one 1-year period only.
- **Eligibility:** new, existing and expired subscribers, pick one or more. Existing subscribers can only redeem codes at the same level or an upgrade, and per the StoreKit doc the offer applies at their next renewal.
- **Stacking with the trial:** this is now a setting on each offer. "Yes" means eligible customers get the introductory offer first, then renew into the code's offer. "No" means the code replaces the trial, and they stay eligible for the trial later.
- **Limits:**
  - One redemption per customer per offer.
  - Up to 1 million codes per app per quarter.
  - Up to 10 active offers per subscription.
  - Offers can't be edited after creation.
  - Customers can only redeem once the app is on the App Store; test before launch with sandbox codes.
- **Two kinds of code:**
  - **One-time codes:** 500–25,000 per batch, expire within 6 months, redeemable by link, in the App Store "Redeem" page, or in the app.
  - **Custom codes** (e.g. a club name): up to 64 characters, up to 25,000 redemptions per batch, optional expiry (6 months at most, or none). Redeemable by link or in the app only, so Starhop needs an in-app redeem button.
- **In-app redemption:**
  - SwiftUI `offerCodeRedemption(isPresented:onCompletion:)` works on iOS 16+ and macOS 15+, so it covers OS 26.
  - Its replacement, `offerCodeRedemption(options:isPresented:onCompletion:)`, returns a verified transaction but needs OS 27. Use `#available` to pick.
  - Inside `SubscriptionStoreView`, `.storeButton(.visible, for: .redeemCode)` adds the button (iOS 17, macOS 15).
  - Offer codes now also work on non-consumables, so a discounted lifetime code is possible.
- **Student offer:** "1 month free plus 50% off the first year" can't be one code, because a code has one type and one duration. The only stacking is with the intro offer, which is the 14-day trial on yearly. Options:
  - **A (recommend):** a custom code on yearly, Pay up front $14.99 for 1 year, stacking "Yes". Students get 14 days free, then $14.99 for year one, then $29.99. One code, keeps the attribution, doesn't touch the global trial. Pitch it as "Two weeks free, then $14.99 for your first year."
  - **B:** A, plus changing everyone's trial to 1 month. That matches the ask exactly but changes the trial for all users.
  - **C:** Free 1 month on yearly, then full price.
  - **D:** monthly plan, Pay as you go $2.49 × 12. That's 50% off billed monthly, with no free period.
  - I haven't tested what a customer who's no longer trial-eligible sees with "Yes"; presumably the code offer starts at once **(unconfirmed)**.
- Sources: https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-subscription-offer-codes, https://developer.apple.com/documentation/storekit/supporting-offer-codes-in-your-app, https://developer.apple.com/app-store/subscriptions/, https://developer.apple.com/videos/play/wwdc2026/210/

## 2. Intro offers, lifetime, Family Sharing
- **The 14-day trial:** "2 weeks" is a valid free-trial length. Each person gets one introductory offer per subscription group, so putting it on yearly only is fine. `Product.SubscriptionInfo.isEligibleForIntroOffer(for: groupID)` checks eligibility by group.
- **Lifetime plus subscription:** `Transaction.currentEntitlements` emits every non-consumable plus the latest subscribed or grace-period subscription. Grant Pro if either is present; Family-shared transactions show `ownershipType == .familyShared`.
- **Lifetime buyers with a live subscription:** buying lifetime doesn't cancel the subscription.
  - On iOS, offer `manageSubscriptionsSheet`.
  - On macOS that sheet only exists from 27.3 beta, so on macOS 26 link out to the App Store's subscriptions page **(URL from memory)**.
- **Family Sharing:**
  - It's turned on per product, so monthly, yearly and lifetime each need it.
  - Shares with up to five family members.
  - Confirmed verbatim: "once you turn on Family Sharing… you can't turn it off."
  - New: multiseat purchases are on by default, and with them only the group purchaser can share. Fine for consumers.
- Sources: https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-introductory-offers-for-auto-renewable-subscriptions, https://developer.apple.com/help/app-store-connect/configure-in-app-purchase-settings/turn-on-family-sharing-for-in-app-purchases, https://developer.apple.com/documentation/storekit/transaction/currententitlements

## 3. SubscriptionStoreView (iOS 17 / macOS 14 and later)
- **What you can customize:**
  - Marketing content above the options.
  - Control styles: automatic, buttons, picker, prominentPicker, pagedPicker, pagedProminentPicker, compactPicker.
  - Background and per-option icons.
  - Which plans show (`visibleRelationships`).
- **The limit:** one subscription group only. Apple renders the prices, purchase button and legal text.
- **Lifetime:** can't go inside the view. Put a `ProductView(id:)` or your own button with `product.purchase()` beside it, or in the marketing content **(layout untested)**.
- **Restore:** `.storeButton(.visible, for: .restorePurchases)`. Restore re-syncs every transaction, so it covers lifetime too.
- **Policy links:** shown automatically from App Store Connect; override with `subscriptionStorePolicyDestination(url:for:)`.
- **New since 26.4:** `preferredSubscriptionPricingTerms` merchandises iOS 26.5's "monthly with 12-month commitment" billing. It's optional.
- **3.1.2 sign-up screen requirements:**
  - Plan name, duration and what's included.
  - Full renewal price, clear and localized.
  - Restore or sign-in.
  - Terms of Use and Privacy Policy links in both the app and the store metadata.
  - For trials, the trial length and the price after it.
  - The billed amount must be the most prominent price. **This affects the plan:** "$29.99/year" leads, and any per-month figure must be smaller.
- Sources: https://developer.apple.com/documentation/storekit/subscriptionstoreview, https://developer.apple.com/documentation/storekit/storebuttonkind, https://developer.apple.com/app-store/review/guidelines/#subscriptions

## 4. ShazamKit
- **Setup:** tick ShazamKit under App Services on the App ID. It's a service, not an entitlement.
- **Matching:** `SHManagedSession` records and matches by itself, on iOS 17, iPadOS 17 and macOS 14 and later.
- **Microphone:** add `NSMicrophoneUsageDescription`. The sandboxed Mac app also needs `com.apple.security.device.microphone`.
- **What a match returns:** `SHMatchedMediaItem` has `isrc`, `appleMusicID`, `appleMusicURL`, `songs` (MusicKit `Song`), `shazamID`, `frequencySkew`, and `confidence` (0–1, iOS 18.4 / macOS 15.4). All are optional, so expect gaps.
- **Terms, license agreement §3.3.6(E):**
  - Any song shown that's on Apple Music must link to it there.
  - Don't copy, publish or publicly display results beyond what's permitted.
  - Don't use the data to build a recognition service, or for licensing audits.
  - The Shazam logo is optional; if used, it must be Apple's artwork with an Apple Music link.
  - So feed public-database contributions with the ISRC from the user-confirmed catalog song, not the raw match.
- **Design guidance:** stop recording as soon as you have a match.
- **Cost:** no published fees or rate limits **(none found)**.
- **Accuracy for DJs:** Apple says no match returns "if the frequency skew is too large", and doesn't give the threshold. Pitched playback, key-lock stretching, blends and private edits will often miss or match the original. Capture A and B outside the overlap and keep the "heard, untested" label.
- Sources: https://developer.apple.com/help/account/configure-app-services/shazamkit/, https://developer.apple.com/documentation/shazamkit/shmanagedsession, https://developer.apple.com/documentation/shazamkit/shmatchedmediaitem/frequencyskew, https://developer.apple.com/support/terms/apple-developer-program-license-agreement/, https://marketing.services.apple/apple-music-identity-guidelines

## 5. MusicKit on iOS 26 and macOS 26
- **Works on both:** `MusicCatalogSearchRequest`, `Song.previewAssets` (`url` and `hlsURL`), and `MusicDataRequest(urlRequest:)`.
- **Library reads:** `MusicLibraryRequest` works on iOS 16 and macOS 14, so it does work on Mac. That corrects architecture.md.
- **Playback:** `ApplicationMusicPlayer` works on macOS 14+. `SystemMusicPlayer` doesn't exist on macOS.
- **Gap:** `MusicLibrary.shared.createPlaylist`, `add(_:to:)` and `edit` are iOS, iPadOS, tvOS, visionOS and watchOS only. They're missing on macOS and Mac Catalyst, and `edit` only works on playlists your app created.
- **Mac workaround:** the web API's create-playlist and add-tracks calls exist and need a user token. Whether `MusicDataRequest` passes those POSTs on macOS 26 is **(unconfirmed)**; one forum report got a 403. Spike it.
- **Setup and sign-in:**
  - The MusicKit App Service on the App ID generates the developer token automatically.
  - `NSAppleMusicUsageDescription` is required; without it the app is terminated. On Mac this applies when building with the macOS 15 SDK or later.
  - Ask with `MusicAuthorization.request()`.
  - Full songs need `MusicSubscription.canPlayCatalogContent`.
  - Whether catalog search works before the user grants access is **(unconfirmed)**.
- Sources: https://developer.apple.com/documentation/musickit/musiclibrary, https://developer.apple.com/documentation/musickit/musiclibraryrequest, https://developer.apple.com/documentation/applemusicapi/create-a-new-library-playlist

## 6. CloudKit
- **CKSyncEngine:**
  - iOS 17 / macOS 14.
  - Set up with `Configuration(database:stateSerialization:delegate:)`.
  - Delegate methods: `handleEvent(_:syncEngine:)` (save `stateUpdate`, handle `accountChange` and sent or fetched changes) and `nextRecordZoneChangeBatch`.
  - Queue local changes with `state.add(pendingRecordZoneChanges:)`; force a sync with `fetchChanges` / `sendChanges`.
  - Needs the CloudKit and Remote notifications capabilities.
  - Apple: "Don't use CKSyncEngine to sync your app's public database." Public contributions need plain `CKDatabase` operations.
- **Quota and pricing:** Apple's page now says only "up to 1PB of storage for your app's public data". Public data counts against the app's quota, private data against the user's iCloud. The old per-user scaling formula and overage prices are no longer published **(unconfirmed)**.
- **Rate limits:** none published. Handle `requestRateLimited` and wait the `CKErrorRetryAfterKey` seconds.
- **Anonymous use:** anyone can read the public database without an iCloud account, but saving requires signing in. Records default to world-readable and creator-writable, and carry `creatorUserRecordID`, the user's CloudKit ID. Apple's text doesn't say whether that ID is per-container **(I believe it is; unconfirmed)**.
- **Production schema:** "you can't delete record types or fields that are already in production." Deploys merge additive changes only. That TestFlight builds use Production is **(from memory)**.
- Sources: https://developer.apple.com/documentation/cloudkit/cksyncengine-5sie5, https://developer.apple.com/icloud/cloudkit/, https://developer.apple.com/documentation/cloudkit/ckdatabase/scope/public, https://developer.apple.com/documentation/cloudkit/deploying-an-icloud-container-s-schema

## 7. Privacy
- **Required-reason APIs:** Apple's rule covers iOS, iPadOS, tvOS, visionOS and watchOS, not macOS. Ship one manifest anyway. Likely entries:
  - UserDefaults: `CA92.1` (add `1C8F.1` if you use an App Group).
  - File timestamps: `C617.1` for the app or CloudKit container, `3B52.1` for user-picked files and folders, `DDA9.1` if you show file dates.
  - Boot time: `35F9.1` if tap tempo uses `systemUptime` or `mach_absolute_time`.
  - Disk space: only if you check free space.
- **GRDB:** its bundled manifest declares no required-reason APIs. System SQLite is part of the OS (my inference).
- **Privacy label:** "Collect" means you can access the data off the device.
  - Private iCloud data you can't read is arguably not collected (inference).
  - Public-database contributions are visible to you in the CloudKit Console, so they are collected.
  - The records keep a creator ID you can't strip, and Apple requires stripping user IDs for "not linked".
  - The conservative label: **Data Linked to You: Other User Content + User ID, App Functionality, no tracking.**
  - "Data Not Collected", as monetization.md assumed, only holds if contributions are cut.
- Sources: https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api, https://developer.apple.com/app-store/app-privacy-details/

## 8. iTunesLibrary on macOS 26
- **Status:** not deprecated. Only `musicFolderLocation` and the export features are deprecated.
- **Requirements:**
  - The sandbox needs `com.apple.security.assets.music.read-only`.
  - `NSAppleMusicUsageDescription` and a permission prompt.
  - The app must be code-signed.
  - Access is read-only.
- **Fields:** title, artist, album, genre, `beatsPerMinute`, `location` with `locationType`, `isCloud`, `isDRMProtected`, play count and last played, rating, comments. There's no key or ISRC field.
- **Playlists:** `allPlaylists`, with `parentID` for folders.
- **Reading the files:** call `startAccessingSecurityScopedResource()` on `location`. Cloud-only items have no file.
- Sources: https://developer.apple.com/documentation/ituneslibrary/itlibrary, https://developer.apple.com/documentation/ituneslibrary/itlibmediaitem/location

## 9. Security-scoped bookmarks
- **Mac:**
  - `fileImporter` returns URLs the system has already opened for you. A picked folder grants recursive access.
  - To keep access, save bookmark data with `.withSecurityScope` (plus `.securityScopeAllowOnlyReadAccess`).
  - On later launches, resolve the bookmark, call start/stop around use, and re-create it if stale.
  - Needs the `files.user-selected.read-only` entitlement.
- **iOS:** call start before using or bookmarking. Apple's sample saves a `.minimalBookmark`. Bookmarks survive relaunches but are per-device, so don't sync them.
- **Another app's folder:**
  - The Music-folder entitlement from item 8 already lets the app read anything in `~/Music`, including `~/Music/djay`, without a picker.
  - Since macOS 14, entering another app's sandbox container (`~/Library/Containers`) triggers a consent prompt.
  - djay's library format isn't documented **(unconfirmed)**.
  - On iOS, another app's folder is pickable only if that app exposes it in Files **(unconfirmed for djay)**.
- Sources: https://developer.apple.com/documentation/security/accessing-files-from-the-macos-app-sandbox, https://developer.apple.com/documentation/uikit/providing-access-to-directories

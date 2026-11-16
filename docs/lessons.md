date | what happened, with the numbers | the rule that follows | who it binds | enforced by: words / checklist (where) / script (which) / hook / test (which)

# Lessons

One row per lesson, in the format on line one. Anyone appends to Inbox (at most three lines per job). The session that runs the day moves up to three Inbox lines to Live with their rung, retires one, and drops the rest with a reason. A lesson broken twice moves up a rung.

## Live

2026-11-15 | The developer portal's screenshots lagged the DOM by a frame or two three times while filling the App ID form; the values were right each time | Check a form field's value with javascript_tool before trusting a screenshot of it, and before pressing Register or Create | sessions using the browser pane | words (here)

## Inbox

2026-11-15 | A bogus audio-ssl.itunes.apple.com preview path returns HTTP 400, not 403 or 404 (seed-enrich) | Retry a preview on any non-200, as web/tools/analyzer-eval/fetch.ts does | anyone fetching previews | words
2026-11-15 | The seed is written as JSON.stringify(b, null, 1) plus a newline (make-seed.mjs), not the web backup's compact JSON (seed-enrich) | Match the file's own layout when rewriting a seed, so diffs stay readable | tools that write bundles | words
2026-11-15 | Node 26 imports web/src/lib/state.ts directly; db.ts only touches IndexedDB when called (seed-enrich) | Reuse web constants (DEFAULT_SETTINGS) in tools rather than copying them | web tools | words
2026-11-15 | Core review: the longest-chain search recursed per song and crashed at a few hundred songs; the notes parser took 16s on a long file (0.1s after) (core port) | Walk graphs with an explicit stack, and time parsers on a file 10x Nick's | anyone porting graph or parser code | words
2026-11-15 | Store review: synthesized Codable skipped a type's validating init, so bad values got in (store port) | When a type validates in init, write init(from:) by hand and test a bad value | model types | words
2026-11-15 | Any xcodebuild without -derivedDataPath, even -list, wrote into ~/Library/Developer (store port) | Pass -derivedDataPath <checkout>/build/DerivedData on every xcodebuild call | every session | words (workflow rules)
2026-11-16 | The Mac screen was locked for both gate shoots; screencapture failed by rect and by window id, 20 of 20 routes (screens) | Check CGSSessionScreenIsLocked before a Mac shoot; the in-app cacheDisplay snapshot leaves out glass, so it can't pass a design gate | anyone shooting the Mac | words
2026-11-16 | xcodebuild clean for macOS into a shared -derivedDataPath deleted the iOS simulator app too (screens) | Build iOS after any Mac clean, or don't clean | anyone building both platforms | words (workflow rules)
2026-11-16 | The map's ScrollView dropped a scrollTo sent as it appeared (reported y=0 when sent 242) (screens) | Re-send a scroll position until onScrollGeometryChange confirms it | map code | words
2026-11-16 | On iPad, ⌘O and ⌘F did nothing: UIKit's MenuBuilder rejected SwiftUI's commands as duplicates of its own File > Open and Edit > Find, and no CommandGroupPlacement reaches those groups (last polish) | For a shortcut UIKit already owns on iPad, swap the group in a UIApplicationDelegateAdaptor's buildMenu(with:), and watch `simctl spawn <udid> log stream` for MenuBuilder conflicts | Shell and keyboard code | test (KeyboardTests)
2026-11-16 | Card rails with .transaction { $0.animation = nil } jumped to the landing spot while the card flew, crossing titles mid-hop (last polish) | Draw a decoration on the view that moves, as a Shape its size, and turn off only its opacity's animation | map code | words
2026-11-16 | A picker title faded to opacity 0 but left in the tree failed the accessibility audit as clipped text (last polish) | Remove a view once it has faded out, not just hide it | anyone animating views out | test (AuditTests)
2026-11-16 | Show on Map froze the app (TestFlight build 40, Wayside): with a preview loaded the map's bottom inset changed (iPhone, tab bar minimized: 139 to 83; iPad, the player's capsule: 20 to 88) while the scroll view still owed a scrollTo, and viewportChanged sent another inside that update; the scroll view then wrote the two ScrollPosition seeds back in turn, hundreds of times a second inside one update, at 100% CPU and about 1.4MB/s (freeze hunt) | Don't send a ScrollPosition from inside the update that changes its scroll view's insets or brings it on screen, and don't send one while an earlier one is unanswered; move it to a main-queue turn | map code | test (ShowOnMapTests)
2026-11-16 | Off screen, a withAnimation completion runs at once, inside the update: the jump's 40ms lead ran `jump` there, and the ghost's fade ended before `open`, which then left the new tree at opacity 0 (freeze hunt) | A completion is not a deferral, and a view that can be off screen mustn't be what moves a model's state machine on | map code | test (ShowOnMapTests)
2026-11-16 | The freeze needed MapModel.position to store every write-back: the scroll view's answers to two requests for one point flipped it between seeds, and each flip redrew the canvas and asked again (freeze fix) | A model behind .scrollPosition keeps only the user's write-backs (isPositionedByUser) and sends through one ledger that never asks twice for a point it's owed (MapScrollRequests) | map code | test (ShowOnMapTests, MapScrollRequestsTests)
2026-11-16 | HANDOFF.md was edited during build 40's 15-minute archive; upload-testflight.sh then looked for the package in a -dirty folder and uploaded nothing (release) | Don't edit or commit in the checkout while a release runs. A run now decides its folder once and stops with a clear message if HEAD or a file changes | anyone running Tools/release | test (test_release_flow.py, 59 tests)

## Archive

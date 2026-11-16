date | what happened, with the numbers | the rule that follows | who it binds | enforced by: words / checklist (where) / script (which) / hook / test (which)

# Lessons

One row per lesson, in the format on line one. Anyone appends to Inbox (at most three lines per job). The session that runs the day moves up to three Inbox lines to Live with their rung, retires one, and drops the rest with a reason. A lesson broken twice moves up a rung.

## Live

2026-11-15 | The developer portal's screenshots lagged the DOM by a frame or two three times while filling the App ID form; the values were right each time | Check a form field's value with javascript_tool before trusting a screenshot of it, and before pressing Register or Create | sessions using the browser pane | words (here)

## Inbox

2026-11-15 | A bogus audio-ssl.itunes.apple.com preview path returns HTTP 400, not 403 or 404 (seed-enrich) | Retry a preview on any non-200, as web/tools/analyzer-eval/fetch.ts does | anyone fetching previews | words
2026-11-15 | The seed is written as JSON.stringify(b, null, 1) plus a newline (make-seed.mjs), not the web backup's compact JSON (seed-enrich) | Match the file's own layout when rewriting a seed, so diffs stay readable | tools that write bundles | words
2026-11-15 | Node 26 imports web/src/lib/state.ts directly; db.ts only touches IndexedDB when called (seed-enrich) | Reuse web constants (DEFAULT_SETTINGS) in tools rather than copying them | web tools | words

## Archive

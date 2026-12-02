# Codex brief 01: a "Will these mix?" checker on the Starhop site

Written 2026-12-02 by the Starhop marketing lead (a Claude Code session). Nick asked for a hard marketing push with Codex sessions helping. This is a self-contained code job.

## The goal

A free page at christoforakis.com/starhop/mix/ where a DJ picks two songs' keys and BPMs and gets the same key and tempo verdict Starhop's Try Next gives, in plain words, with the App Store badge under it. People search for harmonic mixing and key wheel help constantly; a page that answers the question well can rank on Google for years and send DJs to the app.

## What to build

- **Inputs:** song A and song B, each a key (the 24 keys on the wheel, written like the app does: 8A, 8B and so on, with the musical name beside it, e.g. "8A, A minor") and a BPM. Picking a key should work by tapping the wheel or from a list; BPM is a number field.
- **Output:** the verdict for playing B after A, from key and tempo only: the key relation in words ("One step around the wheel: a classic move", "Same number, other letter: minor to major"), the tempo change as a percent and what it means ("2.1%: smooth", "11%: needs a pitch ride"), half and double time when they fit better, and one overall line. Use the app's own thresholds and wording where they exist.
- **The wheel:** draw the 24 keys as a wheel that lights song A and where B sits relative to it. Look at site/styles.css, site/index.html, site/starmap.js and site/img/ for Starhop's look (the night sky, its stars and colours). No four-pointed sparkles or lens flares, no symmetric gold emblems.
- **Under the result:** one line, "Starhop checks every pair in your library this way, and remembers the ones that worked.", and the badge site/img/app-store-badge.svg linking to `https://apps.apple.com/app/apple-store/id6835251078?pt=129157358&ct=web-mix&mt=8`.
- **Page basics:** a title and description written for search ("Will these two songs mix? A free key and BPM checker for DJs"), Open Graph tags (reuse site/og.png unless the art director makes one), the smart app banner meta the landing page already uses, and a canonical URL.

## Where the logic is (the source of truth)

- docs/spec/mix-check.md (Factors: Tempo, Key).
- Packages/StarhopCore/Sources/StarhopCore/MixCheck/MixCheckFactors.swift: `tempoScore`, `tempo` (x1, x2 and x1/2; half and double time score 0.9), `pitchRideLimit`, `baseKeyScore` and the key relation kinds (same, up1, down1, relative, boost2, diagonal, lift7, drop2, drop7, clash).
- MixCheck.swift and MixCheckResult.swift for how relations are found and how verdicts and reasons are worded.
- Packages/StarhopCore/Tests/StarhopCoreTests/MixCheck/: cases to port as tests.

Port key and tempo only. Energy, the user's graph, genre and vocals need a library, so leave them out and say so on the page in one plain line.

## Constraints

- Plain HTML, CSS and JavaScript in site/mix/ (index.html plus a script and a stylesheet if you need them). No frameworks, no build step, no outside requests of any kind: site/deploy.sh refuses to publish if it finds outside URLs, fonts or scripts. Use the fonts in site/fonts/.
- No analytics, cookies or storage beyond remembering the last pair in localStorage if you want.
- Phone first. Keyboard and VoiceOver work (labels on every control, the result announced), and it respects prefers-reduced-motion.
- Words: short and plain, Nick's voice (a college DJ, not a brand). No em or en dashes, no "AI", "algorithm", "revolutionary" or "game-changer". Keep the word "Camelot" out of headings and the title (it's Mixed In Key's trademark); "the key wheel" is fine.
- Tests: a node script (site/mix/test.mjs, run with `node site/mix/test.mjs`) that checks the JavaScript against cases ported from the Swift tests: the same key relation and the same scores for the same inputs.
- Add site/mix/test.mjs to deploy.sh's rsync excludes the same way encode-test.mjs is excluded. Change nothing else outside site/mix/.

## How to work

- Work in your own git worktree on a new branch: `git worktree add ../starhop-mix -b marketing/mix-checker main`. Never work in the main checkout (~/Desktop/Starhop): the release session uploads builds from it.
- Don't deploy, don't push to the christoforakis-site repo, don't touch App/, Packages/, docs/plans/ or the release tools.
- Commit on your branch with clear messages.

## Done means

- site/mix/index.html works when opened locally and when served from a static server at /starhop/mix/.
- `node site/mix/test.mjs` passes.
- You report back: the branch name, what you built, anything in the Swift logic you couldn't match, and a screenshot or two if you can make them.

Then the marketing lead reviews it, the art director gates the look at phone size, Nick says yes, and the release session deploys with site/deploy.sh.

# Codex brief 02: a press kit page on the Starhop site

Written 2026-12-02 by the Starhop marketing lead (a Claude Code session). Nick asked for a hard marketing push with Codex sessions helping. This is a self-contained code job.

## The goal

A page at christoforakis.com/starhop/press/ that a journalist, a DJ creator or Apple's editors can use without writing back: what Starhop is in two lines, the facts, who made it, screenshots and the icon to download, and how to reach us. Pitches this month (9to5Mac's Indie App Spotlight, The Middlebury Campus, DJ creators) will link to it.

## What goes on it

- **The line:** "Starhop: DJ Transition Map. Know what to play next." Then: "Starhop remembers every transition that worked and shows you where to go next."
- **Facts:** from docs/marketing/outreach/fact-sheet.md, checked against docs/marketing/playbook/research/06-app-facts-from-code.md (06 wins where they differ; for example the student offer is now the public code STUDENT, two weeks free then $14.99 for the first year, not an email to support). Platforms: iPhone, iPad and Mac, iOS and macOS 26 or later. Prices: free to start; Pro $29.99 a year with two weeks free, $7.99 a month (from Dec 5, 2026), or $79.99 once. No account; nothing collected. Released November 30, 2026.
- **Made by:** "Nick Christoforakis, a Middlebury College student learning to DJ, who built the app he wanted for keeping track of what works." Use no other personal details.
- **Downloads:** the app icon (from docs/marketing/social/ or the app's icon assets; ask the marketing lead if unsure which file), three to five screenshots from site/img/ and docs/marketing/store/, each as a full-size PNG link. One zip of everything is a nice extra if it stays small; zip it at build time in a script, not by hand.
- **Contact:** support@christoforakis.com. No phone, no personal email.
- **Links:** the App Store (`https://apps.apple.com/app/apple-store/id6835251078?pt=129157358&ct=press&mt=8`), the site, and @starhopapp on TikTok, Instagram, YouTube and X.

## Constraints

- Plain HTML and CSS in site/press/, using site/styles.css and the site's fonts so it looks like the landing page. No frameworks, no build step, no outside requests (site/deploy.sh refuses outside URLs, fonts and scripts).
- Words: short and plain, Nick's voice. No em or en dashes, no "AI", "algorithm", "revolutionary" or "game-changer". Every claim must be true of the shipped app per research/06; Pro features say Pro.
- Make it findable: a title and description, and no noindex.
- Change nothing outside site/press/ except adding any new file needed by deploy.sh's required-files check (avoid that if you can).

## How to work

- Your own git worktree on a new branch: `git worktree add ../starhop-press -b marketing/press-kit main`. Never work in the main checkout (~/Desktop/Starhop): the release session uploads builds from it.
- Don't deploy, don't push to the christoforakis-site repo, don't touch App/, Packages/, docs/plans/ or the release tools.

## Done means

The page works locally and at /starhop/press/ on a static server, every download link resolves, and you report back the branch name and anything you weren't sure was true. Then the marketing lead checks the facts, the art director gates the look, Nick says yes, and the release session deploys with site/deploy.sh.

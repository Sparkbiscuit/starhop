# Press kit

Static page for `/starhop/press/`. Shared styles, fonts, favicon and branding stay in `site/`. There are no scripts or external asset requests on this page. All changes for the kit stay under `site/press/`.

The PNGs and ZIP are checked in, so the page needs no build step. To refresh the downloads from their tracked sources, run from any directory:

```sh
python3 /path/to/starhop-press/site/press/build-downloads.py
```

The script copies the original PNG bytes, checks dimensions, and makes a reproducible ZIP. If sources change size, update the script and the page labels together. Keep the ZIP size label in sync too.

## Sources and review notes

- Copy and scope: `docs/marketing/briefs/codex-02-press-kit.md`.
- Features and Pro limits: `docs/marketing/playbook/research/06-app-facts-from-code.md`, with `docs/marketing/outreach/fact-sheet.md` for context. The sync sentence keeps the site's `data-if-sync` hook for the release session's existing deploy option.
- The brief explicitly supplies the November 30 release date and the public `STUDENT` offer. The older research still says to email support for a student code. This page follows the newer brief; the live offer was not independently checked.
- The research describes 1.0 plus code originally intended for 1.0.1 and now planned for 1.1. This session has not independently verified the installed App Store version's feature set. The marketing lead should confirm the feature list against the shipped release.
- The approved icon is `docs/marketing/social/profile-800.png`, identified as the full-bleed app icon in that folder's README.
- Screenshots are the art director's passed press set in `docs/marketing/press/` (its README lists each file and how to refresh it): five raw iPhone screens at 1206 × 2622, one iPad screen at 2064 × 2752, and the 1.1 store set's own frame 01. build-downloads.py copies them to `downloads/` and makes 600-pixel JPEG previews in `previews/` with macOS `sips`, so the page doesn't load the originals until someone downloads one.
- Every song, artist and cover in the screenshots comes from the demo library (covers drawn by Tools/storeshots/demo/make_covers.swift), so the page and the ZIP say they're free to publish.
- Social URLs use the brief's `@starhopapp` handle. The social README confirms X and YouTube were live; TikTok and Instagram availability has not been independently verified.

Do not deploy from this worktree. The brief leaves fact review, visual approval and publication to the marketing lead, art director, Nick and release session.

## Validation

- Served the same files at `/press/` and `/starhop/press/`: both pages and all 22 local asset/link targets returned HTTP 200, including the shared CSS font.
- Checked every PNG and ZIP download against the local bytes, inspected the ZIP contents, and regenerated it to confirm the same hash. The ZIP is 9,857,488 bytes (9.9 MB), with the 1.1 press set.
- Inspected phone and desktop browser layouts, confirmed no horizontal overflow at 331 and 1280 pixels, and downloaded the ZIP through its browser link.
- Checked the copy constraints, title and description, anchor targets, image alt text and the deploy script's external-request guard. The deploy script itself was not run.

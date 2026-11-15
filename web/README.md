# Starhop web prototype (published as Segue)

This folder is the web prototype that came before the native app; it is still live at christoforakis.com/segue under its old name. The native app plan is in ../docs. Run everything below from this folder.


Plan DJ transitions and sets. Save the pairs of songs you know work, see every path they make, hear any transition beatmatched from Apple Music previews, and build, play and export sets.

Live at https://christoforakis.com/segue/ (static, installable, works offline once loaded).

## What's in it

- **Map**: the songs around a focus song, laid out as a tree. Ahead shows what you've saved after it, Back shows what leads in, up to four steps. Set a target and it shows how many transitions each song is from it, plus the best paths there (Yen's k-shortest paths, weighted toward higher-rated, tested transitions).
- **Network**: every linked song as a force-directed graph, grouped into connected islands.
- **Crate**: the library table. Sort by BPM, key, energy or links; filter by key, unlinked songs, matches to check, or what fits the selected song.
- **Sets**: ordered runs with an energy/BPM/key chart, the relation of every adjacent pair, saved-transition notes inline, and suggestions for what comes next. **Play mix** beatmatches and crossfades the 30-second previews into a continuous mix of the whole set.
- **Wheel**: the Camelot wheel with your crate's key spread and the key moves your saved transitions make.
- **Import**: notes (`A > B`, `> C` continues, `x`/`vs`/`/` for mashups, 🔥 for ratings, `in Gflat` and `(…)` as notes), Apple Music library playlists and links, rekordbox collection XML, and Segue backups.
- **Export**: tracklist text, CSV, M3U8, Segue JSON, a share link that carries the set in the URL fragment, a printable set sheet, and an Apple Music playlist.

## Audio analysis

`src/lib/audio/analyze.ts` reads each song's 30-second preview in a Web Worker: tempo (onset envelope, tempogram, octave rules), beat phase, key (tuning-aware chroma against EDM/pop key profiles), energy 1–10, loudness and a three-band waveform. On 71 real previews with web-sourced ground truth (`tools/analyzer-eval/RESULTS.md`): BPM within 2% on about 92%, 98% allowing double/half time; exact key on 50–60%, the right key in the top three about 85–90%. The app shows the runner-up keys as one-tap corrections and keeps manual overrides.

## Apple Music

Search and previews work without setup through the public iTunes API (about 20 requests a minute, so imports are throttled and cached). Library playlists, catalog playlists and full-length playback need MusicKit:

1. developer.apple.com → Certificates, Identifiers & Profiles → Identifiers → **Media IDs** → register one (e.g. `media.com.christoforakis.segue`).
2. Keys → **+** → name it, tick **Media Services (MusicKit, ShazamKit, Apple Music Feed)**, configure it with that Media ID, download the `.p8`.
3. In Segue → Settings → Apple Music → Developer token: choose the `.p8`, enter the Key ID and Team ID, **Create token**. It's signed in the browser (ES256, 180 days) and the key isn't stored.
4. To make it work on every device without repeating step 3, put the token in `segue/config.json` on the site (`{"developerToken": "…"}`); `tools/deploy.sh` keeps that file across deploys.

## Develop

```sh
npm install
npm run dev            # http://127.0.0.1:5190/segue/   (add ?seed in a fresh profile for sample data)
npm test               # vitest: parser, key math, graph, matching, analyzer
npm run build
node tools/shoot.mjs http://127.0.0.1:5190/segue/ shots "?seed#/map|map|9000"   # headless Chrome screenshots
tools/deploy.sh "Segue: message"   # build, test, copy dist/ to christoforakis-site/segue, push main
```

Data lives in the browser's IndexedDB (one snapshot plus waveforms). Backups (`.segue.json`) move it between devices.

## Layout

- `src/lib`: model, store, persistence and undo (`state.ts`), Camelot math, graph algorithms, notes parser, catalog matching, iTunes and MusicKit clients, exports
- `src/lib/audio`: analyzer (+ `dsp/`), worker, analysis queue, Web Audio engine (previews, auditions, set mixes)
- `src/views`, `src/panels`, `src/components`: UI
- `tools/`: analyzer evaluation, seed builder, screenshots, deploy

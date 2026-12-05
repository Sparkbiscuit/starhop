# Press images

The press kit's pictures (site/press/, its build-downloads.py copies from here). Shot from the 1.1 candidate (8ae71af5) on
the demo store, 2026-12-02, in the same run as the 1.1 store screenshots, and passed by the art director.

Every song, artist and cover in them is made up for Starhop's demo library (the sleeves are drawn by
Tools/storeshots/demo/make_covers.swift), so they're free to publish.

| File | What it shows | Size |
|---|---|---|
| `starhop-star-map-iphone.png` | The Star Map in Links: the demo library's songs and the transitions between them | 1206 × 2622 |
| `starhop-keys-iphone.png` | The Star Map in Keys: songs round the key wheel | 1206 × 2622 |
| `starhop-one-song-iphone.png` | One Song: Glasshouse between the songs that mix into it and the songs it mixes into | 1206 × 2622 |
| `starhop-song-iphone.png` | A song's page: Glasshouse's key, BPM, energy and length, and its saved mixes | 1206 × 2622 |
| `starhop-booth-iphone.png` | Booth, mid-set: what's playing, what's next and the set's remaining songs | 1206 × 2622 |
| `starhop-star-map-ipad.png` | The Star Map on iPad with Glasshouse's page beside it | 2064 × 2752 |
| `starhop-app-store-iphone.png` | An App Store screenshot, the sky with "Your transitions, mapped" (frame 1 until 1.1.1, frame 2 since) | 1206 × 2622 |

The first six are raw screens with no caption or frame. The last is the store's own sky frame from the 1.1 set (the
default set, not the Product Page Optimization variant).

To refresh them: run Tools/storeshots/run.sh on the next candidate, then copy `build/storeshots/raw/phone/01-sky.png`,
`08-keys`, `05-onesong`, `03-song`, `04-booth`, `raw/ipad/01-sky.png` and `out/iphone/02-sky.png` (the composed sky frame since 1.1.1) here under these names,
after the art director passes them.

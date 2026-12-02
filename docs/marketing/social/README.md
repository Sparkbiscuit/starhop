# Social profile art (@starhopapp)

Live on X and YouTube since 2026-12-01, after the art director's gate and Nick's yes. Use the same files for TikTok and Instagram.

| File | Where | Notes |
|---|---|---|
| profile-800.png | Every platform's profile picture | The app icon at full bleed (make4.swift). Round crops keep both of the hop's stars. |
| x-header-1500x500.png | X header | The app's own card-free map render (build/storeshots/raw/banner/og.png) over the site sky (site/img/sky-wide.webp), Lighten blend; route right of centre, clear of the avatar (make3.swift). |
| youtube-banner-2560x1440.png | YouTube banner | Same source; the route and its end names fit YouTube's 1546x423 safe strip (make3.swift). |
| preview-sheet.png | Reference | How the set looks in place, with the profile at 400, 96 and 48 px. |

To rebuild: `swift make3.swift build/storeshots/raw/banner/og.png site/img/sky-wide.webp <outdir>` for the banners. For the profile, export the icon with Icon Composer's ictool (`ictool App/Resources/AppIcon.icon --export-image --output-file icon-1024.png --platform iOS --rendition Default --width 1024 --height 1024 --scale 1`), then run `swift make4.swift icon-1024.png <x-header> <youtube-banner> <outdir>`.

Gate notes: a faded profile picture failed (it read as a halo). The first banners failed: one cut the Velvet Static card and labels at the edges, the other was a pasted rectangle on a flat field.

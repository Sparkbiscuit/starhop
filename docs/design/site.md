# The site: christoforakis.com/starhop

How Starhop's public pages look: the landing page, Support, Privacy and Terms. Written 2026-11-28 for track E (a Sonnet agent, `site/`), which builds from this and the words in docs/marketing/web-copy.md (track D). The words are D's; where this doc names a line, it's to show the slot, and web-copy.md wins.

## The idea

The site should feel like opening the app: night navy, quiet type, colour only from the key wheel and one gold. It's a page for a DJ who saw a post and wants to know in ten seconds what Starhop does, whether it costs money and whether it runs on their phone.

Things it never has, because they read as a template or as generated: gradient blobs or meshes, glows and lens flares, glass cards floating over a gradient, emoji or generic line-icon grids, uppercase letter-spaced eyebrows over every heading, "Trusted by" rows, testimonials we don't have, scroll-jacking, parallax, cookie banners (there are no cookies).

## Ground rules

- **Static HTML and CSS,** with a small script only for the hero's line drawing. No framework, no build step beyond copying files. Every page works with scripts off.
- **No third-party requests at all:** no analytics, no web fonts from elsewhere, no CDN, no embedded players. The privacy policy says Starhop collects nothing, and the site keeps that promise. The App Store badge is a local SVG file.
- **Dark only.** `color-scheme: dark` and `<meta name="theme-color" content="#060911">`.
- **Paths:** `/starhop/` (the landing page), `/starhop/support/`, `/starhop/privacy/`, `/starhop/terms/`. Each a folder with `index.html`, so the links have no `.html`. Relative links between them, so it works under any host path.
- **Phone first,** then up. It must read well at 320px wide with no sideways scroll.
- **Accessible:** real headings in order, alt text on every picture, focus rings visible (2px starGold outline, 2px offset), contrast 4.5:1 or better on text, `prefers-reduced-motion` honoured.

## Tokens

The app's own colours (App/Resources/Assets.xcassets, dark), as CSS custom properties on `:root`:

| Token | Value | Use |
|---|---|---|
| `--night` | `#060911` | the page |
| `--surface-1` | `#0E1420` | bands, the pricing table, code blocks |
| `--surface-2` | `#171E2C` | buttons that aren't gold, table header |
| `--surface-3` | `#232B3C` | hover on surface-2 |
| `--hairline` | `rgb(255 255 255 / 0.10)` | rules and borders, 1px |
| `--ink-1` | `#E8ECF4` | headings and body |
| `--ink-2` | `#A5ABB8` | secondary text |
| `--ink-3` | `#6F7581` | captions, the footer's small print |
| `--gold` | `#F7B83D` | the one gold fill per view, links on hover, the hop |
| `--gold-ink` | `#261704` | words on gold |

**Key colours** (for the star field and any key badge), from the app's `keyColor`: Camelot number n has hue `(175 − (n − 1) × 30) mod 360`; minor (A) is `oklch(74% 0.15 h)`, major (B) is `oklch(85% 0.115 h)`.

**Type.** The system's own: `font-family: -apple-system, BlinkMacSystemFont, "SF Pro Text", "Segoe UI", Roboto, "Helvetica Neue", Arial, sans-serif`. The home page's titles (`.hero-title`, `.section-title`, `.feature-title`) are set in Starhop Semibold, our own face (`Tools/promo/face`), served from the site itself as `fonts/starhop-semibold.woff2`: subset to Latin and its punctuation, 16 KB, preloaded, `font-display: swap`, no tracking. Nick, 2026-12-01: the promotional titles should use "our font that we created". The legal and support pages keep the system type. Numbers that are data (BPM, keys, prices in the table) use `font-variant-numeric: tabular-nums`. `-webkit-font-smoothing: antialiased`.

| Role | Size | Weight | Line height | Tracking |
|---|---|---|---|---|
| Hero headline | `clamp(40px, 7vw, 76px)` | 700 | 1.04 | −0.025em |
| Section heading | `clamp(30px, 4vw, 48px)` | 700 | 1.1 | −0.02em |
| Feature heading | `clamp(22px, 2.4vw, 28px)` | 650 | 1.2 | −0.01em |
| Lead (under the hero) | `clamp(19px, 2vw, 23px)` | 400, ink-2 | 1.45 | 0 |
| Body | 17px (18px from 900px) | 400 | 1.6 | 0 |
| Small | 14px | 400, ink-3 | 1.5 | 0 |

**Space.** The content column is at most 1120px with 24px gutters (16px under 600px). Sections are 128px apart on wide screens and 80px on phones. Reading pages (Privacy, Terms, Support) use a 680px column.

**Corners.** Screens 28px on a phone shot, 18px on an iPad shot, 12px on a Mac shot (all scaled with the image). Buttons are capsules. Nothing else is rounded more than 12px.

## The landing page, top to bottom

### 1. The bar

A thin top bar, not sticky: the app icon at 28px (from `AppIcon.icon`'s iOS render, as a PNG at 2x and 3x) and "Starhop" in 17px semibold, leading; trailing, two text links in ink-2, "Pricing" (an anchor) and "Support". 64px tall, with a hairline under it only when scrolled past the hero (or never; keep it simple).

### 2. The hero

- **Behind:** the sky and, drawn live over it, the demo library's Star Map with the pointer as its light (docs/design/site-sky.md, 2026-12-01, for Nick's "less procedural noise" sky with little stars and an interactive map). The sky is a picture of night, little stars and a quiet Milky Way; the map's stars bring the colour. The hop line below is the view's one gold, so the map lights each star in its own key colour; the lit route belongs to the Find a Path row. The fade to `--night` and where the words start are set in site-sky.md, so the map sits clear above the words.
- **The words,** centred, over the fade: the app icon at 96px (the iOS dark render) with 24px under it; the headline from web-copy.md; 20px; the lead; 32px; the App Store badge (Apple's official black "Download on the App Store" SVG, 54px tall, as Apple's guidelines size it); 12px; "iPhone, iPad and Mac" in Small.
- **The screens:** under the words, a Mac screenshot (Star Map in Links, 1100px wide at most) with an iPhone screenshot (One Song) overlapping its bottom-right corner by a fifth, both floating with no device frame, each with its corner radius and a 1px hairline border. A soft shadow under each: `0 30px 60px rgb(0 0 0 / 0.5)`. On phones only the iPhone shot shows, centred, 78% of the width.
- **The hop:** when the page loads, a single gold line (2px, `--gold`) draws from the icon down to the iPhone shot's top over 900ms, with ease-out, then stays. It's an SVG path with `stroke-dashoffset`. With reduced motion it's drawn from the start. It's the one flourish on the page.

### 3. Three things, as alternating rows

Each row is a screenshot on one side and a heading with two or three sentences on the other, alternating sides; on phones the picture comes first and the text under it. The screenshots are the store renders' raw frames (no captions), so the site and the store show the same thing.

| Row | Picture | Heading slot (web-copy.md) |
|---|---|---|
| 1 | iPhone, Star Map in Links | Your transitions, mapped. |
| 2 | iPhone, Find a Path, the gold route | Find the way to any request. |
| 3 | iPad, a Song page with BPM, key and energy | Every song gets its BPM and key. |

Headings ink-1, text ink-2, max 440px. No icons over the headings.

### 4. The night itself

A full-width band on `--surface-1`, 96px top and bottom: Booth on an iPhone in landscape (the store render), with one heading and one paragraph. Booth's look is white on black, so this is the one place the page goes darker than night: the band's picture sits on `#000`. It shows Starhop isn't just a desk app.

### 5. Works with your DJ app

A short centred paragraph from web-copy.md (that Starhop plans and the DJ app plays), and a single line of the import sources as plain words in ink-2, separated by middle dots. No logos: other companies' marks need permission we don't have.

### 6. Pricing (`id="pricing"`)

- A section heading, then a two-column table on `--surface-1` with 12px corners and a hairline between rows: **Free** and **Pro**. Rows from docs/spec/product.md, Free and Pro, in the same order, with a check (an inline SVG, gold for Pro's column, ink-2 for Free's) or the limit in words ("20", "One").
- Under the table, the prices in a row: "$4.99 a month", "$29.99 a year, with two weeks free", "$79.99 once". The yearly one is in ink-1 semibold; the others in ink-2. No per-month maths.
- One Small line: the student offer, from web-copy.md, if D writes one.
- On phones the table stays two columns; the feature names wrap.

### 7. Questions

Four to six questions from web-copy.md as `<details>` elements: the question in 19px semibold, the answer in body ink-2. A hairline between each. The marker is a custom chevron that turns 90° (no animation with reduced motion).

### 8. The last call

The icon at 64px, one line ("Plan your next set." or D's), and the App Store badge, centred. 128px above the footer.

### 9. The footer

On `--night` with a hairline above: leading, "© 2026" and the seller name as App Store Connect shows it (the lead confirms it); trailing, Support, Privacy, Terms. Under it, in Small ink-3, the non-affiliation line from web-copy.md (Apple Music and other names are trademarks of their owners; Starhop isn't affiliated with any DJ software maker).

## Support, Privacy, Terms

- The same bar and footer. A 680px column.
- The page title as a section heading, "Last updated 28 November 2026" in Small under it, 48px, then the text.
- `h2` at 24px/650 with 48px above; `p` and `li` in body ink-1 (reading text is ink-1, not ink-2); links ink-1 with a gold underline (`text-decoration-color: var(--gold)`, 1px, 3px offset), gold on hover.
- **Support** leads with how to reach us: support@christoforakis.com, as a `mailto:` link (a published support address, not Nick's personal one), then the common answers (restore purchases, sync, where BPM and key come from, deleting your data), each a short `h2` and paragraph. Apple requires this page to have real contact information.
- **Privacy** and **Terms** are D's text as written. Terms links Apple's standard licensed application EULA if D uses it.

## Meta, for every page

- `<title>`: "Starhop: DJ Transition Map" on the landing page; "Support · Starhop" and so on elsewhere.
- `<meta name="description">` from web-copy.md.
- `<meta name="apple-itunes-app" content="app-id=6835251078">` on the landing page (the Smart App Banner). The App Store badge links to `https://apps.apple.com/app/id6835251078`.
- Open Graph and Twitter cards: `og:image` is a 1200×630 crop of the sky banner with the logo on it: One hop beside the wordmark (round 5b, wordmark.md) at 40px of cap height, its line under it (the store pipeline renders it; visual-system.md, Open Graph). The header is One hop beside the wordmark with its comet, `img/starhop@2x.png` and `@3x` (`build/identity/round5b --site site/img`), its caps 12px tall, the star optically sized.
- Icons, all One hop, made by `Tools/site/make-icons.sh`: `icon-56` to `icon-288.png` are Xcode's own render of the app icon (ictool, iOS Default, masked); `apple-touch-icon.png` is 180px, full square and opaque (the four layers flat; iOS rounds it); `favicon.svg` is a hand-drawn simplification for a tab (the night, two paths meeting at each end, the gold hop between the junctions; at 16px the full icon is static), and `favicon.png` (48px) is that SVG rasterized, so the two match. `og.png` is recomposed with the new icon.
- `<link rel="canonical">` to the christoforakis.com URL.

## Pictures

From the store render pipeline (`Tools/storeshots/`), never from Nick's library:
- Raw frames (no caption) at 2x for the screen sizes above, as WebP with PNG fallback in `<picture>`, with `srcset` for 1x and 2x and `width` and `height` set so nothing shifts while loading.
- The sky at 2400px wide (WebP, under 400KB; 211KB) and 1200px for phones (Tools/site/make-sky.sh).
- Lazy-load everything below the hero (`loading="lazy"`).
- The whole landing page under 2.5MB on a phone.

## What I check before it goes live

Shots of each page at 390px, 820px and 1440px, sent to me (any headless browser the agent has). I gate them as I gate the app: alignment to ±2px, no clipped or widowed headline words at those widths, gold used once per view, contrast, the reduced-motion version of the hero.

# Design

The web prototype is the reference for feel and density: dark, quiet chrome, with colour coming from album art and the key wheel. Run it from `web/` (`npm run dev`, then `http://127.0.0.1:5190/segue/?seed` in a fresh profile) or open christoforakis.com/segue. Screenshots of every view are produced with `web/tools/shoot.mjs`.

Native should feel like a first-class Apple app first and a port second: SF fonts, SF Symbols, standard navigation, materials, haptics and keyboard shortcuts. The brand comes from a few owned elements: the night-sky palette, the star gold, the key colours and the constellation map.

## Brand: Starhop

- **The idea.** Stargazers find a faint star by hopping from bright ones they know. Your proven transitions are the bright stars; Starhop shows the hops to the song you need.
- **Palette** (dark is primary; light mode is supported but secondary):
  - background: a deep night navy, about `oklch(14% 0.02 265)`
  - surfaces: lifted navy
  - accent: star gold, about `oklch(82% 0.15 80)`, for primary actions, the playhead, proven transitions and the path highlight
- **Key colours.** Each Camelot number has a hue walking round the wheel, as in the web's `keyColor` (`web/src/lib/camelot.ts`): minor keys (A) a little deeper, major keys (B) lighter. Harmonic neighbours look alike. Keys are always shown as a badge in the key's colour, with the code in monospaced digits.
- **Mix check bands:**

  | Band | Colour |
  |---|---|
  | Proven | star gold |
  | Should work | green |
  | Needs a trick | amber |
  | Worth a try | amber |
  | Hard | muted rose |

  "Unlikely" pairs are hidden, so they have no colour. Once a pair is proven, its chips go neutral.
- **Type.** SF Pro for the interface, and SF Mono or monospaced digits for BPM, key codes and times. Large titles on iPhone; dense lists on Mac.
- **App icon.** Three stars joined by an arcing hop line, gold on night navy, made in Icon Composer as `App/Resources/AppIcon.icon` (Lagoon Air's `Tools/export-icon.sh` shows the pipeline). It needs Nick's eye before 1.0.

## Layout by device

- **iPhone.** A tab bar:
  - **Map:** the focus song with before and after, and paths.
  - **Library**
  - **Sets**
  - **Booth:** Pro.

  Search is a toolbar button. Song and transition details are pushed screens or sheets.
- **iPad.** `NavigationSplitView`: a sidebar (Map, Library, Sets, Booth, Ideas, Import), the content, and an inspector column for the selected song or transition. Drag songs into sets, and use pointer and keyboard shortcuts.
- **Mac:**
  - the same split view, with a toolbar and a Search field (⌘K)
  - menu commands: File for import and export, Song, Transition, Set
  - keyboard: N for a new transition from the selected song, Space to play or pause, 1 to 5 to rate the selected transition, ⌘Z to undo
  - multiple windows
  - drag and drop of rekordbox XML, notes text and `.starhop.json` files

## Key screens

- **Map:**
  - The focus song as a large card in the middle (artwork, key badge, BPM, energy).
  - Before on the left and after on the right, up to four steps, as cards joined by curved lines coloured from one key to the next. Line weight shows rating; dashed means idea or heard; dotted means mashup.
  - Tap a card to make it the focus, with a smooth glide.
  - "Path to…" picks a target. Hop counts show on cards, and the best path glows gold; stepping through it is the star-hop moment.
  - Reference: `web/src/views/MapView.tsx`.
- **Song:**
  - artwork, title, artist
  - BPM, key and energy tiles, each showing its source and confidence; tap to correct
  - preview button with the Apple Music link
  - "Mixes Into" and "Comes From" (proven), then "Could Work Next" (mix check)
  - notes and tags
- **Transition:**
  - A and B with key and tempo relation and the energy change
  - rating (flames), technique, status, cue points and notes
  - listening is single-song only (no crossfade)
- **Set or chain:**
  - an ordered list with the transition between each pair: proven, or the mix-check band with a "Save transition" action
  - an energy, BPM and key flow chart (Swift Charts)
  - "What fits next" at the end
  - export
  - Reference: `web/src/views/SetsView.tsx`.
- **Booth (Pro):**
  - huge type, very high contrast, screen kept awake
  - "Now" (advanced by hand)
  - your proven next songs with your notes and cue points
  - "Request" routes from now to any song
  - one-handed, for the phone or iPad beside the controller
- **Library:**
  - sortable by BPM, key, energy and links
  - filters: key, unlinked, check match, and "fits the selected song"
  - Ideas live here too
- **Import:**
  - Apple Music playlists
  - djay library (Mac)
  - rekordbox XML
  - CSV (playlists exported from Spotify)
  - notes text
  - music files
  - a Starhop backup

  Each import ends on a review screen for matches marked "check".

## Copy

- **Register.** Plain names and facts, no explaining voice. Labels are proper nouns or short facts; caveats go in help, not on the screen.
- **Style.** All words follow Nick's writing style (the my-writing-style skill): no em or en dashes, short, contractions, point first, no exclamation pile-ups.
- **Approval.** Every string lives in `Localizable.xcstrings` and is marked DRAFT until Nick approves it: its comment starts with `DRAFT:` and its state is `needs_review`. Once he has, its key goes in `Tools/strings/approved.txt` (with a line naming the approval), `DRAFT:` comes off and its state is `translated`; `Tools/strings/check.py` holds every key to one or the other. For a copy pass, show him every string in one table (current, proposed or CUT, and why) and wait for his approval before editing.
- **Drafts:**

  | Place | Draft text |
  |---|---|
  | Onboarding 1 | "Your transitions, mapped." |
  | Onboarding 2 | "Find the way to any request." |
  | Onboarding 3 | "Every song gets its BPM and key." |
  | Plans screen headline, after a big import | "Keep all 143 transitions" |
  | Plans screen headline, otherwise | "Starhop Pro" |
  | Plans screen buttons | "Start free trial" and "Continue free" |
  | Booth empty state | "Pick what's playing" |

## Motion, haptics, accessibility

- **Motion.** Springs for focus changes on the map, and a short gold trail when a path hops. Respect Reduce Motion.
- **Haptics:** a light tap on saving a transition, a selection tick on rating.
- **Accessibility:**
  - Dynamic Type everywhere except the map cards, which scale with zoom.
  - VoiceOver labels say the key in words ("8A, A minor") and the tempo ("126 BPM").
  - Every colour cue is paired with text or shape.
  - Contrast is 4.5:1 or better on text.

# Art gaps

The art director's ranked backlog: what a user sees in Starhop that doesn't meet [the art bar](art-bar.md) yet. Ranked by what a user notices first, then by how far it misses. Every finding from a gate, a walk or Nick lands here or is dropped with a reason.

Walked 2026-11-16 from the M0 shots that passed: shots/m0-final (iPhone, iPad), shots/m0-mac2 (Mac, iPad, iPhone) and shots/m0-gate3 for the iPhone screens not shot since. Left off on purpose: one-line artists on the Mac focus card, which Nick decided and which is being fixed tonight.

## Open

| # | Screen, device | What's wrong | What intentional looks like | Where it goes |
|---|---|---|---|---|
| 1 | Map, all three | Cards are sliced at the map's edges, and lines run in from the sidebar with no card on them (m0-final/map/phone-busy, m0-mac2/map/mac-busy, m0-mac2/ipad/ipad-inspector, where brand new chanel$ is cut in half). With four steps tonight this becomes the usual case. | A long tree trails off into the night: cards and lines fade to nothing over the last 24pt (iPhone) or 40pt (iPad, Mac) at the map's sides and bottom. Never half a card. | Passes on iPhone and iPad (d0bb63f, shots/m1-map-regate2). The fade runs from the sidebar's and the inspector's edge, and only on edges the tree runs past: Wasted is crisp and whole at Fit, and Spring fades only on the sides that continue. Closes when the Mac is seen. |
| 2 | Map, Mac (and iPad) | The sidebar is a flat grey panel (#212126) beside the navy sky, so the window reads as two darks, against the kept rule that the whole window is night while the Map shows (m0-mac2/map/mac-wasted). | The night runs under the sidebar: `.backgroundExtensionEffect()` on the sky (navy and wash) so the glass sidebar shows it, as Tahoe's own apps do. If the Mac sidebar stays opaque, give it `nightNavy` while the Map shows. | Next polish lane |
| 3 | Go to Song, iPad without a keyboard | With the on-screen keyboard up the popover's search field is out of view and the first result is jammed against its top edge under "Before and After" (m0-mac2/ipad/ipad-go-to-song-spring). | The field stays pinned at the top and the list's height stops above the keyboard; or, with no hardware keyboard, Go to Song is a sheet as on iPhone. | Next polish lane |
| 4 | Map, empty side, all three | "Nothing before this yet" floats in the sky with nothing to do; on the Mac a lone hero looks stranded (m0-mac2/proof/mac-rivers-fit). | A dashed slot the size of a node card where the first card would be, that adds one: "Add Before…" or "Add Next…". | Passes on iPhone and iPad (d0bb63f). A slot shows only when it's whole and clear of the fade, so portrait Rivers hides Add Before… rather than showing a sliver. Closes when the Mac is seen; the framing that's left is gap 12. |
| 5 | Song inspector, iPad and Mac | The header runs to four or five lines: "Wasted (feat. / Matthew Koma)", then on iPad "A Town Called Paradise / (Deluxe) · 2014" (m0-mac2/ipad/ipad-inspector). | The inspector uses the map's DisplayTitle: "Wasted", then "Tiësto, Matthew Koma". Title up to two lines, album and year on one line ending in an ellipsis. The iPhone page keeps the stored title, which fits one line there. | Next polish lane (a call for Nick: it changes an M0 spec line for the inspector only) |
| 6 | Map at Fit, iPad and Mac | A sparse song sits small in a big sky: Wasted's four cards fill a thin band through the middle at Fit's 1.0 cap, with most of the canvas empty (m0-mac2/map/mac-wasted). | Re-judge after four steps land. If still thin, Fit may go up to 1.2 on iPad and Mac when the whole tree fits. | Fixed on iPad: four steps fill the width, and Wasted's four cards span the detail column at 20pt margins (shots/m1-map-regate2/ipad-wasted). Closes if the Mac's walk agrees. |
| 7 | Import sheet, all three | The footnote ("32 songs with BPM and key.") is left-aligned under a centred headline and tiles (m0-final/shell/phone-import-done, m0-mac2/shell/mac-import-done). | Centred, like everything above it. | Next polish lane |
| 8 | Drop overlay, iPad and Mac | The "Drop to open" panel lands on the dimmed focus card's art, so it reads as a panel tangled with a card (m0-mac2/shell/mac-drop-overlay). | The panel clearly on top: solid `surface2`, hairline and the focus card's shadow. Low; the scrim itself is a kept departure. | When the overlay is next touched |
| 9 | Drop overlay, iPad Library, light | The dashed rect's bottom edge runs through a row ("Avril Lavigne"; m0-final/shell/ipad-drop-overlay-library-light). | The rect ends in the gap between rows, or above the bottom inset. Minor under a scrim. | When the overlay is next touched |
| 10 | Network at Fit, iPhone | The leftmost labels (Open Hearts, Kein Kokain) start about 22pt from the edge, inside the 24pt fade: Fit frames the stars, not their labels (shots/m1-network-regate/phone-phone-network). | Fit's bounds include the placed labels, so the whole named sky sits clear of the fade. | Can follow (m1-network.md, Fit) |
| 11 | Map toolbar, iPhone | The capsule now takes its song's own width up to 134pt, centred (uncommitted MapScreen.swift, 04:26). That 134 comes from a fixed 104pt trailing group, and there's a 120pt floor. At AX5 the group measures 111pt (m1-gate/phone-transition-editor-ax5, the old build), so a capsule at the cap leaves under the bar's ~12pt and falls to the leading edge as "Was…". A short title stays centred, so at AX5 the capsule would change sides between songs. A 375pt phone hits the same floor. | The cap comes from the trailing group's measured frame (`onGeometryChange`), with no floor. The capsule's type stops at `.xxxLarge` and shows the Large Content Viewer, as a navigation title does, so it's centred at every size. | Can follow (m1-network.md, the switch) |

| 12 | Map at Fit, iPad portrait, an empty side whose slot can't show whole | I Follow Rivers with Add Before… hidden. Fit still counts the hidden slot, so the tree overflows, the focus goes to 42% and Add Next… sits at the 48pt overflow margin. The result is 108pt of empty sky left of the focus and 48pt right of the slot; the focus sits at 35% of the detail column (shots/m1-map-regate2/ipad-portrait-rivers). | Frame what shows. When Fit's placement leaves a slot less than whole, drop that slot from the bounds and fit again. The focus and Add Next… then fit whole at 1.0 and sit centred, about 23pt from the sidebar and the edge, crisp. | Can follow (`MapCamera.fit`; art director's call) |
| 13 | Set page and Sets list, light, all three | The rails, the between gradient and the key strip use `KeyPalette.base`, which is pale on the light page: 2B is #AAE5AD and 10B is #BFD4FE on #F5F7FB, 1.3 to 1.5:1. The set page's signature line nearly disappears on B keys (m1-gate/phone-set-page-unsaved-light). | In light, the rail, the gradient and the strip use the key's deeper colour (its badge's text colour), so the line holds about 3:1 and still changes colour down the page. Dark is unchanged. | Next polish lane |
| 14 | Set page, iPhone, AX5 | About 45pt of empty space between a song's badge row and its between line's chips (m1-gate/phone-set-page-ax5). It may come from the overflowing row. | The stacked between line starts 4pt under the song line, as at AX2 and AX3. | Re-check in the AX5 re-shoot after the chips wrap |
| 15 | Booth's band, iPhone | The lit line into Now's star runs under the start of Now's name on the band ("Paper Lanterns", build/gate-101/shots-fix3/phone-upnext.png, 2026-12-01). | A name on the band sits clear of every line, as the Star Map's labels do: the label pass counts the lit line as an obstacle. | After 1.0.1 (polish) |

## To re-shoot at the next walk

Fixed in code after the last shots of them (765a220, e7cde2c): the file name at AX5 on the import sheet, the inspector buttons' trailing margin at AX5, the Library table's art at AX5, the two-step hop's crowding, the focus picker's width during a hop, and a quicker jump start. Each closes when the walk shows it.

Asked for at the light and large-text gate (2026-11-17), unseen so far:
- The iPhone transition editor in light, opened from the set page. The frame named light opened over the Map, which keeps the window night.
- The transition editor at AX5, from the top.
- iPhone edit mode since 9c0425f (01 numbers hidden), and the Edit/Done button after its fix, on iPhone and iPad.
- The set page at AX5 after the chips wrap, including the Save Transition row.
- The iPhone capsule: Wasted and I Follow Rivers at the default size, Wasted at xxxLarge and AX5.
- The iPad Ideas title. It sat centred in the dark frame (03:26) and leading in light (03:43), as on Sets and Import, from the same code. That's the system's placement, so it's worth a look in the walk, not a fix.

## Only a device can say

- The iPhone player: mirrored row text behind the bottom accessory (m0-final CONFIRM, item 11).
- A far jump's first ~100ms on a 120Hz phone: whether it reads as a pause.
- Haptics on refocus and import.

## Considered and kept

- **The play glyph on every artwork on touch** (Library rows, map cards). It repeats down a column, but legal.md wants play one tap from any artwork, and on touch a hidden affordance isn't one. Revisit only if the four-step map shows it competing with the key badges.
- **The Mac's selected rows in the user's accent colour.** Native, and gold would put white on gold (M0 call 6). m0-screens.md's "Table selection uses `surface3`" should read: `surface3` when the table isn't focused, the accent when it is.
- **Gold toolbar glyphs on iPhone and iPad, monochrome on the Mac.** Each is its platform's default with the app's tint.
- **Flames in light mode stay `starGold`** (1.8:1 on the light page, as a shape). The count reads as gold shapes, VoiceOver reads the rating, and `goldText` would turn them brown.
- **A transition sheet opened over the Map is night in light mode.** It follows the kept departure: while the Map shows, the whole window is night. Opened from Sets or Library, it follows the system.

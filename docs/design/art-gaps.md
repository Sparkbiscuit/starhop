# Art gaps

The art director's ranked backlog: what a user sees in Starhop that doesn't meet [the art bar](art-bar.md) yet. Ranked by what a user notices first, then by how far it misses. Every finding from a gate, a walk or Nick lands here or is dropped with a reason.

Walked 2026-11-16 from the M0 shots that passed: shots/m0-final (iPhone, iPad), shots/m0-mac2 (Mac, iPad, iPhone) and shots/m0-gate3 for the iPhone screens not shot since. Left off on purpose: one-line artists on the Mac focus card, which Nick decided and which is being fixed tonight.

## Open

| # | Screen, device | What's wrong | What intentional looks like | Where it goes |
|---|---|---|---|---|
| 1 | Map, all three | Cards are sliced at the map's edges, and lines run in from the sidebar with no card on them (m0-final/map/phone-busy, m0-mac2/map/mac-busy, m0-mac2/ipad/ipad-inspector, where brand new chanel$ is cut in half). With four steps tonight this becomes the usual case. | A long tree trails off into the night: cards and lines fade to nothing over the last 24pt (iPhone) or 40pt (iPad, Mac) at the map's sides and bottom. Never half a card. | The edges pass on iPhone and iPad (df2bcfb, shots/m1-map-regate): the fade now runs from the sidebar's and the inspector column's edge. Still to do: the fade only on edges content actually crosses, so a whole tree at Fit is crisp. Closes when the Mac is seen. |
| 2 | Map, Mac (and iPad) | The sidebar is a flat grey panel (#212126) beside the navy sky, so the window reads as two darks, against the kept rule that the whole window is night while the Map shows (m0-mac2/map/mac-wasted). | The night runs under the sidebar: `.backgroundExtensionEffect()` on the sky (navy and wash) so the glass sidebar shows it, as Tahoe's own apps do. If the Mac sidebar stays opaque, give it `nightNavy` while the Map shows. | Next polish lane |
| 3 | Go to Song, iPad without a keyboard | With the on-screen keyboard up the popover's search field is out of view and the first result is jammed against its top edge under "Before and After" (m0-mac2/ipad/ipad-go-to-song-spring). | The field stays pinned at the top and the list's height stops above the keyboard; or, with no hardware keyboard, Go to Song is a sheet as on iPhone. | Next polish lane |
| 4 | Map, empty side, all three | "Nothing before this yet" floats in the sky with nothing to do; on the Mac a lone hero looks stranded (m0-mac2/proof/mac-rivers-fit). | A dashed slot the size of a node card where the first card would be, that adds one: "Add Before…" or "Add Next…". | In on iPhone and iPad (df2bcfb); the iPhone slot is now a card's width. Still to do: a slot that can't show whole (iPad portrait, Rivers' Add Before…) mustn't show as a dashed sliver. Closes when the Mac is seen. |
| 5 | Song inspector, iPad and Mac | The header runs to four or five lines: "Wasted (feat. / Matthew Koma)", then on iPad "A Town Called Paradise / (Deluxe) · 2014" (m0-mac2/ipad/ipad-inspector). | The inspector uses the map's DisplayTitle: "Wasted", then "Tiësto, Matthew Koma". Title up to two lines, album and year on one line ending in an ellipsis. The iPhone page keeps the stored title, which fits one line there. | Next polish lane (a call for Nick: it changes an M0 spec line for the inspector only) |
| 6 | Map at Fit, iPad and Mac | A sparse song sits small in a big sky: Wasted's four cards fill a thin band through the middle at Fit's 1.0 cap, with most of the canvas empty (m0-mac2/map/mac-wasted). | Re-judge after four steps land. If still thin, Fit may go up to 1.2 on iPad and Mac when the whole tree fits. | The M1 step 1 walk |
| 7 | Import sheet, all three | The footnote ("32 songs with BPM and key.") is left-aligned under a centred headline and tiles (m0-final/shell/phone-import-done, m0-mac2/shell/mac-import-done). | Centred, like everything above it. | Next polish lane |
| 8 | Drop overlay, iPad and Mac | The "Drop to open" panel lands on the dimmed focus card's art, so it reads as a panel tangled with a card (m0-mac2/shell/mac-drop-overlay). | The panel clearly on top: solid `surface2`, hairline and the focus card's shadow. Low; the scrim itself is a kept departure. | When the overlay is next touched |
| 9 | Drop overlay, iPad Library, light | The dashed rect's bottom edge runs through a row ("Avril Lavigne"; m0-final/shell/ipad-drop-overlay-library-light). | The rect ends in the gap between rows, or above the bottom inset. Minor under a scrim. | When the overlay is next touched |
| 10 | Network at Fit, iPhone | The leftmost labels (Open Hearts, Kein Kokain) start about 22pt from the edge, inside the 24pt fade: Fit frames the stars, not their labels (shots/m1-network-regate/phone-phone-network). | Fit's bounds include the placed labels, so the whole named sky sits clear of the fade. | Can follow (m1-network.md, Fit) |
| 11 | Map toolbar, iPhone | The song capsule is a fixed 130pt so it stays centred, so "brand new chanel$" ends in an ellipsis where about 144pt is free. | The capsule's widest is measured from the trailing group's frame: as wide as it can be while centred, then an ellipsis. | Can follow (m1-network.md, the switch) |

## To re-shoot at the next walk

Fixed in code after the last shots of them (765a220, e7cde2c): the file name at AX5 on the import sheet, the inspector buttons' trailing margin at AX5, the Library table's art at AX5, the two-step hop's crowding, the focus picker's width during a hop, and a quicker jump start. Each closes when the walk shows it.

## Only a device can say

- The iPhone player: mirrored row text behind the bottom accessory (m0-final CONFIRM, item 11).
- A far jump's first ~100ms on a 120Hz phone: whether it reads as a pause.
- Haptics on refocus and import.

## Considered and kept

- **The play glyph on every artwork on touch** (Library rows, map cards). It repeats down a column, but legal.md wants play one tap from any artwork, and on touch a hidden affordance isn't one. Revisit only if the four-step map shows it competing with the key badges.
- **The Mac's selected rows in the user's accent colour.** Native, and gold would put white on gold (M0 call 6). m0-screens.md's "Table selection uses `surface3`" should read: `surface3` when the table isn't focused, the accent when it is.
- **Gold toolbar glyphs on iPhone and iPad, monochrome on the Mac.** Each is its platform's default with the app's tint.

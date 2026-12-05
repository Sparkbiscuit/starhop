# Art gaps

The art director's ranked backlog: what a user sees in Starhop that doesn't meet [the art bar](art-bar.md) yet. Ranked by what a user notices first, then by how far it misses. Every finding from a gate, a walk or Nick lands here or is dropped with a reason.

Walked 2026-11-16 from the M0 shots that passed: shots/m0-final (iPhone, iPad), shots/m0-mac2 (Mac, iPad, iPhone) and shots/m0-gate3 for the iPhone screens not shot since. Left off on purpose: one-line artists on the Mac focus card, which Nick decided and which is being fixed tonight.

## Open

| # | Screen, device | What's wrong | What intentional looks like | Where it goes |
|---|---|---|---|---|
| 1 | Map, all three | Cards are sliced at the map's edges, and lines run in from the sidebar with no card on them (m0-final/map/phone-busy, m0-mac2/map/mac-busy, m0-mac2/ipad/ipad-inspector, where brand new chanel$ is cut in half). With four steps tonight this becomes the usual case. | A long tree trails off into the night: cards and lines fade to nothing over the last 24pt (iPhone) or 40pt (iPad, Mac) at the map's sides and bottom. Never half a card. | Passes on iPhone and iPad (d0bb63f, shots/m1-map-regate2). The fade runs from the sidebar's and the inspector's edge, and only on edges the tree runs past: Wasted is crisp and whole at Fit, and Spring fades only on the sides that continue. Closes when the Mac is seen. |
| 3 | Go to Song, iPad without a keyboard | With the on-screen keyboard up the popover's search field is out of view and the first result is jammed against its top edge under "Before and After" (m0-mac2/ipad/ipad-go-to-song-spring). | The field stays pinned at the top and the list's height stops above the keyboard. Still current on 2026-12-02: the iPad popover keeps a fixed `.frame(width: 360, height: 440)` (GoToSong.swift:113). The height becomes flexible, `.frame(width: 360)` then `.frame(minHeight: 240, idealHeight: 440, maxHeight: 440)`, so when the keyboard shortens the popover the list gives way and the field stays under the title. If the popover still won't shrink, then with no hardware keyboard (`GCKeyboard.coalesced == nil`) Go to Song is the sheet, as on iPhone. Gate: the 11" iPad with the on-screen keyboard, the field and three whole rows in view. | 1.1 (the lead's polish lane, 2026-12-02) |
| 4 | Map, empty side, all three | "Nothing before this yet" floats in the sky with nothing to do; on the Mac a lone hero looks stranded (m0-mac2/proof/mac-rivers-fit). | A dashed slot the size of a node card where the first card would be, that adds one: "Add Before…" or "Add Next…". | Passes on iPhone and iPad (d0bb63f). A slot shows only when it's whole and clear of the fade, so portrait Rivers hides Add Before… rather than showing a sliver. Closes when the Mac is seen; the framing that's left is gap 12. |
| 5 | Song inspector, iPad and Mac | The header runs to four or five lines: "Wasted (feat. / Matthew Koma)", then on iPad "A Town Called Paradise / (Deluxe) · 2014" (m0-mac2/ipad/ipad-inspector). | The inspector uses the map's DisplayTitle: "Wasted", then "Tiësto, Matthew Koma". Title up to two lines, album and year on one line ending in an ellipsis. The iPhone page keeps the stored title, which fits one line there. | Next polish lane (a call for Nick: it changes an M0 spec line for the inspector only) |
| 6 | Map at Fit, iPad and Mac | A sparse song sits small in a big sky: Wasted's four cards fill a thin band through the middle at Fit's 1.0 cap, with most of the canvas empty (m0-mac2/map/mac-wasted). | Re-judge after four steps land. If still thin, Fit may go up to 1.2 on iPad and Mac when the whole tree fits. | Fixed on iPad: four steps fill the width, and Wasted's four cards span the detail column at 20pt margins (shots/m1-map-regate2/ipad-wasted). Closes if the Mac's walk agrees. |
| 8 | Drop overlay, iPad and Mac | The "Drop to open" panel lands on the dimmed focus card's art, so it reads as a panel tangled with a card (m0-mac2/shell/mac-drop-overlay). | The panel clearly on top: solid `surface2`, hairline and the focus card's shadow. Low; the scrim itself is a kept departure. | When the overlay is next touched |
| 9 | Drop overlay, iPad Library, light | The dashed rect's bottom edge runs through a row ("Avril Lavigne"; m0-final/shell/ipad-drop-overlay-library-light). | The rect ends in the gap between rows, or above the bottom inset. Minor under a scrim. | When the overlay is next touched |
| 10 | Network at Fit, iPhone | The leftmost labels (Open Hearts, Kein Kokain) start about 22pt from the edge, inside the 24pt fade: Fit frames the stars, not their labels (shots/m1-network-regate/phone-phone-network). | Fit's bounds include the placed labels, so the whole named sky sits clear of the fade. | Can follow (m1-network.md, Fit) |
| 11 | Map toolbar, iPhone | The capsule now takes its song's own width up to 134pt, centred (uncommitted MapScreen.swift, 04:26). That 134 comes from a fixed 104pt trailing group, and there's a 120pt floor. At AX5 the group measures 111pt (m1-gate/phone-transition-editor-ax5, the old build), so a capsule at the cap leaves under the bar's ~12pt and falls to the leading edge as "Was…". A short title stays centred, so at AX5 the capsule would change sides between songs. A 375pt phone hits the same floor. | The cap comes from the trailing group's measured frame (`onGeometryChange`), with no floor. The capsule's type stops at `.xxxLarge` and shows the Large Content Viewer, as a navigation title does, so it's centred at every size. | Can follow (m1-network.md, the switch) |

| 12 | Map at Fit, iPad portrait, an empty side whose slot can't show whole | I Follow Rivers with Add Before… hidden. Fit still counts the hidden slot, so the tree overflows, the focus goes to 42% and Add Next… sits at the 48pt overflow margin. The result is 108pt of empty sky left of the focus and 48pt right of the slot; the focus sits at 35% of the detail column (shots/m1-map-regate2/ipad-portrait-rivers). | Frame what shows. When Fit's placement leaves a slot less than whole, drop that slot from the bounds and fit again. The focus and Add Next… then fit whole at 1.0 and sit centred, about 23pt from the sidebar and the edge, crisp. | Can follow (`MapCamera.fit`; art director's call) |
| 14 | Set page, iPhone, AX5 | About 45pt of empty space between a song's badge row and its between line's chips (m1-gate/phone-set-page-ax5). It may come from the overflowing row. | The stacked between line starts 4pt under the song line, as at AX2 and AX3. | Re-check in the AX5 re-shoot after the chips wrap |
| 15 | Booth's band, iPhone | The lit line into Now's star runs under the start of Now's name on the band ("Paper Lanterns", build/gate-101/shots-fix3/phone-upnext.png, 2026-12-01). | A name on the band sits clear of every line, as the Star Map's labels do: the label pass counts every line it draws as an obstacle (the test NetworkLabels uses). Now's name tries under its star (as now), then under and to the trailing side, then over, and takes the first spot that crosses no line and no other name. Never smaller, never "…". Gate: the iPhone band at the default size and AX3, with Up Next on and off. | 1.1 (the lead's polish lane, 2026-12-02) |
| 17 | Booth's Mixed In, every device | As Up Next rises into Now, the options list slides up over the old Up Next's reason line: for about four frames "Last Tram Home" sits on "Should work: 125 to 123 BPM…" (the iPad App Preview, 21.00 to 21.12 s). | Words swap in sequence (art-bar.md rule 8): the old block fades out before the list moves into its place, or the list moves under a fade that's already done. In numbers: the old Up Next block is at 0 opacity by 0.15 s (BoothScreen's `swap` removal), and the list's move starts at 0.15 s; nothing reaches the old block's lines while any of them is still drawn. Gate: a frame-by-frame capture of Mixed In on iPhone and iPad, no two words overlapping in any frame. | 1.1 (the lead's polish lane, 2026-12-02) |
| 20 | Set page, iPhone, AX5 | At AX5 the bar holds the title menu and More, so iOS puts Booth and Edit both in More (the lead's verify, 500d7e6a, AccessibilityEvidenceTests.testSetEditMode). Booth is why the set was made (usability-2, 6), and it's out of sight. | Booth holds its place in the bar (`visibilityPriority` high); Edit goes into More, which is the system's own place for the occasional action. While editing, Booth already leaves the compact bar (SetPage.swift:228), so Done holds the bar with the same priority: Done is never in More (the 2026-11-24 finding). Gate: the 17 Pro at AX5, Booth in the bar; More, Edit; Done in the bar. **Amended the same morning:** priority can't make room. At AX5 the bar leaves about 139 pt right of the title, and More plus Booth with its word needs about 150. So at every accessibility size, Booth is its headphones glyph alone, as Booth's own bar already is (`barGlyphsOnly`, BoothScreen.swift:292). It's the same button with a label style, not a swapped view. VoiceOver and Voice Control say "Booth", and a long press shows "Booth" in the Large Content Viewer. Up to xxxLarge it keeps its word. Gate: xxxLarge (the word), AX1 and AX5 (the glyph beside More), the long press, More then Edit, Done in the bar. | 1.1 (the lead's polish lane, 2026-12-02) |
| 21 | Star Map with a long route lit, every device | A lit route names every stop whatever the room, so a long route in a dense sky stacks names on each other. Seen on the sky banner with a 23-stop route in a 45-song crate (build/video/episodes/sets/fred-again/raw-links.png and t-route-fit.png, 2026-12-02); Find a Path's own routes are usually short enough not to show it. The banner's Fit also lets names leave the picture ("Baby again.." cut at the right edge). | A route's stops go first through the normal label pass, in route order, then the rest: never two names overlapping (N12), and a stop that won't fit is left unnamed while its star stays lit. The picture's edge (less 24 pt) is an obstacle for the banner, as the view control is on the map. | 1.2; the banner's half sooner, as a Debug flag for the famous-set skies |

## For 1.2: the import done sheet fails the template test

Seen at the gap-7 re-shoot (1.1 candidate, 2026-12-02); in the sheet since 1.0 (ImportSheet.swift, 2026-11-15), so not a 1.1 regression:
- **A box round each count** (CountTile: a filled, hairlined rounded rectangle per tile), the list-of-boxes the template test fails. The counts as type instead: large numerals over their words, side by side on the night, no tiles.
- **Two filled buttons side by side**, Done (glass) and Show in Star Map (glass prominent). One filled control: Show in Star Map gold and full width, Done a plain text button under it.
- **"Show in Star Map" wraps to two lines at the default size** in its half-width button (N8: a label takes one line). Full width fixes it with the change above.

## For 1.1.1: Jot keeps what you type and what it finds in view at accessibility sizes

**Ships in 1.1.1**, a fast follow once 1.1 is live, not 1.2 (the lead, 2026-12-03): hiding the line being typed in at AX5 is too much to leave until January. The Larger Text accessibility label waits for it.

Found by the lead's iPad suite (ListenTests.testDenied's audit on the "Recently Added" header, 2026-12-03), shot the same night on the 1.1 candidate with the demo store (build/gate/jot-results-1.1 in the art director's worktree). In Jot since 1.0. At accessibility sizes the fields scroll (`HuggingScroll`, `layoutPriority(1)`), but they take all the height their content asks for, and the results get whatever is left. N30 (two songs and Save in seconds) fails wherever there's nothing left. **The iPhone is worse than the iPad**, because the keyboard takes half its screen:
- **iPhone 17 Pro, AX5, keyboard up, typing in From** (`phone-ax5-typed`): about 70 pt of results show above the keyboard, which is Gold Collar's title line and nothing more.
- **iPhone, AX5, typing in Into** (`phone-ax5-into`): From's chip, the arrow and the top of the word "Into" fill the room. Into's own line, the one being typed in, is under the keyboard, and so are the results. You can't see what you type.
- **iPhone, AX3, typing in Into** (`phone-ax3-into`): one title line of results.
- **iPad 11", landscape, AX5** (the lead's probe): no room at all. The results header lands at y 722.5, past the sheet's edge at 700.5. At AX3 the results get 120 pt.
- **iPad 11", portrait, AX5**: with the hint showing, the header and the top of one row (`ipad11-port-ax5-open`). Typing in From gives one row whole and the top of the next. Typing in Into gives one title and half an artist (`ipad11-port-ax5-into`).
- **iPad, portrait, AX3**: passes today, with the first row whole and the top of the next even under From's chip (`ipad11-port-ax3-into`).

**The rule.** At every size, three things share the sheet's height above the keyboard, in this order of claim:
1. **The field being typed in, or listening:** its label and its line are always in view. When focus or Listen moves to the other field (a tap, Return or Tab, or a typed "A > B" splitting), the fields scroll the least that shows that field's line. From's chip, the arrow, the hint, Listen's footnotes and the details scroll above or below it.
2. **The results' floor, whenever there are results:** their header (Recently Added, Best after, when one shows), the first result whole (title, artist, key and BPM, and in Into the line saying how it mixes), and the top of the next result, about one line. The floor gives way only to claim 1. On the iPhone at AX5 with the keyboard up, that can cost the peek at the next result, never the first result.
3. **The rest of the fields** get the remaining height and scroll in it, as they do now.

With no results (both songs in, so it's the rating and the note), there's no floor, and the fields take the whole sheet as today.

**Not two rows.** The lead suggested two rows, but at AX5 a result is about 200 pt (260 in Into), and the header is 75. Two rows would leave the iPhone's fields less than their own line. One whole result and the top of the next is the floor that still holds at AX5. Where there's room, as on the iPad in portrait at AX3, more rows show.

**Below accessibility sizes nothing changes:** the Large shots must match 1.1's. If one layout at every size gives that, because a scroll that hugs its content doesn't scroll when it fits, the `isAccessibilitySize` branch in `fieldsArea` can go. That's the same reason as the other branch removals on the 1.2 list. The Mac's fixed sheet doesn't change.

**How it's built is the builder's call, with two limits.** It's sized in the layout pass, as `HuggingScroll` is: one `Layout` over the fields' scroll and the results, with the floor from a `@ScaledMetric`, so a text-size change never meets a stale height. And it uses no `ViewThatFits` and no state round-trip through `onGeometryChange`. The fields' scroll indicator flashes once when the fields first clip (`scrollIndicatorsFlash(onAppear:)`), so it's clear they scroll. The results header stays a section header, as now.

**Gate**, on the 1.1.1 build, with the demo store and each frame beside its 1.1 twin in build/gate/jot-results-1.1:
- **iPhone 17 Pro with the on-screen keyboard:** AX5 open (Recently Added), AX5 typing in From (`-StarhopJot Gol`), AX5 typing in Into (`-StarhopJot "Glasshouse > Go"`), and AX3 typing in Into.
- **iPad 11" (starhop-ipad), portrait and landscape:** AX3 and AX5, each open, typing in From and typing in Into.
- **The tightest room:** landscape at AX5 with the on-screen keyboard (the hardware keyboard off), and the microphone refused at AX5 in landscape (ListenTests.testDenied's own attachment).
- **Large:** typing in From and in Into on both devices, unchanged.
- **Landscape on the iPad means turning the simulator** with the iOS Simulator tool. `-StarhopOrientation landscape` turned nothing on the iPad: all six of tonight's "landscape" frames came out portrait.
- **Passes when**, in every frame, the field being typed in shows its label and line, and the results show their header (when one shows) and the first result whole. In every frame but the iPhone's at AX5, the top of the next result shows too. Then `jotRecentHeaderPad` comes out of ListenTests, and its iPad audits pass without it.

### The gate, 2026-12-03 (the builder's 09b5ae27): two fixes, then a re-shoot

28 frames against 30 twins from 1.1. They're in the builder's worktree, agent-a71382f521226e1cb, under build/gate/jot-ax-1.1.1.

**What passes:**
- **Large on every device is unchanged.** The phone's three frames are pixel-identical below the status bar. On the iPad, the sheet is identical in all seven. What differs is the system's own keyboard shortcut bar at the bottom (open in one shot, folded in its twin) and a blinking cursor.
- **AX3 everywhere** shows both fields whole, two results whole on the sideways iPad, and the first whole with the top of the next in portrait.
- **The case that was broken passes.** On the sideways iPad at AX5 with the microphone refused, the results had 0 pt; now they show Recently Added, Afterparty Rules whole and the top of Weekender. The iPhone at AX5 typing in Into had its line under the keyboard; now it's in view.
- **The builder's three departures are accepted:**
  1. **The `isAccessibilitySize` branch stays.** One scroll at every size made the audit read the heard pair's key and Mashup as partial Dynamic Type, and below AX1 the fields are 1.1's stack.
  2. **The active field is measured with a hidden copy of itself** inside `FieldsOverResults`, never drawn and hidden from accessibility.
  3. **Once both songs land, the fields scroll back to From.**

**Fix 1: the fields rest on whole pieces, and nothing of them shows under the title bar.** The fields scroll the least that shows the active field (`proxy.scrollTo(field)` with no anchor), so whatever sits above or below it is left cut:
- **Under the title bar:** From's chip shows under "Jot a Transition", its title a ghost in the bar's edge effect and its artist and key below it (`ipad11-land-ax5-into`, `ipad11-port-ax5-into`). On the phone at AX3, "9A 124" sits under ✕ (`phone-ax3-into`), and at AX5 the swap arrows ghost under Save (`phone-ax5-into`).
- **At the bottom of the fields:** Into's label with no line under it (`ipad11-land-ax5-open`, `ipad11-port-ax5-open`), and the top of the swap arrows (`phone-ax5-typed`).

The amendment to claim 3: **when the fields can't show whole beside the results' floor, the fields' window is the active field's block alone.** It's scrolled so that block's label is the window's top line, and the results take the height the window doesn't. Anything else in the fields is a scroll away and never half in view. The fields' scroll also clips at its own top edge, so nothing of it draws under the title bar. How (`.clipped()` on the scroll, or whatever holds) is the builder's call.

**Fix 2: the active field's block includes its footnote.** Listen's note with Try Again or Open Settings, and Matched by Shazam with Apple Music, belong to the field, so they're part of claim 1, and the measured copy measures them. On the sideways iPad at AX5 with the microphone refused, "Open Settings" is cut under the hairline (`ipad11-land-ax5-denied`). On the phone at AX5 the whole refusal is out of view (`phone-ax5-denied`), even though the note says why Listen failed and the button is the fix. When the block and the floor can't both fit, the block wins, as claim 1 says. On the phone at AX5 with the microphone refused, that leaves the results little more than their header. That's right: typing clears the note, and the results come back.

**The ruling the builder asked for: on the iPhone at AX5 with the keyboard up, the first result may run under the keyboard.** With Jot open, Afterparty Rules wraps to two lines and the result is 84 pt too tall for what's left. Typing in Into, the "how it mixes" line is 44 pt too much. The keyboard is translucent, and the list runs on under it as every iOS list does. The title and artist are above it, and they're what you pick by. No special case: dropping the mix line or the header at AX5 on the phone would be another view swapped on a size, which is what the 1.2 list removes. So on the phone at AX5, the pass condition is the first result's title and artist above the keyboard. Everywhere else the first result is whole. JotAccessibilitySizeTests asserts that instead of an expected failure.

**Waived:**
- **The sideways iPad with the on-screen keyboard.** The simulators have the hardware keyboard on, and the phone's keyboard frames run the same logic. It goes on the device walk list.
- **The indicator flash,** which still frames can't show.

**Re-shoot after the fixes:**
- **Every AX5 frame**, on both devices and in both orientations, with the microphone refused on both devices.
- **AX3 typing in Into**, on both.
- **Large**, which must stay identical.
- **The tests** add two checks: no fields element's frame reaches above the fields' top edge, and Open Settings is hittable in the refused frames.

### The second gate, 2026-12-03 (the builder's ba7ea56f): passes

The re-shoot is in the same place, with last round's frames in build/gate/prev-09b5ae27 and the 1.1 twins in 1.1/. Each frame was checked beside both.

- **Fix 1 holds.** No frame shows any part of the fields under the title bar or at their clip edge. Where the fields can't show whole, the window is the active field's block alone, with its label the top line. That covers every AX5 frame on both devices and in both orientations, and Into at AX3 on both. Where both fields fit, as on the sideways iPad at AX3, they show whole, as before. Into's window has about 12 pt more air above its label than From's, because the space between the fields belongs to Into's block. That's air, not a fragment, so it stays.
- **Fix 2 holds.** The refusal's note and Open Settings are in the block on both devices.
- **Large is unchanged.** The phone's three frames are pixel-identical. On the iPad, the sheet is identical in all seven but for the cursor. Outside the sheet, the system keyboard bar differs, and in two of the 1.1 twins the Library's search field was caught mid-animation.
- **The builder's two new departures are accepted.**
  1. The scroll sits half a point below the bar instead of being clipped, because a clip made ListenTests' audits fail on clippings they couldn't name.
  2. The fields scroll again once a focus change lands, because on the sideways iPad at AX3 a layout change mid-scroll had left the block 2.5 pt off.

**The three frames the lead flagged are the block winning, as claim 1 says.**
1. **`phone-ax5-denied`.** The block takes 371 of the 407 pt above the keyboard. The results' 34 pt is only the header's top padding, so Recently Added sits under the keyboard's glass. That goes further than the first gate expected ("little more than their header"), but the note says why Listen failed and Open Settings fixes it. Typing clears the note and brings the results back. The 34 pt is blank, not a fragment. Passes.
2. **`ipad11-land-ax5-denied`.** The block takes 320 pt. The results show Recently Added and Afterparty Rules' title and artist, and its key and BPM line is cut at the sheet's bottom. That's the list's own scrolling edge, as at Large. "The first result whole" holds only where the block leaves room for it. Passes.
3. **`phone-ax5-open`.** Joni Kessler's baseline is 0.7 pt above the keyboard's suggestion strip. That meets the ruling by a hair, and JotAccessibilitySizeTests now holds it there. Passes.

**The pass condition, amended.** Where the active field's block, footnote included, leaves less room than the floor, the results get what's left, even if that's nothing above the keyboard. Everywhere else, the condition in the Gate list above holds.

**Tests, from the builder's run.**
- JotAccessibilitySizeTests passes 4 of 4 and ListenTests 8 of 8, on both devices. That includes the first gate's checks, a bottom-edge check and the phone-AX5 ruling, in place of the expected failure.
- `jotRecentHeaderPad` is gone from ListenTests.
- Verify passed in the default mode at ba7ea56f.

**Still waived:** the sideways iPad with the on-screen keyboard, which goes on the device walk, and the indicator flash.

Ready to merge for 1.1.1.

## For 1.1.1: imports end on Open Set, and Paste Notes and Read Screenshots make sets

### The gate, 2026-12-05 (the builder's 164c344c): three fixes and a re-shoot, then it passes

There are 66 frames, in build/gate/1.1.1-funnel/ in worktree agent-a249270a476893579: phone and iPad, Large and AX3.

**What passes:**
- Every import's done page ends on Open Set, the gold button, trailing. Done leads at its own width in ink1.
- At accessibility sizes, Open Set goes above Done at full width.
- The plans come 1.2 s after the first songs are in, on the set page Open Set opened. So they follow the payoff, and they no longer cover the empty map after Not Now.
- The review page's Make a set from these songs: the switch works, and turning it on with Free's one set used brings up "Make your second set."
- A set with no saved links looks right in the Sets list and on its page (the store-art check, 2026-12-03).
- The builder's three departures are accepted:
  1. Open Set takes the gold button's place instead of adding a third button.
  2. Done and Open Set are one Layout (DoneAndGoldLayout). The ViewThatFits version is out, since it failed the audit and broke "Open Set" onto two lines.
  3. Done is ink1 beside the gold. Two gold words read as two primaries.
- The new strings are approved: "Open Set", "Make a set from these songs", "Notes, %@" and "Screenshots, %@".

**The calls:**
1. **An import that made several sets: Open Set opens the first set's page,** as proposed. That way the button keeps one label and one meaning, and Back is one tap from the rest. One condition: the import's sets sit at the top of the Sets list and the iPad sidebar *in the order the import made them*. Today they're reversed (Close Out, Peak Time, Warm Up), so Back from Warm Up lands on a list where Warm Up is third (`several-sets-list`). Give the first set the newest stamp, or sort an import's sets by their own order.
2. **A set made from notes or screenshots is "Notes, Dec 3" or "Screenshots, Dec 3",** made unique as shared sets are ("Notes, Dec 3 2"), as proposed. It names where the set came from and when, in the app's own word for the feature (N4). A first song's title would read as a song in Sets, Booth and share cards.
3. **Read Screenshots' unfound rows stay ideas and stay out of the set,** as today. A set holds songs you have, and an idea in Booth would be a stop with nothing to play. But the set mustn't quietly differ from the screenshot: when any rows stay ideas, the done page says how many, in its own line ("2 stayed ideas"). If the page already counts ideas, that's enough.

**Fixes before it passes:**
1. **On iPad, the set page's toolbar is missing after Open Set** from a file import, Paste Notes and onboarding: no Booth, no Edit, no pencil or inspector, and no menu on the title (`ipad-funnel-file-set`, `ipad-funnel-paste-set`, `ipad-onboarding-set-page`, and its AX3 frame). From Apple Music, several sets, a backup and Read Screenshots it's there. Re-shoot those three after a longer settle. If it's still missing, the page was pushed while the sheet was going, and it has to come up whole. Booth and Edit are how the set is used.
2. **On the sideways iPad at AX3, the backup's done card cuts Done at its bottom edge** (`ipad-funnel-backup-done-ax3`). Open Set above Done pushed Done past the card. Both buttons must show whole, pinned as the other done pages pin them or with the card scrolling to them. On the phone at AX3 it's fine.
3. **At AX3, the Apple Music done page's "Made a set: …" line truncates in the middle** ("Made a set…Night Drive", `phone-funnel-applemusic-done-ax3`), so the set's name is the part that's lost. That name is what Open Set opens. At accessibility sizes, let the line wrap as the file import's lines do ("5 songs already in your library."). Below them it stays one line (N8).

**To confirm, not fix:**
- `screenshots-done` leads with "4 new songs" at Large and "Saved 3 transitions" at AX3 on both devices. I read those as two runs, with Link Them in Order off and then on. If they were the same input, it's a bug.
- On the phone, the Apple Music set's page shows ⋯ where the other set pages show Edit (`phone-funnel-applemusic-set`). Confirm that's the playlist set's own toolbar.
- The plans frames show Monthly at $4.99. That's the StoreKit test configuration, and the price moves to $7.99 today, so the configuration should follow before the next shots.

**Re-shoot after the fixes:** the four iPad set pages above, the backup done card at AX3 on the sideways iPad, the Apple Music done page at AX3 on both devices, and `several-sets-list` on both.

### The re-gate, 2026-12-05 (the builder's 40038910): passes, with one change shot before the merge

All 66 frames were re-shot.
- **Fix 1 holds.** Every iPad set page Open Set reaches has its full bar: Booth, Edit, the pencil, the inspector and the title menu. It was a real bug: the page was pushed while the import's sheet was still leaving. Open Set now opens the set from the sheet's own dismiss.
- **Fix 2 holds.** On the sideways iPad at AX3, the backup card pins Open Set and Done under its scroll, both whole, under a hairline like the other done bars.
- **Fix 3 holds.** "Made a set: Late Night Drive" wraps at AX3 on the phone and fits one line on the iPad. Below accessibility sizes it stays one line (N8).
- **The several-sets condition is met.** Back from the first set lands on Warm Up, Peak Time, Close Out, then Friday at Kiln, in the import's order, in the list and the sidebar.
- **The ideas line is in.** "3 new songs / Made a set: Screenshots, Dec 5 / 1 idea". The Large and AX3 screenshots-done frames were two inputs, as I read them: rows kept through their menus, then Link Them in Order.
- The plans show Monthly at $7.99. They now wait for the set page instead of landing under the leaving sheet.
- The phone's ⋯ on the Apple Music set page is iOS 26.5 folding the trailing buttons for a long title.

**The call: on iOS 26 iPhones, Edit always lives in the title menu, and Booth always keeps the bar.** That's the builder's lean, and I agree. Booth is how a set gets played, and the flow What's New leads with ("Screenshots, Dec 5") folded Booth into ⋯. Edit already moves to the title menu above Large, so this makes one steady rule instead of one that depends on the name's length. **Widened the same day to every iPhone:** iOS 27 folds Booth too when the title is long (27.2: "Screenshots, Dec 5" put Booth inside ⋯), so the rule is compact width and not editing. iPad at full width and the Mac keep Edit in the bar.

**Shot before the merge:**
- On an iOS 26 phone at Large: the set pages of "Screenshots, Dec 5", "Notes, Dec 5", "Late Night Drive" and the longest name the rule can make ("Screenshots, Dec 25 2"). Each has Booth in the bar, and one has its title menu open with Edit in it.
- One iOS 27 set page, unchanged.

**The bar frames pass (the builder's b8175ab2).**
- On iOS 26.5 and 27.2 at Large, all four names show Back, the title and Booth.
- The title menu reads Edit, Rename, Duplicate, Share, Delete Set, with Booth beside it.
- Show Welcome over a library that has songs no longer offers "Explore a Sample Sky", whose tap did nothing (N24). Page 4 shows the five ways in and Not Now (`bar-welcome-replay`). A first launch keeps the row.
- **The funnel passes for 1.1.1.**

## Closed or dropped (2026-12-02, for the lead's 1.1 polish lane)

- **2, the Mac sidebar under the night: passes.** Built at 2681525a (the sidebar on `nightNavy`); the Mac audit shows one night across the window (shots/audit-map/mac-sky-links, 2026-11-28). The iPad keeps `surface1` under its glass, as desk 2026-11-17-whole-app item 10 settled.
- **7, the import sheet's footnote: built** at ef9ce380 (the facts centred under the headline). No shot of the done sheet since, so it's on the re-shoot list below.
- **13, light-mode key colours on the set page: dropped.** The app is dark everywhere (N7, `preferredColorScheme(.dark)`), rows.md 2 took out the rail and the between gradient, and the Sets list's key strip only ever draws on the night, where `KeyPalette.base` is the right colour. The widgets and the Live Activity draw keys with `scheme: .dark` too.
- **19, the empty map in iPhone landscape: passes.** Built at de28f84c and gated on 2026-12-01.

## To re-shoot at the next walk

- ~~The backup import's done sheet (gap 7), on the phone: the facts centred under the headline.~~ **Passes at the 1.1 candidate (8ae71af5), 2026-12-02:** "44 songs with BPM and key. 18 songs already in your library." centred under the counts; the AX5 file name breaks at its hyphen and dots, never inside a word (rc-11 build/storeshots/gap7/).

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

## The Booth gate (2026-12-02): 17 passes, 15 with one change

At main 7860d984, from the builder's gate (booth-11 worktree, build/gate-booth-11/: the App Preview's booth-mix take recorded frame by frame, and the band at the default size and AX3).

- **17, Mixed In: passes.** No two words overlap in any frame: 77 on the phone, 74 on the iPad. The old Now, Up Next and options fade where they stand. The sheet is empty for about 40 ms on the phone and 50 on the iPad, which reads as a cut, not a blink. Then the new Now rises from Up Next's place, the list moves up, and "Pick what's next" comes last. The App Previews keep their take; the four frames of overlap at 21 s aren't worth a re-record.
- **15, the band's names: passes on the route and the planned hop, with one change to how a spot is chosen.** No name crosses either line at the default size or AX3. The knockout stays: the options' lines (and the gold hop) are cut 3 pt round a name, as the Wheel cuts round its codes. The stray dust under a name stays hidden too. What changes:
  - **Choose the spot that cuts least.** Today the name takes the first spot clear of the route and the planned hop, in order. Instead, of the spots clear of the route, the planned hop, the other name and the band's bottom 12 pt, take the one that covers no option's star and cuts the least line length, with ties going in the present order. At the default size, "Golden Mile" over its star cuts nearly all of the dashed line to the far option, leaving a stub at its star.
  - **An option's star is never hidden** while there's a spot that doesn't cover it. Only the night's own dust goes under a name freely. At AX3 with Up Next on, two options' stars (under "Lanterns" and under "Golden Mile") went undrawn, so the band showed six of the list's eight options. Covering one is the last resort, when every spot covers one.
  - Gate: the same four band shots, plus the gold hop mid-Mixed In.
- **Also for 1.1, the same family:**
  - **Picking an option after a mix.** The new Up Next comes in over "Pick what's next" as it fades, and that happens on nearly every pick of the night. Use 17's order: "Pick what's next" is gone by 0.15 s, then Up Next comes in.
  - **Stars over Now's title.** The band's stars and lines slide over the top of Now's title during the camera move, and at rest dust touches its capitals. The band's sky (stars and lines, not the names) fades to nothing over its bottom 24 pt, as the Star Map's edges fade (gap 1), so nothing of the sky touches the cue sheet's type, moving or still.
- **The re-gate at main c04980bd: passes, 15 and 17 with both follow-ons.**
  - All eight options show in all four band shots, and no name crosses the route or the planned hop. The gold hop runs whole mid-Mixed In.
  - The band's sky fades out above the cue sheet, at rest and mid-move, so nothing touches Now's title.
  - A pick after a mix is clean in all 32 frames: "Pick what's next" and the old options are gone by 0.15 s, then Up Next lifts in. Mixed In is still clean.
  - **Golden Mile's tie stands:** over its star, ties in the present order. The stub left at the far option's star lines up with the rest of its line, so the line reads as passing behind the name, as it would on a printed map. No new tie-break.
  - **The two-line fallback stays.** It's the Star Map's "two lines before none" (map-larger-text.md): a whole name on two lines, clear of every option, beats hiding one. The order is one line clear, then two lines clear, then covering an option as the last resort.
  - 15 and 17 close.

## polish-11 gate (2026-12-02, at main 17bd1db6)

- **3, Go to Song on iPad: passes.** With the on-screen keyboard up, the field sits under the title and four whole results show above the keyboard. Closes.
- **20, the set page's bar: passes on iOS 26.5, with the iOS 26 change accepted.** On iOS 26 the bar folds every trailing button into More once they don't all fit, Booth included, and visibilityPriority doesn't exist there. So from xLarge up on iPhone, Edit is the first item in the title's menu, above Rename; Booth holds the bar alone; while editing, Done takes its place. At the default size nothing changes.
  - The title's menu is the set's own menu (Rename, Duplicate, Share, Delete), so Edit belongs there.
  - Done stays visible the whole time you're editing.
  - **Booth keeps its word at AX5:** the bar caps its own type, and with More gone the word fits. That beats the glyph. VoiceOver, Voice Control and the Large Content Viewer all say "Booth".
  - Closes once the same test (`GateShotsFinal.testSetPageBarAtLargeSizes`, xLarge to AX5, plus a `-done`) has run on `starhop-shots`, the iPhone 17 Pro on iOS 27.2, where most people are now, and looks the same. If iOS 27's bar keeps Booth and Edit both, the default-size layout may hold further up there; either is fine, as long as nothing goes into More.
- **20 closes (2026-12-02):** the same test passed on iOS 27.2 (starhop-shots, polish-11's build/gate-polish-11-27/). It looks the same as 26.5: Booth's word up to AX5, Edit first in the title's menu, Done in the bar while editing. The glyph rule never fired in the bar on either version (the bar caps its type, so Booth stays word-wide), and it's deleted at main 0130581f. Booth shows its word at every size, and the Large Content Viewer stays. This supersedes the row's glyph amendment above.
- **For the 1.2 density pass (whole-names.md):** the iPad sidebar's set names at accessibility sizes ("Lon…" at AX5).

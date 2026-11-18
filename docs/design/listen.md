# Listen (Shazam capture)

**Ruling: Listen lives in Jot, as a button in each empty song slot. A Listen control and quick action open Jot already listening.** At a party you hear A, tap Listen; you hear it go into B, tap Listen again. Both slots fill, the pair saves as Heard, and Jot stays open on B for the next one. It's Jot with ears, not a second capture flow: one place to save a transition, whether you typed it, picked it or heard it.

For the 5pm build. Sources:
- docs/spec/product.md, 1.1: "Shazam capture".
- docs/spec/legal.md: Apple Music links, the logo, the microphone string.
- docs/research/companion-direction.md: party capture, then Listen in Booth later.
- `JotSheet.swift`.

## Where it lives

| Entry | What it does | Platforms |
|---|---|---|
| **Jot's slots** | Each empty slot, From and Into, has a Listen button at its trailing edge. | iPhone, iPad, Mac (with a microphone) |
| **Listen control** | Opens Jot with From already listening. In Control Center, on the Lock Screen's corners and on the Action button. It's the party: phone out, one press. | iPhone, iPad |
| **Home Screen quick action** | "Listen", after Jot and Booth. The same as the control. | iPhone, iPad |
| **`starhop://listen`** | The link the control and quick action open. | all |

**Not:** a Listen button on the Star Map, in Booth (Later, per the spec), or a separate full-screen "party mode". Jot already has the hop, the chips and Save. A second screen would be a second way to do the same thing.

## The Listen button

- **Glyph:** `shazam.logo`, Apple's own symbol. It's the button everyone already knows for "what's this song". The legal rules allow the Shazam logo if it's Apple's artwork, and the SF Symbol is.
- **Look:** 20pt in `ink`, trailing in the slot, in a 44 by 44 hit area. Not gold: Save is the sheet's gold.
- **VoiceOver:** "Listen with Shazam". `.help` on the Mac.
- **Hidden** while the slot has a song in it (the chip's ✕ brings the field and the button back), and on a Mac with no microphone.
- **Typing** in the slot keeps the button. Tapping it clears what was typed and listens.

## States of a slot

```
 idle         │ From  Song or artist                  (S) │   (S) = shazam.logo
 listening    │ From  ≋ Listening…                  Stop │   border goldText 60%
 matched      │ From  [art] Ritual · Tiësto  [2B] 115  ✕ │   the Jot chip
              │   (S) Matched by Shazam      Apple Music ↗│   footnote, ink2
 no match     │ From  Song or artist                  (S) │
              │   Shazam couldn't name it. DJ edits and   │   footnote, ink2
              │   pitched mixes often don't match.        │
              │   Try Again                               │   goldText link
```

**Listening**
- The slot's text becomes "Listening…" in `ink`, after `waveform` with the system's `.variableColor.iterative` effect. That's the one thing that moves, and only while the microphone is live. Nothing moves at rest.
- **Reduce Motion:** the waveform holds still.
- **Stop** (trailing, `ink2`) ends listening and puts the slot back as it was.
- The border is `goldText` at 60%, as focus draws it. The other slot dims to 50% and can't be tapped until this one ends.
- **Gives up after 20 seconds** with the no-match state. ShazamKit usually answers in 3 to 10.
- **VoiceOver** says "Listening" when it starts.

**Matched**
- The slot fills with Jot's own chip: art, title, artist, key and BPM.
- **Which song the chip shows:**
  - the library's song, matched by Apple Music ID, then ISRC, then title and artist through `NoteMatching`;
  - otherwise the catalog song, added to the library on Save, as Jot's "Add …" rows are today.
- **A footnote under the slot,** 13pt `ink2`:
  - `shazam.logo` and "Matched by Shazam";
  - trailing, "Apple Music ↗", a link to the song in Apple Music. This is required for every match that's in Apple Music (DPLA 3.3.6(E)). A match with no Apple Music ID gets no link.
- **Feedback:** a `.success` haptic. VoiceOver: "Matched Ritual by Tiësto".
- **Focus moves on.** From matched with Into empty: Into's Listen button gets focus, and Into's slot prompt reads "Listen for the next song". Into matched: the sheet is ready to save.
- **Wrong song:** the chip's ✕ clears it, and Listen or typing tries again. Shazam names the record, not the edit, so the person is the judge.

**The same song again** (Into matches what From already holds, because the DJ hasn't mixed yet):
- Don't fill Into. The footnote says "Still Ritual. Listen again once the next song is in."
- Into stays as it was, with Listen ready.

**No match:**
- The slot returns to its field.
- The footnote says it plainly, as the spec asks: "Shazam couldn't name it. DJ edits and pitched mixes often don't match." Then "Try Again", a `goldText` link that listens again.
- The field takes focus, so typing what you think it was is the other way on.

**No internet** (ShazamKit needs it):
- Footnote: "Listening needs the internet. Type the song instead."
- The field takes focus.

**Microphone not allowed:**
- The system asks the first time, with the purpose string below.
- **Denied:** tapping Listen shows "Starhop can't listen without the microphone." with "Open Settings", a `goldText` link to the app's page in Settings. Nothing listens.

## Saving

- **Both songs from Listen:** the pair saves as **Heard**. Under the hop, where the chips sit, a line says `ear` "Saves as Heard", 13pt `ink2`, so it's never a surprise.
- **One song heard, one typed or picked:** it saves as Jot saves today, as an Idea. Heard means you heard this exact hop happen.
- **The note is pre-filled,** "Heard Nov 18", in the field's placeholder style until the person types. It's saved as the note if left. Heard pairs are worth dating, because the date is the party.
- **Flames** stay at none. You didn't play it.

**After saving a heard pair, Jot stays open for the next one.** This is the magic of it at a party. Save shows its checkmark (as now). Then, with Booth's Mixed In motion (0.4s spring; a crossfade with Reduce Motion):
- Into slides up into From.
- Into empties, with "Listen for the next song" as its prompt.
- A, then B, then C saves A to B, then B to C, without leaving the sheet.
- ✕ closes it, as always.

A pair that wasn't heard closes the sheet on Save, as today.

## Does Heard need its own look?

**No.** Dashed plus `ear` is right and enough:
- **Dashed** is the map's "not tried by you", and a heard pair isn't. You heard someone else do it.
- **The ear** separates it from an Idea everywhere status shows: the map, set rows, transition rows.
- A new colour or weight would make it louder than a tried line, and it's worth less than one.

The dated note ("Heard Nov 18") carries where it came from.

## The microphone purpose string (DRAFT)

`NSMicrophoneUsageDescription`: "Starhop listens only when you tap Listen, to name the song that's playing. The sound isn't saved."

## Strings (new, DRAFT)

| Key | English |
|---|---|
| `listen.button` | Listen |
| `listen.button.spoken` | Listen with Shazam |
| `listen.listening` | Listening… |
| `listen.stop` | Stop |
| `listen.matched` | Matched by Shazam |
| `listen.appleMusic` | Apple Music |
| `listen.spokenMatched` | Matched %1$@ by %2$@ |
| `listen.same` | Still %@. Listen again once the next song is in. |
| `listen.noMatch` | Shazam couldn't name it. DJ edits and pitched mixes often don't match. |
| `listen.tryAgain` | Try Again |
| `listen.offline` | Listening needs the internet. Type the song instead. |
| `listen.denied` | Starhop can't listen without the microphone. |
| `listen.openSettings` | Open Settings |
| `listen.nextPrompt` | Listen for the next song |
| `listen.savesAsHeard` | Saves as Heard |
| `listen.heardNote` | Heard %@ (the date, `.abbreviated` month and day) |
| `listen.control` | Listen |
| `listen.control.description` | Name the song that's playing and start a transition. |

## What the gate checks

The simulator has no microphone, so the gate needs a debug flag that feeds a canned result (`-StarhopListen match:<title>`, `nomatch`, `offline`, `denied`, `same`). Shots on starhop-phone and starhop-ipad:
1. Jot idle, with Listen in both slots.
2. From listening.
3. From matched, with the footnote and Apple Music link, and Into prompting "Listen for the next song".
4. Both matched: "Saves as Heard" and the dated note.
5. After Save: B moved up into From.
6. No match, offline, denied and same, one shot each.
7. AX L: the footnote wraps, and nothing in the slot truncates the Listen button away.
8. Then on a real iPhone by hand: one real match from a speaker.

## Later

- **Listen inside Booth** (a button that names what's playing and offers it as Now). Per the spec, not continuous: two tracks blending in a loud booth won't match reliably.
- **Continuous listening** at a party, saving each change it hears. It needs a background audio session and a way to review a night's captures. Later.

## The gate, 2026-11-18 14:20

**Pass, with one fix before the 5pm build.** Branch `worktree-agent-af6fe21e2a3aa5126` at 2c4a603. Shots are in that worktree's `build/shots/listen/`.

**What passed, on starhop-phone and starhop-ipad:**
- **Idle:** `shazam.logo` in `ink` at the trailing edge of both empty slots. No gold apart from Save.
- **Listening:**
  - the waveform, "Listening…" and Stop, inside the 60% `goldText` border;
  - Into and the results dim and can't be tapped.
- **Matched:**
  - Jot's chip, then the footnote: "Matched by Shazam" in `ink2` and "Apple Music ↗" at the trailing edge;
  - Into prompts "Listen for the next song".
- **Both matched:**
  - "Saves as Heard" with the ear, under the band and the percentage;
  - each song has its own footnote;
  - the note reads "Heard Nov 18" in placeholder style;
  - no flames.

  The line turns solid in the key colours as soon as both songs are in. That's how Jot already shows a full pair, whatever it saves as, so it's right here too.
- **After Save:** Saving Up is in From with its footnote, and Into is empty and listening for the next song.
- **The other states:**
  - **Same:** "Still 3am…" under Into, and Into stays empty.
  - **No match:** the plain sentence, then Try Again in `goldText`.
  - **Offline:** its own sentence.
  - **Denied:** its sentence, then Open Settings.

**The agent's two calls, both accepted:**
1. **"Apple Music ↗" gets a real 44pt target,** so Into moves down by about that much once From matches. The link is required, so it must be easy to tap, and the move comes with a match, when the sheet is already changing.
2. **"Open System Settings" on the Mac** (`listen.openSystemSettings`). That's what macOS calls it.

**Fix before 5pm: the matched footnote at accessibility sizes** (`phone-listen-axl.png`).
- **What's wrong:**
  - On iPhone, "Apple Music ↗" is squeezed into one letter per line down the side of the sheet.
  - On iPad it breaks as "Apple ↗ / Music".
- **The fix:**
  - At accessibility sizes (`dynamicTypeSize.isAccessibilitySize`), stack the footnote, leading-aligned: "Matched by Shazam" on one line, with "Apple Music ↗" under it.
  - Below accessibility sizes, keep the row as it is.
  - At every size, the link's words stay together: `.lineLimit(1)` plus `.fixedSize()` on "Apple Music" and its arrow.
  - Switching layout at the accessibility sizes is Apple's own pattern. If the audit flags the switch, accept the finding.

**To check by hand, not a fix:** the code puts focus in the field after a no-match or offline result, but neither shot shows focus or the keyboard. It's probably when the shots were taken. Check it once by hand.

**Known issues, not Listen's to fix (follow-ups):**
- **Jot's chips at accessibility sizes:** "Rit…" and "Tiës…". Jot's chips need the same treatment: the title and artist wrap before they're cut. *Done at cb56624, gated below.*
- **iPad:** the contrast finding on the last result rows. It already failed on main. *Not a defect, gated below.*

**Not shot:** the Listen quick action on the Home Screen. Also still due by hand: one real match from a speaker on a real iPhone.

**Re-check, 15:55: the fix passes** at 87cff88.
- At accessibility sizes the footnote stacks on iPhone and iPad, with "Apple Music ↗" whole on its own line.
- The hand check found a real bug: focus never landed after a no-match or offline result. That's fixed too, and the no-match shot now shows From focused with the keyboard up.

## The gate, Jot's chips at accessibility sizes, 2026-11-18 16:30

**Pass,** at cb56624, for tomorrow's build.

**What passed:**
- **The chips:** at accessibility sizes the art, key badge and ✕ take the top row, and the title and artist get the field's whole width below it and wrap: "Ritual / Tiësto, Jonas Blue & Rita Ora". Nothing is cut, on iPhone or iPad.
- **Below accessibility sizes,** nothing changes.

**Scrolling at AX L: accepted.** With both songs heard, the flames and the note sit below the fold, and the fields scroll. That's how large text should behave.
- Save stays in the header, always in reach.
- The dated note saves as it is if it's left alone.
- No one needs to scroll to save a heard pair.

**The iPad contrast finding: not a defect,** as the agent reads it.
- The row it flags is laid out below the sheet's bottom edge, so the audit is measuring the dimmed Library behind it.
- Keeping the narrow known issue is right.

**Seen in passing, no action:** the iPad shots show "Sync: … / Pending: … / Last error: …" under "iCloud sync is off" in the sidebar. That's `SyncDebugLines`, which only Debug builds have (`#if DEBUG`), so TestFlight never shows it.

**Not shot:** AX5, the largest size. The chips' layout is the same from AX1 up, so AX L stands for it. Look once by hand on a phone.

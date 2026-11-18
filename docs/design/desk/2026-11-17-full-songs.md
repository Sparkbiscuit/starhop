# Full songs and the player bar (ce0220c)

**Verdict: passes.** One should-fix: the iPhone bar still shows rows through it. Shots: `build/verify/fullsongs/routes/`, from main, on iPhone and iPad, preview and full-song states (the stand-in player), plus the cue row and a set with Ritual playing.

## What works

- **The full-song bar keeps the preview bar's height.** The title and artists share one line, then the elapsed time, the scrubber and the time left in monospaced digits. It reads at a glance, and nothing jumps when a preview becomes a full song.
- **The gold scrubber is right.** The preview's progress line was already gold, so playback progress stays gold. The knob is the one gold point on the bar.
- **iPad (item 6): fixed.** The tinted capsule stays legible over the table; the rows under it no longer read through.
- **"Play Ritual from 1:52"** sits as the last row of Cue Points in goldText with a play glyph (iPad inspector). It's the right place: the cue and the way to hear it, together.
- **In a set,** the playing row's art carries the gold pause badge, so the bar and the list agree.

## Should fix

**1. The iPhone bar (the tab bar's accessory) still lets rows through.** Over the Library, "Sammy Virji & Skepta" reads through "Tiësto, Matthew Koma"; over a set, "Cops & Robbers" reads through "Ritual". The accessory's own glass is lighter than the capsule's, so the night tint at 0.72 isn't enough there (`NowPlayingBar.swift:55`). Use `Color.nightNavy.opacity(0.9)` for the accessory only, and leave the capsule at 0.72, which works. The test: nothing under the bar should be readable as words.

## Not seen

- **The set's Share ▸ Apple Music Playlist,** since the shot can't open a menu. Send a frame of the open menu and of what follows it (the name sheet, the done state), and I'll gate them.
- **The iPhone cue row:** the iPhone editor opens at the top, so the Cue Points section is off screen. The iPad shot covers the design; a phone frame scrolled to Cue Points would confirm the row fits at 393pt with a long title ("Play Pretty Fly (For a White Guy) from 1:52" should wrap, not truncate).
- The "0:00" placeholder on Out is still item 8, for the copy pass.

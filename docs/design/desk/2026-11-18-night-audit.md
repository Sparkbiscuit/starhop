# Night audit, 2026-11-18

Nick's ask for the night: audit, polish and refine what's there before M3. The largest part is visual.

**Shots:**
- iPhone and iPad: 16 screens each, then rounds at AX5, XXXL and Increase Contrast. They're in `.claude/worktrees/ad-polish/build/audit*/`.
- The Mac: 14 of 16 screens, behind the lead's window guard (90d269c). The two Star Map routes failed.

**The verdict:** at default sizes the app is at the bar on iPhone and iPad. What fell short was at accessibility sizes, plus three small points of grammar and consistency.

## Landed (main, 6eea239, batches 1 to 6, each verified in shots)

1. **The transition page's hop line** follows the map: dashed for idea and heard, solid for tested and played, and it updates with Status.
2. **Find a Path's actions** stay at the sheet's foot (`safeAreaBar`). On iPad, Save as Chain was below the fold. At accessibility sizes they scroll with the path instead.
3. **The iPhone Star Map's** search and More take the gold, like every other bar.
4. **At AX5 the Song page, the iPad inspector and Find a Path ran wider than the screen.**
   - The cause was `MixBandBadge`, held to one line at full width.
   - It now wraps in a rounded rectangle.
   - Find a Path stacks its picker, chips, buttons and ends.
5. **Booth:**
   - Its estimate goes under the key and BPM at accessibility sizes.
   - Its type stops at AX3, which is the size it was gated at. Past that the screen ran off its right edge.
6. **Paste Notes** stacks its buttons and keeps its hints whole. A set row's length takes two lines.
7. **A selected iPad row's key badge** takes a 10% fill. On `surface3` the A keys were at 4.35 to 4.45:1; every key is now at least 4.85:1.
8. **Try Next on the Song page** shows its whole reason at accessibility sizes.

**Not defects:**
- Library in light mode shows dark. That's by design (`preferredColorScheme(.dark)`).
- The iPad table's play badges are at their designed 40%.
- The table's BPM cells as "small hit regions": the row is the target.
- The empty state at AX5 already scrolls to its buttons.

## The Mac, for the morning

1. **System blue in three places,** where every other screen is night and gold:
   - the Library table's selected row;
   - the transition page's Status segments ("Idea");
   - Find a Path's Songs Between ("Any").

   The iPad draws a selection in `surface3` and a selected segment in glass. On the Mac:
   - set the selected segment to `surface3`, with `ink` words;
   - the table's focused selection can keep the accent, as Mac tables do, but the accent should be the app's own. Check `AccentColor` for the Mac: a gold row would need `goldInk` words, so prefer `surface3` with `ink`, as on iPad.

   To design and shoot in the morning, with Nick awake.
2. **Paste Notes on the Mac:** a small glyph sits at the text box's top-left, at the caret. Probably the system's Writing Tools or AutoFill button. Find out which, and hide it if it's AutoFill.
3. **Not shot:** the Mac's Star Map (both routes failed), and Booth, which opens its own window, which the route doesn't capture.

## Still open from earlier gates

- The Fits token gets the same ✕ as Couldn't Read, so the Library's two filters match (analyzer-states gate).
- The whole-app audit's 6 (the player bar), 8 (the copy pass) and 15 (the finder chart, later).

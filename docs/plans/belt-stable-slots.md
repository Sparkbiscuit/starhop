# The belt: stable places

From the map fixes (audit item 6). The art director chose stable places, and they're built: nothing in the belt
moves at rest. Please check it in shots, above all a library that's still finding keys.

## Before

All Songs puts every unlinked song in a belt round the constellations (`NetworkLayout.beltPlaces`). The belt
was packed with no gaps, in key order clockwise from just past 6 o'clock (7A, 7B ... 6B), with the songs that
have no key together at 6 o'clock.

Packed and in order meant a key found moved a lot of stars. The found song left the no-key group for its key's
group, so every star between those two places shifted one slot, and the no-key group closed up behind it. In a
test belt of 200 songs that was about 64 stars per key found. The stopgap held belt changes while the library
found keys and rearranged the belt once every 30 seconds.

## What's built

The belt keeps slack, as the Wheel's no-key cluster does. The order round the belt is unchanged.

1. **Slack in each key group.** Each key's group takes its count rounded up to a whole four slots
   (`NetworkLayout.beltGroupStep`). Its songs fill it from its leading end in the order their keys were found
   (a key set by hand on a song with none found counts from when the song came in), so the spare slots sit at
   its trailing, clockwise end. A key found takes its group's next spare slot, and no other keyed star moves.
   A key set by hand lands among its group's songs by that date, so the few after it in that group step along
   one slot.
2. **A looser no-key group.** The songs with no key take slots at most 75% full (`beltNoKeyLoad`), sized from a
   ladder about a quarter apart (`beltNoKeySlots`). Each takes the slot its ID hashes to, else the next its ID
   hashes to that's free. A song leaving frees one slot; at most a few songs that had wanted it step in, and
   usually none.
3. **The 30-second hold as a backstop.** When a group outgrows its slots, or the no-key group steps down a
   size, the belt has a different number of slots and every star takes a new place. While the library is
   finding keys that waits, and the belt rearranges once when the work stops or every 30 seconds
   (`NetworkModel.holdBelt`). A key found that moves only its own star (and up to six strays) shows at once.
   With the library idle, a key set by hand shows at once either way.

`NetworkLayoutTests.beltIsStable` finds 160 keys one at a time in a belt of 200: no keyed star moves on a key
found unless the belt is laid out anew, and the typical no-key stray count is at most one.

## What to look at

- Small gaps at the end of each key group: at most 3 slots, about 1.5 on average.
- A visibly looser no-key group, like the Wheel's cluster. Right after an import, when nothing has a key yet,
  that's the whole belt.
- The belt still rearranges now and then, when a group fills up or the no-key group gets smaller: about one key
  found in four in a growing group. During a long key-finding run that's the 30-second rhythm, as before.

# The belt: stable places, for the art director

For the art director, from the map fixes on 2026-11-24 (audit item 6). Nothing here is built. It needs your
call, because it changes how the belt looks.

## What happens now

All Songs puts every unlinked song in a belt round the constellations (`NetworkLayout.beltPlaces`). The belt
is packed with no gaps, in key order clockwise from just past 6 o'clock (7A, 7B ... 6B), with the songs that
have no key together at 6 o'clock.

Packed and in order means a key found moves a lot of stars. The found song leaves the no-key group for its
key's group, so every star between those two places shifts one slot to make room, and the no-key group closes
up behind it. That's about half the belt on average, every time: up to about 850 stars at 2,000 songs, and
about 120 in Nick's library (240 unlinked songs). Better maths can't fix it. Any packed, ordered belt has to
shift the stars between the two places.

What ships tonight: while the library finds keys, a belt-only change waits. The belt rearranges once when the
work stops, or every 30 seconds while it goes on (`NetworkModel.holdBelt`). The found star takes its key's
colour at once and moves with the rest. The Wheel isn't affected: its no-key cluster is already stable.

## The stable version, if you want it

The only way to have a key found move one star is slack: empty slots the belt can grow into without pushing
its neighbours along. The Wheel's no-key cluster already works like this. It fills its slots to at most 60%,
and a song takes the slot its ID hashes to.

For the belt it would be:

1. **Slack in each key group.** Each key's arc is rounded up to a whole number of slots in fours, say. A key
   found goes into its group's spare slot, and nothing else moves. Only when a group fills up does it grow by
   four, and the groups past it shift once.
2. **A looser no-key group.** It's filled to about 75%, each song in the slot its ID hashes to (as the Wheel's
   cluster does), so a song leaving takes nothing with it. It gets smaller in steps, not one slot at a time.

What it costs to look at:
- Small gaps at the end of each key group: at most 3 slots, about 1.5 on average. Over Nick's 24 groups of
  about 10 songs, that's about one slot in seven empty.
- A visibly looser no-key group, like the Wheel's cluster. Right after an import, when nothing has a key yet,
  that's the whole belt.
- The belt would still shift now and then, when a group fills up or the no-key group gets smaller.

My view: the batching that ships keeps the packed look and is enough for now. The gaps might even read as
groups, but that's your call, not mine.

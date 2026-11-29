# The App Store's other features: product pages, purchase art, retention, tests, events

Written 2026-11-28 by the art director, for Nick's ask (20:20) to use "all their features". This covers the art and the frame orders. The App Store Connect work is the lead's, and the words in the tables are the store's captions (screenshots.md) unless marked new. Everything here keeps visual-system.md's look: real screens on the night sky, the gold hop line, New York Bold captions, and no bezels, hands, glows, stickers or prices.

## Custom product pages (three)

Custom pages exist for iPhone and iPad. Each has its own screenshots, its own App Preview, its own promotional text, a URL and (since 2025) keywords that can show it in search. Transitions and Harmonic mixing are as in screenshots.md. The third is new.

### 1. Transitions (social, clubs, creators)

As screenshots.md has it: frames 7, 1, 5, 9, 4, 6. The App Preview is the main one (video.md), which opens on the map and has Jot at bar 13. iPad: 8 Paste Notes, 1, 5, 4, 3.

### 2. Harmonic mixing (search: key, Camelot, BPM)

As screenshots.md has it, with two frames still to shoot (add them to `Tools/storeshots/shots.txt`):
- **Try Next close up:** Glasshouse's Song page scrolled so Try Next fills the screen, each row with its band and reason. `phone|h3-trynext|9|-StarhopSong Glasshouse -StarhopSongScroll sections`, scrolled to Try Next. If `sections` doesn't land there, add a `trynext` value.
- **The set with the key line:** "Friday at Kiln" scrolled to the flow chart so the key line runs the full width. `phone|h4-setkeys|9|-StarhopSet "Friday at Kiln"` plus whatever scroll puts the chart at the top.

The App Preview is the main one; a Keys-first 15-second cut can come after launch. iPad: 6 Keys, 7 the Library, 3 the set, 2 the route.

### 3. Booth (new: working DJs, mobile and wedding DJs)

- **For:** DJs who play out every weekend and take requests. The pitch is the live screen: what to play next, and the way to the request.
- **Where to link it:** emails to working DJs and mobile-DJ groups, the Booth short video, and the support page's Booth section.
- **Promotional text (151 of 170, new):**

  ```text
  Booth keeps your next mix on screen mid-set: what you know works, what could, and the way to any request. Big type for a dark booth, one tap to mix in.
  ```

- **Frames (iPhone):**

  | # | Screen | Caption | Shot |
  |---|---|---|---|
  | 1 | Booth mid-night (the default set's frame 4) | Know your next mix, mid-set (Pro) | `04-booth` |
  | 2 | Booth with a request three hops away and its route line under Up Next (new) | Take a request, see the way (Pro) | `phone\|b2-request\|14\|-StarhopBooth "Everything After" -StarhopBoothRequest "Velvet Static" -StarhopBoothClock "11:41 PM"` (portrait; the site's landscape frame shows the same thing) |
  | 3 | One Song (frame 5) | See where every song leads | `05-onesong` |
  | 4 | The set and its flow chart (frame 6) | Plan the set, check every mix | `06-set` |
  | 5 | Booth's End sheet: the night's constellation and Save as a Set (new, after group E's fix) | Save the night as a set (Pro) | `phone\|b5-end\|14\|-StarhopBooth "Friday at Kiln" -StarhopBoothMixed 4 -StarhopBoothSheet end -StarhopBoothClock "1:52 AM"` |
  | 6 | Jot (frame 7) | Save a transition in seconds | `07-jot` |

- **iPad:** 4 Booth (portrait), then the same request frame on iPad, the route, the set.
- **App Preview:** the main one; its hinge is Booth.
- **Keywords:** the marketing agent picks them, each keyword on one page only. Suggestions: request, live, club, wedding, mobile, party, booth.
- **Deep link:** none for 1.0.

## Promoted in-app purchases (1024 × 1024)

The App Store can show a purchase on the product page and in search, with its own image. Apple asks for 1024 × 1024, PNG or JPEG, RGB, flattened with no transparency, and square corners (the store rounds them). The image mustn't be the app icon or a screenshot, so these are drawn, not shot. **No text in the image:** the store sets the purchase's name and description beside it.

The three plans as three lengths of a journey on the same sky (night `#060911`, a faint star field at 18% to 40% in key colours, seeded):

| Purchase | The picture | Promote? |
|---|---|---|
| **Pro Yearly** | **One turn of the wheel.** Twelve stars in a ring, one at each Camelot position, each in its minor key's colour (12 months, 12 keys). The gold hop line runs once around through all twelve, starting and ending at the top star, with a filled gold eight-point star at the centre. The ring is 70% of the canvas. | Yes |
| **Pro Lifetime** | **The spiral that keeps going.** The gold eight-point star at the centre; the hop line spirals out from it through 24 stars (the 12 minors close in, the 12 majors further out, in their colours) and leaves the canvas at the lower right, so it never ends. | Yes |
| Pro Monthly | **One hop.** Two stars in adjacent key colours and one gold arc between them, the second star gold. | Only if a third slot is wanted |

- The two must read apart at 60pt: a ring against a spiral. They mustn't read as the Rose Window icon: dots and a line, never panes.
- Line weight is 3.2% of the canvas, with round caps. The centre star is 22% across, its inner points at 45%, as the store star is.
- I render them with a Swift ImageRenderer script (`docs/marketing/store/iap/iap.swift`, output beside it), and gate them at 1024 and at 60pt.

## Retention messaging (when someone cancels)

Apple's Retention Messaging API puts a message of ours in the cancel flow of subscription settings: a header, body text and an optional image, and it can suggest another plan. **Lead, please read the image size and character limits off App Store Connect or the API docs,** and check whether a default message can be set without a live server (Starhop has none). Until then the copy below is kept short, and the image is composed so a square or a 16:9 crop of the centre both work.

| Who | Header (new) | Body (new) | Suggest |
|---|---|---|---|
| Everyone (the default) | Everything you made stays yours (31) | Cancel, and your transitions, sets and notes stay in Starhop, ready to play and edit. Booth, paths and sync pause when your period ends. (136) | nothing |
| Monthly subscribers | Yearly costs about half (23) | Yearly costs about half of paying by the month, with everything in Pro. Switch now and keep Booth, paths and sync. (114) | Pro Yearly |

- No guilt and no countdowns: the true thing (nothing is lost) is the strongest argument. Both lines are checked against the app: lapsed users keep everything visible, playable, editable and deletable (sprint plan, Free and Pro).
- **The image:** the person's map waiting. A small constellation of seven stars in key colours joined by the hop lines in their key colours (the Star Map's language), on night, centred, with nothing gold. The gold belongs to buying, not leaving. Same render script as the purchase art.
- **Win-back offers** (App Store Connect, for lapsed subscribers) are the other half of this. The price is Nick's call. If he wants one, the Yearly plan at the student price for the first year is the obvious mirror of Offer A. The lead checks whether ASC asks for art; if it does, use the Yearly ring.

## Product Page Optimization (after launch)

There's one test at a time, up to three treatments against the original, run until App Store Connect shows 90% confidence or for 90 days. Starhop is niche, so expect weeks. Start the first one when the page has two weeks of traffic.

1. **The first frame** (screenshots, iPhone and iPad), as soon as there are two weeks of traffic:
   - Original: 1 Your transitions, mapped (the sky).
   - A: the route first (frame 2 moved to the front), "Find the way to any request (Pro)". The request is the reason to pay; does it pull harder than the picture?
   - B: Booth first (frame 4 to the front). For the working DJ.
   - Keep everything after the first frame in its original order, so only the first frame differs.
2. **The icon**, in the first update, since an icon treatment has to ship inside the app as an alternate icon:
   - Original: the shipping icon (Nick's pick at 10:00).
   - A: the strongest runner-up from icon.md's final three. Gilded Sky if the Rose Window ships, the Rose Window if it doesn't. The question: does the hop read better than the wheel at search size?
3. **The preview's poster frame**, if the preview tests well: the route lit (the original) against Booth at the drop (bar 7 of video.md).

## The first in-app event (not tonight)

This is for the Major Update event in launch-plan.md, for whichever update ships first: iCloud Sync Arrives or Share a Set. The art carries **no text or logos** (Apple's rule; the store sets the name and descriptions over it). There are two media, each an image or a 15 to 30 second video:

| Media | Size | Keep clear |
|---|---|---|
| Event card | 1920 × 1080 (16:9) | The bottom 30% and the left 40% stay quiet (stars only), for the store's text |
| Event details page | 1080 × 1920 (9:16) | The bottom 35% stays quiet |

- **iCloud Sync Arrives:** the same constellation of seven stars drawn three times, large, middle and small (a Mac, an iPad and an iPhone suggested by scale only, never by device shapes), left to right. The gold hop line runs through all three in one stroke. As video: the line draws on and each constellation lights as it arrives, 12 seconds, looped.
- **Share a Set:** "Friday at Kiln" as a constellation, drawn on one side of the frame, and the gold line carrying a copy of it across to the other side, where it lights up star by star.
- Both are drawn from the demo library with the Star Map's renderer, like the sky banner. I spec the frames when the update's scope is final.

## Who makes what

| Item | Maker | When |
|---|---|---|
| Booth page frames b2 and b5, Harmonic frames h3 and h4 | the store-shots agent, after group E | The 09:00 reshoot |
| Custom pages in App Store Connect (frames, text, keywords) | the lead | After the reshoot |
| Purchase images (Yearly, Lifetime) and the retention image | me | Before 04:00 if the gates are quiet, else with the reshoot |
| Retention messages in App Store Connect or through the API | the lead | Once the limits are read |
| The PPO tests | the lead | After launch |
| The event art | me | When the update's scope is final |

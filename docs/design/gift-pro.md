# Give a Friend Two Weeks of Pro

**For 1.1.** Written 2026-12-01, late night, by the art director. Art director's calls; Nick may overrule. The offer is Apple's offer code DJFRIEND (Nick's yes, 2026-12-01): two weeks of Starhop Pro Monthly free, then $4.99 a month, redeemed on Apple's own sheet, which shows the price and terms before anyone confirms.

## Where it's offered

Quietly, in the two places a person looks at Starhop itself, and for everyone, free or Pro: a free person who likes it can bring the friend who'll pay.
1. **About** (AboutView, AboutPanel on the Mac): a row under the plan line (`about.plan.*`), in the same type as Support and Privacy Policy: `gift.title` "Give a Friend Two Weeks of Pro", with `gift` as its glyph.
2. **The Mac's Starhop menu,** after About Starhop: "Give a Friend Two Weeks of Pro", a submenu of the sharing services (SwiftUI draws a ShareLink in a menu that way), so no ellipsis. If it ever draws as one item that opens the share picker, it takes the "…".

Not on the Plans sheet (it's where the person decides for themself, and a second offer there muddles the first), not on the share card's menu (a card shares a set, not an ad), and never as a prompt, banner or badge.

## The share

The row opens the system share sheet with **text and the link, no picture**: an image of an offer is an ad, and the link is what the friend needs.
- **The message:** `gift.message` "Two weeks of Starhop Pro, free. It maps the mixes you know and finds the way to any request:" and the redeem link, `https://apps.apple.com/redeem?ctx=offercodes&id=6835251078&code=DJFRIEND`.
- **The preview** (`SharePreview`): `gift.preview` "Two Weeks of Starhop Pro" with the app icon.
- **When the offer ends** (its end date in App Store Connect, one constant beside the code), the row and the menu item go; nothing in the app ever shows a code that no longer works.

## Words (new)

| Key | English | Comment |
|---|---|---|
| gift.title | Give a Friend Two Weeks of Pro | About's row, and the Mac's Starhop menu (a submenu of sharing services there, so no ellipsis). Opens the share sheet with the offer's link. |
| gift.message | Two weeks of Starhop Pro, free. It maps the mixes you know and finds the way to any request: | The text shared with the offer's redeem link, which follows. |
| gift.preview | Two Weeks of Starhop Pro | The share sheet's preview title, beside the app icon. |

## Checking it

About on the phone, the iPad and the Mac (free and Pro), the Mac's menu, and the share sheet's preview; the row gone after the end date (a Debug flag to set today's date past it).

## The gate (2026-12-01, night)

Passed at main 061cf60, on the demo store (ad-m3/build/gate-11/shots):
- **iPhone 17 Pro and 6.9":** Pro, Free, the offer ended, and AX XL, where it wraps whole.
- **iPad 13" and 11".**
- **The Mac:** Settings › About (Pro, Free, ended) and the About panel (Pro, Free).

The row is its own card under the plan, in Support's type, its glyph quiet in `ink3`. The menu is the one change: no ellipsis on a submenu (above).


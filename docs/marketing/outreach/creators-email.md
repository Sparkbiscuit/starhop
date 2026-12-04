# Creator email, v2

The wave 1 template for plan move 5 (Dec 3; replaces the Nov 28 version). One email per creator, filled in from creators.md. Each goes out only after Nick has read that exact email in full and said yes. Silence isn't a yes. The filled-in emails, with their addresses, are kept outside the repo for his review.

## The email

**Subject:** A free year of Starhop Pro

> Hi [first name],
> I'm Nick, a college student learning to DJ. [One true line about their post, from creators.md.]
> I built Starhop, an app for iPhone and iPad where you save the transitions that worked and check whether two songs should mix before you try them. [MAC]
> Here's a free year of Pro for you: [YEAR CODE], or tap [YEAR REDEEM LINK]. It renews at $29.99 after the year unless you turn it off.
> [CODE] gives your followers two weeks free, then $14.99 for their first year (in the app: the More menu in the Library, then Redeem Code, or [REDEEM LINK]).
> Keys come from 30-second previews unless you import from your DJ software, so treat them as a good guess.
> If you post about it, please say in the video that you got the year free, and use whatever label your platform asks for.
> [APP LINK]
> Best,
> Nick

**[MAC], Nick's pick while Mac 1.0 is in review.** Pick once; the 9to5Mac pitch uses the same words.
- (a) Nothing. iPhone and iPad only.
- (b) "A Mac version is in App Review."
- (c) Change "iPhone and iPad" to "iPhone, iPad and Mac", which is what the press kit says now. Only once Mac 1.0 is live on the Mac App Store: today the App Store page says "Designed for iPad. Not verified for macOS."

(a) or (b) means the press kit's "iPhone, iPad and Mac" line changes to match in the Dec 5 deploy, before anything goes.

## The brackets

- **[One true line]:** the post in creators.md, said plainly ("Saw your week 38 mashup, ..."). Nick watches the post before he sends, since the line says he saw it.
- **[YEAR CODE] and [YEAR REDEEM LINK]:** one Creator year code (a free year of Pro, one use, expires June 1, 2027) from creator-year-50.csv in Nick's Documents ("Starhop private/offer-codes"), and its redeem link. Fill in "given to" and the date there. Never paste a code into the repo.
- **[CODE] and [REDEEM LINK]:** the creator's own follower code on STUDENT's terms, which the lead makes on Dec 5. None exist yet. The link is Apple's redeem page, `https://apps.apple.com/redeem?ctx=offercodes&id=6835251078&code=[CODE]`. Make each follower code with intro-offer stacking on, as STUDENT is, and check it with asc.py offer-codes before any email goes. If a code doesn't stack, cut "two weeks free, then" from that email.
- **[APP LINK]:** the creator short link from the Dec 5 site deploy, to the Beginners custom page, with one campaign token per creator (`creator-[name]`). It isn't live yet.

## Before it goes

- **The two free weeks depend on the lead's STUDENT check.** The follower codes copy STUDENT's terms. On Dec 3 the lead found that STUDENT stacks with the two-week intro offer, so new subscribers get the two weeks first (main 84e56765). Someone who has had Pro before gets the $14.99 year without the free weeks. If that check changes, cut "two weeks free, then" here and on the site.
- **Where Redeem Code is.** iPhone and iPad have no Settings screen. The path is the Library's More menu, then Redeem Code; it's also on the plans sheet. On the Mac it's in the Starhop menu.
- **UK creators** (@djkeoni, @shelecta): "It renews at £29.99" and "then £14.99 for their first year". The lead confirms the follower code's UK price and that both codes work in the UK storefront.
- **Sender:** Nick's pick, one answer for every wave 1 email and the 9to5Mac pitch. (1) The mirror Gmail: operations.md and push.md row 8 say agents send approved outreach from it, after his yes. (2) His own address: he sends each one himself.
- **No ask to post,** no script, no revenue share, no review request.
- **Business contact only:** an address the creator shows in their bio or on a page their bio links to, with no captcha. Never a personal address, and no addresses in the repo.

## If they reply

- Thank them and answer what they asked, in Nick's words.
- If they want more to work with, the press kit (christoforakis.com/starhop/press/) has screenshots and the icon.
- No reply: one follow-up per creator in the Dec 19 batch, read in full first, then stop.

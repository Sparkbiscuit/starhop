# Web copy

The words for christoforakis.com/starhop (track E builds the pages; the art director sets the look). The landing page is first, then the support page. The privacy policy and terms are their own job and aren't here.

## Rules for the site

- **Images:** the Star Map (art-free: songs are key-colored stars), the app icon, and frames from a demo library or with album art blurred. Album art from Apple Music can't be used in marketing without the rights-holders' okay (App Review 4.5.2(ii)), and the website counts as marketing even though App Store screenshots don't.
- **App Store badge:** Apple's own "Download on the App Store" artwork, unaltered, one per layout, below the main message. Link it with `ct=web` (playbook/operations.md, Campaign links and offer codes).
- **Smart App Banner:** in the landing and support pages' `<head>`:
  ```html
  <meta name="apple-itunes-app" content="app-id=6835251078">
  ```
- **No song audio or video with song audio** on the page.
- Words are short and plain, with no em or en dashes; the message is plan.md, section 3 (the Nov 28 brand voice is in archive/strategy.md, history only).

## Landing page: christoforakis.com/starhop/

### Head

| Tag | Text | Count |
|---|---|---|
| `<title>` | Starhop: the DJ transition map for iPhone, iPad and Mac | 55 |
| Meta description | Starhop remembers every transition that works and shows you where to go next. Save mixes, see your library as a star map, and route to any request. | 147 |
| `og:title` | Starhop: your transitions, mapped | 33 |
| `og:description` | Save the mixes that work, see where they lead, and find the way to any request. For iPhone, iPad and Mac. | 105 |
| `og:image` | 1200 x 630: the Star Map in Links on night navy, the icon and "Your transitions, mapped." No album art | |
| `og:type` | website | |
| `twitter:card` | summary_large_image | |

### Hero

> # Your transitions, mapped.
> Starhop remembers every transition that works and shows you where to go next. For iPhone, iPad and Mac.
>
> [App Store badge]  Free to start
>
> *Image: the Star Map in Links, a star selected with its nameplate.*

### Section 1: Save what works

> ## Save a transition in seconds
> Type "Ritual > Saving Up" and both songs fill in. Jot from the app, a widget, Control Center, the Action button, Siri or ⌘N.
>
> **Listen.** Hear a great mix out? Tap Listen for each song and Shazam names them.
>
> **Paste Notes.** Paste the transitions from your notes app. Starhop finds the songs, the links and your 🔥 ratings.
>
> *Image: Jot a Transition with both songs filled.*

### Section 2: See where it leads

> ## Your library as a night sky
> The Star Map shows every song as a star. **Keys** lays them around the key wheel, **Links** draws the transitions you've saved, and **One Song** shows what comes before and after any song.
>
> **Try Next** suggests what should mix next, with a plain reason, like 126 to 128 BPM, 8A to 9A, energy up 1.
>
> *Image: the Star Map in Keys, the nebula wheel.*

### Section 3: Get to any request

> ## They asked for a song you weren't planning
> Type it into Booth and Starhop finds a way there from what's playing, proven mixes first. Booth keeps the type big and the screen on, shows your notes on every next song, and sits on your iPhone's Lock Screen. **Pro**
>
> **Find a Path** does the same between any two songs, so you can plan the jump from house to the singalong before the night. **Pro**
>
> *Image: Booth with a route to a request, covers blurred.*

### Section 4: BPM and key on every song

> ## BPM and key on every song
> Read for you from your DJ app, your music files or Starhop's own reading, and each value says where it came from. Wrong? Tap it and fix it, or use Tap Tempo. Every key shows as a Camelot code in its own color.

### Section 5: Plan the set

> ## Plan the set, check every mix
> Put songs in the order you'll play them, and Starhop checks every transition between them: saved, or how well it should work. A flow chart shows energy, BPM and key across the night.
>
> *Image: a set page with the flow chart.*

### Section 6: Works with what you have

> ## Starhop plans. Your DJ app plays.
> Starhop never touches your audio. It brings in what you already have and hands the set back.
>
> - **In:** Apple Music search and playlists, your djay library on the Mac, rekordbox collections (XML), playlists exported from Spotify (CSV), music files and your notes.
> - **Out:** an Apple Music playlist, free, for DJ apps that read Apple Music. Or a set sheet, CSV, M3U8 or rekordbox XML with Pro.
> - **Everywhere:** iPhone, iPad and Mac, with one purchase. `[if sync ships]` iCloud sync keeps your library on every device.
>
> *Small print under the list:* djay is a trademark of Algoriddim, rekordbox of AlphaTheta and Spotify of Spotify AB. Starhop isn't affiliated with any of them.

### Section 7: Pricing

> ## Free to start. Fair after that.
>
> **Free**
> 20 transitions, one set or chain, the Star Map, BPM and key on every song, Try Next, and every Apple Music feature.
>
> **Starhop Pro**
> Unlimited transitions, sets and chains, Find a Path, Booth, the flow chart for every set and exports. `[if sync ships]` Plus iCloud sync.
> **$29.99 a year** with two weeks free · $7.99 a month · $79.99 once
>
> **Students:** two weeks free, then $14.99 for your first year with code **STUDENTDJ**.
>
> If Pro ends, nothing's locked. Your library stays visible, playable and exportable.
>
> [App Store badge]

The yearly price is the biggest price on the card, billed amount first. Prices are US; other stores set their own.

### Section 8: Made by a DJ

> ## Made by a DJ
> Starhop is made by Nick Christoforakis, a college DJ who built the tool he wanted. `[Nick to check]`
>
> The name comes from stargazing: you find a faint star by hopping from bright ones you know. Your proven transitions are the bright stars.

### FAQ

> **Is Starhop a DJ app?**
> No. It's a planner that works beside the DJ app you already use. It never plays sets, mixes or touches audio.
>
> **Which DJ apps does it work with?**
> Any. Starhop imports from djay on the Mac and from rekordbox collections, and it hands sets back as an Apple Music playlist or as rekordbox XML, M3U8 or CSV files.
>
> **Do I need Apple Music?**
> No. It helps: Starhop can search Apple Music, bring in your playlists and play previews, and subscribers can play full songs. Every Apple Music feature is free. Without it, bring songs in from files, a rekordbox collection, a CSV or your notes.
>
> **How does Starhop know BPM and key?**
> From your DJ app or music files when they have them, or by reading the songs itself. Each value shows where it came from, and you can fix any of them in a tap.
>
> **What's free?**
> 20 transitions, one set or chain, the Star Map, BPM and key, Try Next and every Apple Music feature. Pro adds unlimited transitions and sets, Find a Path, Booth, the flow chart for every set and exports.
>
> **What happens if I stop paying?**
> Nothing gets locked. Your library stays visible, playable, editable and exportable. You just can't add past the free limits.
>
> **Do I pay separately on iPhone, iPad and Mac?**
> No. Buy Pro once and it works on all three with the same Apple Account.
>
> **Is there a student discount?**
> Yes: code STUDENTDJ gives two weeks of Pro free, then $14.99 for your first year. Your DJ club may have its own code.
>
> **What does Starhop collect?**
> Nothing. No account, no ads, no tracking. Your library stays on your device`[if sync ships: and in your own iCloud]`.

### Footer

> Support · Privacy · Terms
> © 2026 Nicholas Christoforakis

## Support page: christoforakis.com/starhop/support/

### Head

| Tag | Text | Count |
|---|---|---|
| `<title>` | Support: Starhop | 16 |
| Meta description | Help with Starhop: getting songs in, BPM and key, Listen, exports, Pro and your library. | 88 |

### Top of the page

> # Starhop support
> Something not working, or something you wish it did? Email support@christoforakis.com and Nick will get back to you.

### Getting songs in

> **How do I get my songs in?**
> Open Add Songs. Search Apple Music, bring in Apple Music playlists (as songs or as a set), paste your notes, or import a file: a rekordbox collection (XML), a CSV playlist, music files or a Starhop backup. On the Mac, Import from djay brings in your djay library. You can also drop files onto the window on iPad and Mac.
>
> **What can I paste into Paste Notes?**
> Your notes as they are. One transition per line, with > between songs: "Ritual > Saving Up". A line that starts with > carries on from the line before. "x", "vs" or "/" between two songs makes a mashup, and each 🔥 rates the link. Songs can be "Title - Artist" or "Artist - Title". Starhop shows what it found before anything saves, and marks anything it's unsure of with "Check this one".
>
> **How do I save a transition quickly?**
> Tap + (Jot a Transition) and type "Song A > Song B". Jot is also on the Home Screen and Lock Screen widgets, in Control Center, on the Action button and in Siri, and on iPad and Mac it's ⌘N.

### BPM and key

> **Where do BPM and key come from?**
> Most trusted first: what you set yourself, your DJ app (djay, a rekordbox collection, or the tags DJ software writes into your files), Starhop's read of a whole music file, a file's plain tags, and last, Starhop's own estimate. The Song page shows each value's source under it.
>
> **A BPM or key looks wrong. How do I fix it?**
> On the Song page, tap Key, BPM or Energy and pick the right value, or use Tap Tempo and tap along with the beat. Use the Estimate puts Starhop's own reading back.
>
> **The BPM is double or half what it should be.**
> Set your Tempo Range: in the Library's More menu on iPhone and iPad, or in Settings on the Mac. Tempos Starhop reads fold into that range. BPMs from your DJ app and your own edits stay as they are.
>
> **A song has no BPM.**
> Some songs have no steady beat for Starhop to read, and some have no preview or music file to read from. Tap BPM and use Tap Tempo.
>
> **Starhop says a music file is copy-protected.**
> Some older purchased files are protected, so Starhop can't read them. Nothing's wrong with the file; set its BPM and key by hand.

### Listen

> **Listen didn't name the song.**
> Shazam often can't match DJ edits, pitched songs or two songs blending, so Listen when one song is playing on its own. Listen needs the internet and the microphone; if you turned the microphone off, turn it back on for Starhop in Settings.

### Apple Music and your DJ app

> **Do I need Apple Music?**
> No, but it helps with matching songs, previews and artwork. Full songs need an Apple Music subscription. Every Apple Music feature in Starhop is free.
>
> **Saving a set to Apple Music didn't work.**
> Allow Apple Music for Starhop in Settings, and turn on Sync Library (Settings, then Music). Then try again. Songs that aren't on Apple Music are left out of the playlist.
>
> **How do I import from djay?**
> On the Mac, choose Add, then Import from djay. Starhop reads a copy of the djay library in your Music folder, with djay's BPM and key, and never changes djay's files. Starhop isn't affiliated with djay or Algoriddim.
>
> **How do I get a rekordbox collection to import?**
> In rekordbox, choose File, then Export Collection in xml format. Open that file in Starhop. Its playlists can become sets, and its history can become transitions you choose to keep. Starhop isn't affiliated with rekordbox or AlphaTheta.
>
> **How do I get a set into my DJ app?**
> On the set, tap Share. Apple Music Playlist is free, and appears in DJ apps that read Apple Music. Set Sheet, Spreadsheet (CSV), Playlist (M3U8) and rekordbox (XML) come with Pro.

### Starhop Pro

> **What's free and what's Pro?**
> Free: 20 transitions, one set or chain, the Star Map, BPM and key, Try Next and every Apple Music feature. Pro: unlimited transitions, sets and chains, Find a Path, Booth, the flow chart for every set and exports`[if sync ships: , and iCloud sync]`.
>
> **How do I redeem a code?**
> In Starhop, open Starhop Pro and tap Redeem Code, then type the code. Or open the code's link on your iPhone, iPad or Mac.
>
> **I bought Pro, but Starhop doesn't show it.**
> Open Starhop Pro and tap Restore Purchases, signed in with the Apple Account you bought it with.
>
> **How do I cancel?**
> On iPhone or iPad: Settings, your name, Subscriptions, Starhop. On the Mac: the App Store, your name, Account Settings, Subscriptions. Pro stays on until the end of the period you paid for.
>
> **What happens when Pro ends?**
> Nothing's locked. Everything stays visible, playable, editable and exportable. You can't add past the free limits until you're under them or on Pro again`[if sync ships: , and sync pauses]`.
>
> **Do I need to buy Pro again on another device?**
> No. Pro works on iPhone, iPad and Mac with the same Apple Account.

### Your library

> **Where is my library kept?**
> On your device`[if sync ships: , and in your own iCloud if you turn on sync]`. Starhop has no account and no server, and we can't see your library.
>
> **How do I back up my library?**
> Use Back Up Library in the Library's menu (on the Mac, also in the File menu). It saves everything as one file, free, always. To restore, open it from Add Songs, Open a Starhop Backup.
>
> `[if sync ships]` **How does iCloud sync work?** Turn it on in Starhop Pro. Your songs, transitions, sets and notes sync through your own iCloud account to every device signed in to it.
>
> **Does Starhop collect any data?**
> No. No account, no ads, no analytics, no tracking.

### Still stuck?

> Email support@christoforakis.com with what you were doing and what you saw. A screenshot helps.

# Apple Ads: the 1.1.2 measurement test (spec, Dec 9, 2026)

Nick, in the lead's chat, Dec 9: "I actually read the marketing director's reasoning on doing the campaign for 1.1.2 and I actually agree, so we can start it whenever appropriate."

**The account:**
- Apple Ads Advanced, with business details and a payment method.
- The $100 promo credit applied, and App Store Connect linked.
- The lead enters this spec in Chrome on go-live day and reads it back to marketing.

**The purpose is measurement, not growth.** We want three things App Store Connect can't give:
- which real searches show Starhop;
- how often each one gets tapped on the new 1.1.2 card;
- what a download costs.

The answers decide 1.2's subtitle and keywords, due with the Jan 11 submission.

**Spend:** the two campaign budgets add up to exactly $100, the size of the credit. Each campaign has a hard total budget, so the card on file should never be charged. Nothing renews or extends without Nick's yes.

## Dates

- **Day 0:** the day 1.1.2 is live in the US, with the new card (no Search Results art, the new subtitle and frames). Check on apps.apple.com that the card shows the three portrait frames before starting.
- **End:** day 13, so 14 days in all. Set both campaigns' end date to day 13 at 11:59 pm.

## Both campaigns

- **Placement:** Search results only. No Today tab, Search tab or product page placements.
- **Country or region:** United States.
- **Ad:** the default product page. That's the card we're measuring, so no custom product page and no ad variation.
- **Ad group settings:**

  | Setting | Value |
  |---|---|
  | Devices | iPhone and iPad |
  | Customer type | All users |
  | Age and gender | Not restricted (leave every audience refinement off) |
  | Ad scheduling | Off (all days, all hours) |
  | Location within the US | Not restricted |
  | CPA goal | Blank |

## Campaign 1: Discovery

| | |
|---|---|
| Name | 1.1.2 Discovery |
| Total budget | $60.00 |
| Daily budget | $4.30 |
| Ad group | Search Match + broad |
| Search Match | **On** |
| Default max CPT bid | $0.80 |

**Broad match keywords (the seeds), all at the default bid:**
- dj set planner
- dj transitions
- dj practice
- dj set prep

**Negative keywords, at campaign level:**
- **Exact match:** every keyword in Campaign 2 below. This keeps each search in one campaign, so Discovery only finds new terms.
- **Broad match:** these keep away people looking for decks, games or other apps:
  - mixer, remix, controller, turntable, game, games, beat maker, beatmaker, soundboard, sound effects, piano, radio, lights, dji, studio;
  - other DJ apps by name: djay, serato, rekordbox, traktor, virtual dj, cross dj, edjing.

## Campaign 2: Exact

| | |
|---|---|
| Name | 1.1.2 Exact |
| Total budget | $40.00 |
| Daily budget | $2.90 |
| Ad group | Exact terms |
| Search Match | **Off** |
| Default max CPT bid | $1.00 |

**Exact match keywords, all at the default bid:**

| Group | Keywords |
|---|---|
| Transition searches, our core | dj transitions, dj transition, song transition, transitions dj |
| Sets | dj set planner, set planner, dj planner, dj set prep, dj set |
| Practice and live | dj practice, dj booth, dj request |
| Tools | dj tools, dj mashup |
| Probes, cheap if nobody types them | harmonic mixing, dj notes |

**Negative keywords:** none needed. Exact match only.

## One rule during the run

On the morning of day 3, read the impressions per campaign.
- If a campaign has fewer than 200 impressions, raise its default max CPT bid by $0.25, once: Discovery to $1.05, Exact to $1.25.
- The budgets don't change. If impressions are still under 200 by day 6, leave it: a term that won't serve at $1.25 is itself an answer.

## What to report, and when

**Day 3, after the rule above:** a line per campaign with impressions, taps, downloads and spend, plus any bid change.

**Day 7 and day 14 (the end):** export these as CSV to `build/marketing/apple-ads/<date>/` and tell marketing:
1. **Discovery, search terms report:**
   - search term;
   - impressions, taps, tap-through rate;
   - downloads, conversion rate;
   - average CPT, spend.
2. **Exact, keywords report:**
   - keyword;
   - impressions, taps, tap-through rate;
   - downloads, conversion rate;
   - average CPT, spend.
   - Include impression share, if Apple Ads shows it.
3. **Campaign totals:** spend, impressions, taps, downloads, and cost per download.

## What marketing will do with it

By day 15 (about Dec 27, if 1.1.2 goes live around Dec 12), marketing writes the read. Then, by Jan 8, it sends the lead 1.2's subtitle and keywords (US and es-MX) for the Jan 11 submission.

**The read covers:**
- Which searches show us and are worth a word in the subtitle or keyword field.
- Our tap-through per term on the new card. For reference: the old card's organic impression-to-page-view rate was 3%; Apple Ads' typical tap-through is higher (est.).
- Whether paid search could ever pay for itself. Research 02 says no at our prices; this checks it.

**The organic check:** in App Store Connect, organic impressions to page views for the same 14 days, against the 3% from before 1.1.2. That's the one number that says whether the card fix worked.

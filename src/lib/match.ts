import type { Candidate } from './model.ts';
import { tokens, tokenMatch, normalize } from './util.ts';

const VERSION_WORDS = ['remix', 'mix', 'mixed', 'edit', 'live', 'acoustic', 'instrumental', 'karaoke', 'cover', 'sped', 'slowed', 'tribute', 'originally', 'style', 'reprise', 'version', 'remaster', 'demo', 'piano', 'lullaby', 'ringtone', 'klingelton', 'orchestral', 'extended', 'vip', 'bootleg', 'flip', 'rework', 'acapella'];
const HARD_PENALTY = ['karaoke', 'tribute', 'originally', 'style', 'ringtone', 'klingelton', 'lullaby', 'piano', 'sped', 'slowed', 'reprise'];
const STOP = new Set(['the', 'a', 'an', 'feat', 'ft', 'featuring', 'and', 'with']);

export interface ScoredCandidate { c: Candidate; score: number }

/** How well a catalog result matches a free-text note like "wasted tiesto" or "spring -ski aggu". */
export function scoreCandidate(query: string, c: Candidate, rank = 0, hints?: { title?: string; artist?: string }): number {
  const q = tokens(query).filter(t => !STOP.has(t));
  if (!q.length) return 0;
  const titleT = tokens(c.title).filter(t => !STOP.has(t));
  const artistT = tokens(c.artist).filter(t => !STOP.has(t));
  const all = [...titleT, ...artistT];
  const covered = q.filter(t => all.some(a => tokenMatch(t, a))).length / q.length;
  // core title = title without bracketed version info
  const core = tokens(c.title.replace(/[([].*?[)\]]/g, ' ').replace(/\s-\s.*$/, '')).filter(t => !STOP.has(t));
  const titleCovered = core.length ? core.filter(t => q.some(a => tokenMatch(t, a))).length / core.length : 0;
  let s = 0.55 * covered + 0.45 * titleCovered;
  const qn = normalize(query);
  const tn = normalize(c.title);
  for (const w of VERSION_WORDS) {
    if (tn.split(' ').includes(w) && !qn.split(' ').includes(w)) { s -= HARD_PENALTY.includes(w) ? 0.4 : 0.18; break; }
  }
  if (hints?.artist) {
    const ah = tokens(hints.artist);
    const hit = ah.filter(t => artistT.some(a => tokenMatch(t, a))).length / Math.max(1, ah.length);
    s += hit > 0.5 ? 0.1 : -0.25;
  }
  if (hints?.title) {
    if (normalize(hints.title) === normalize(c.title.replace(/[([].*?[)\]]/g, ' '))) s += 0.08;
  }
  // A song whose artist is the whole query is probably an artist bookmark, not this song.
  if (normalize(c.artist) === qn && !titleCovered) s -= 0.3;
  s -= Math.min(rank, 6) * 0.012;
  return s;
}

export function rankCandidates(query: string, cands: Candidate[], hints?: { title?: string; artist?: string }): ScoredCandidate[] {
  const seen = new Set<string>();
  return cands
    .map((c, i) => ({ c, score: scoreCandidate(query, c, i, hints) }))
    .sort((a, b) => b.score - a.score)
    .filter(x => {
      const k = normalize(x.c.title + ' ' + x.c.artist) + (x.c.durationMs ? Math.round(x.c.durationMs / 4000) : '');
      if (seen.has(k)) return false;
      seen.add(k);
      return true;
    });
}

export function confidenceOf(ranked: ScoredCandidate[]): 'exact' | 'check' | 'none' {
  if (!ranked.length || ranked[0].score < 0.5) return 'none';
  const top = ranked[0].score;
  const second = ranked[1]?.score ?? 0;
  // several songs with the same title (one-word notes like "3am") need a human look
  if (top >= 0.88 && top - second >= 0.08) return 'exact';
  if (top >= 0.95 && second < 0.9) return 'exact';
  return 'check';
}

/** True when the query names an artist rather than a song ("Ikkimel", "Ski Aggu"). */
export function looksLikeArtist(query: string, cands: Candidate[]): string | null {
  const qn = normalize(query);
  const hits = cands.filter(c => normalize(c.artist).split(/ and | /).join(' ').includes(qn) || normalize(c.artist) === qn);
  if (hits.length >= 2 && !cands.slice(0, 3).some(c => normalize(c.title).includes(qn))) {
    return cands.find(c => normalize(c.artist) === qn)?.artist ?? hits[0].artist.split(/,|&/)[0].trim();
  }
  return null;
}

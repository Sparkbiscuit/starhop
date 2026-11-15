import type { Candidate } from './model.ts';
import type { ParsedNotes, ParsedRef } from './notes-parser.ts';
import { rankCandidates, confidenceOf, looksLikeArtist } from './match.ts';
import { searchSongs, usingAppleMusic } from './search.ts';
import { itunesArtistSongs } from './itunes.ts';

export interface Resolution {
  ref: ParsedRef;
  state: 'pending' | 'done' | 'error';
  /** null with action 'track' means a placeholder song, kept so a chain stays whole */
  choice: Candidate | null;
  alternatives: Candidate[];
  confidence: 'exact' | 'check' | 'none';
  artist?: string | null;
  action: 'track' | 'idea' | 'skip';
  error?: string;
}

/** The public search index lags new releases; an artist named in the note gets a direct catalog lookup. */
async function artistFallback(ref: ParsedRef): Promise<Candidate[]> {
  const phrases: string[] = [];
  if (ref.artistHint) phrases.push(ref.artistHint);
  const toks = ref.query.split(/\s+/).filter(Boolean);
  if (toks.length >= 2) phrases.push(toks.slice(-1).join(' '), toks.slice(-2).join(' '));
  for (const ph of [...new Set(phrases)].slice(0, 2)) {
    if (ph.replace(/[^\p{L}\p{N}]/gu, '').length < 4) continue;
    try { const songs = await itunesArtistSongs(ph); if (songs.length) return songs; } catch { /* rate limit: skip */ }
  }
  return [];
}

export async function resolveRefs(parsed: ParsedNotes, onUpdate: (r: Resolution, i: number) => void, signal?: AbortSignal) {
  const refs = parsed.refs;
  const linked = new Set(parsed.links.flatMap(l => [l.from, l.to]));
  let i = 0;
  const work = async () => {
    while (i < refs.length) {
      if (signal?.aborted) return;
      const idx = i++;
      const ref = refs[idx];
      try {
        const results = await searchSongs(ref.query, 15);
        const hints = { title: ref.titleHint, artist: ref.artistHint };
        let ranked = rankCandidates(ref.query, results, hints);
        if ((ranked[0]?.score ?? 0) < 0.8 && !usingAppleMusic() && !signal?.aborted) {
          const more = await artistFallback(ref);
          if (more.length) ranked = rankCandidates(ref.query, [...more, ...results], hints);
        }
        const conf = confidenceOf(ranked);
        const artist = conf !== 'exact' ? looksLikeArtist(ref.query, results) : null;
        const unresolved = !!artist || conf === 'none';
        onUpdate({
          ref, state: 'done', choice: unresolved ? null : ranked[0]?.c ?? null,
          alternatives: ranked.slice(0, 8).map(x => x.c), confidence: unresolved ? 'none' : conf, artist,
          action: unresolved ? (linked.has(ref.id) && !artist ? 'track' : 'idea') : 'track',
        }, idx);
      } catch (e: any) {
        onUpdate({ ref, state: 'error', choice: null, alternatives: [], confidence: 'none', action: linked.has(ref.id) ? 'track' : 'idea', error: e?.message || String(e) }, idx);
      }
    }
  };
  await Promise.all([work(), work(), work()]);
}

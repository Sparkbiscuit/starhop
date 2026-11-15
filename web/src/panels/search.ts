import { useEffect, useState } from 'react';
import type { Candidate, Track } from '../lib/model.ts';
import { normalize, tokens } from '../lib/util.ts';
import { searchSongs } from '../lib/search.ts';
import { useDebounced } from '../lib/hooks.ts';

export function crateMatches(tracks: Track[], q: string, limit = 50): Track[] {
  const qt = tokens(q);
  if (!qt.length) return [];
  const scored: { t: Track; s: number }[] = [];
  for (const t of tracks) {
    const title = normalize(t.title), artist = normalize(t.artist), album = normalize(t.album ?? '');
    const hay = (title + ' ' + artist + ' ' + album + ' ' + t.tags.join(' ').toLowerCase()).split(' ');
    let s = 0, ok = true;
    for (const w of qt) {
      const i = hay.findIndex(h => h.startsWith(w));
      if (i < 0) { if (!(title + ' ' + artist).includes(w)) { ok = false; break; } s += 1; }
      else s += i < title.split(' ').length ? 3 : 2;
    }
    if (ok) { if (title.startsWith(qt.join(' '))) s += 4; scored.push({ t, s }); }
  }
  return scored.sort((a, b) => b.s - a.s).slice(0, limit).map(x => x.t);
}

/** Debounced catalog search that ignores stale responses. */
export function useCatalogSearch(q: string, enabled = true) {
  const dq = useDebounced(q.trim(), 420);
  const [state, setState] = useState<{ q: string; results: Candidate[]; loading: boolean; error?: string }>({ q: '', results: [], loading: false });
  useEffect(() => {
    if (!enabled || dq.length < 2) { setState({ q: dq, results: [], loading: false }); return; }
    let live = true;
    setState(s => ({ ...s, loading: true, error: undefined }));
    searchSongs(dq, 20)
      .then(r => { if (live) setState({ q: dq, results: r, loading: false }); })
      .catch(e => { if (live) setState({ q: dq, results: [], loading: false, error: e?.message || String(e) }); });
    return () => { live = false; };
  }, [dq, enabled]);
  return { ...state, pending: enabled && q.trim().length >= 2 && (q.trim() !== dq || state.loading) };
}

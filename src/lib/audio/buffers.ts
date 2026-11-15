/* Decoded preview audio, shared by the analyzer and the player. */
import type { Track, TrackId } from '../model.ts';

const MAX = 14;
const cache = new Map<TrackId, AudioBuffer>();
const inflight = new Map<TrackId, Promise<AudioBuffer>>();
let decoder: OfflineAudioContext | null = null;

function decodeCtx() {
  if (!decoder) decoder = new OfflineAudioContext(2, 44100, 44100);
  return decoder;
}

export function cachedBuffer(id: TrackId) { const b = cache.get(id); if (b) { cache.delete(id); cache.set(id, b); } return b; }

export function loadBuffer(t: Pick<Track, 'id' | 'previewUrl'>): Promise<AudioBuffer> {
  const hit = cachedBuffer(t.id);
  if (hit) return Promise.resolve(hit);
  if (inflight.has(t.id)) return inflight.get(t.id)!;
  if (!t.previewUrl) return Promise.reject(new Error('No preview for this song'));
  const p = (async () => {
    const r = await fetch(t.previewUrl!, { mode: 'cors' });
    if (!r.ok) throw new Error('Preview unavailable (' + r.status + ')');
    const ab = await r.arrayBuffer();
    const buf = await decodeCtx().decodeAudioData(ab);
    cache.set(t.id, buf);
    while (cache.size > MAX) cache.delete(cache.keys().next().value!);
    return buf;
  })();
  inflight.set(t.id, p);
  p.finally(() => inflight.delete(t.id));
  return p;
}

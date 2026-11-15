import type { DJSet, Link, Track } from './model.ts';
import { trackBpm, trackKey, trackEnergy, TECHNIQUES } from './model.ts';
import { formatKey, musicalName, parseKey, type KeyNotation } from './camelot.ts';
import { fmtTime } from './util.ts';
import { app, findLink, makeBundle, type Bundle } from './state.ts';

export interface SetRow { i: number; track: Track; link?: Link; start: number }

export function setRows(set: DJSet): SetRow[] {
  const s = app.get();
  let t = 0;
  return set.items.map((it, i) => {
    const track = s.tracks[it.trackId];
    const next = set.items[i + 1];
    const link = next ? findLink(it.trackId, next.trackId) : undefined;
    const row = { i, track, link, start: t };
    t += (track?.durationMs ?? 0) / 1000;
    return row;
  }).filter(r => r.track);
}

const flames = (n: number) => (n ? ' ' + '🔥'.repeat(n) : '');

export function exportText(set: DJSet, opts: { keys?: boolean; bpm?: boolean; transitions?: boolean; times?: boolean; notation?: KeyNotation } = {}): string {
  const { keys = true, bpm = true, transitions = true, times = false, notation = app.get().settings.notation } = opts;
  const rows = setRows(set);
  const lines: string[] = [set.name + (set.date ? ' · ' + set.date : ''), ''];
  rows.forEach(r => {
    const meta = [keys && trackKey(r.track) ? formatKey(trackKey(r.track), notation) : '', bpm && trackBpm(r.track) ? Math.round(trackBpm(r.track)!) + ' BPM' : ''].filter(Boolean).join(' · ');
    lines.push(`${String(r.i + 1).padStart(2, '0')}  ${times ? fmtTime(r.start) + '  ' : ''}${r.track.artist} – ${r.track.title}${meta ? '  [' + meta + ']' : ''}`);
    if (transitions && r.link) {
      const bits = [r.link.technique ? TECHNIQUES.find(x => x.id === r.link!.technique)?.label : '', r.link.notes ?? ''].filter(Boolean).join(' · ');
      if (bits || r.link.rating) lines.push(`    ↳ ${bits}${flames(r.link.rating)}`.trimEnd());
    }
  });
  return lines.join('\n') + '\n';
}

const csvCell = (v: unknown) => { const s = v == null ? '' : String(v); return /[",\n]/.test(s) ? '"' + s.replace(/"/g, '""') + '"' : s; };

export function exportCsv(set: DJSet): string {
  const head = ['#', 'Start', 'Title', 'Artist', 'Album', 'BPM', 'Camelot', 'Key', 'Energy', 'Length', 'Transition', 'Rating', 'Transition notes', 'Apple Music', 'ISRC'];
  const rows = setRows(set).map(r => {
    const k = trackKey(r.track);
    return [r.i + 1, fmtTime(r.start), r.track.title, r.track.artist, r.track.album ?? '', trackBpm(r.track) ? trackBpm(r.track)!.toFixed(1) : '',
      k ? formatKey(k, 'camelot') : '', k ? musicalName(k) : '', trackEnergy(r.track) ?? '', r.track.durationMs ? fmtTime(r.track.durationMs / 1000) : '',
      r.link?.technique ?? '', r.link?.rating ?? '', r.link?.notes ?? '', r.track.url ?? '', r.track.isrc ?? ''];
  });
  return [head, ...rows].map(r => r.map(csvCell).join(',')).join('\n') + '\n';
}

export function exportM3u(set: DJSet): string {
  const lines = ['#EXTM3U', '#PLAYLIST:' + set.name];
  for (const r of setRows(set)) {
    lines.push(`#EXTINF:${Math.round((r.track.durationMs ?? 0) / 1000)},${r.track.artist} - ${r.track.title}`);
    lines.push(r.track.url ?? (r.track.artist + ' - ' + r.track.title));
  }
  return lines.join('\n') + '\n';
}

export const exportJson = (set: DJSet) => JSON.stringify(makeBundle({ setIds: [set.id] }), null, 2);

/* Share links carry the set inside the URL fragment, so nothing is uploaded anywhere. */
async function deflate(s: string): Promise<Uint8Array> {
  const cs = new CompressionStream('deflate-raw');
  const w = new Blob([s]).stream().pipeThrough(cs);
  return new Uint8Array(await new Response(w).arrayBuffer());
}
async function inflate(b: Uint8Array): Promise<string> {
  const ds = new DecompressionStream('deflate-raw');
  const w = new Blob([b as BlobPart]).stream().pipeThrough(ds);
  return new Response(w).text();
}
const b64u = (b: Uint8Array) => { let s = ''; b.forEach(x => (s += String.fromCharCode(x))); return btoa(s).replace(/\+/g, '-').replace(/\//g, '_').replace(/=+$/, ''); };
const unb64u = (s: string) => Uint8Array.from(atob(s.replace(/-/g, '+').replace(/_/g, '/')), c => c.charCodeAt(0));

/** A compact bundle: catalog songs travel as ids plus names, custom songs in full. */
function slim(b: Bundle) {
  return {
    v: 1,
    t: b.tracks.map(t => [t.id, t.title, t.artist, t.artwork ?? '', t.previewUrl ?? '', Math.round((trackBpm(t) ?? 0) * 10) / 10, trackKey(t) ? formatKey(trackKey(t), 'camelot') : '', t.durationMs ?? 0, t.url ?? '']),
    l: b.links.map(l => [l.from, l.to, l.kind === 'mashup' ? 1 : 0, l.rating, l.technique ?? '', l.notes ?? '', l.status]),
    s: b.sets.map(s => [s.name, s.items.map(i => i.trackId), s.notes ?? '', s.date ?? '']),
  };
}

export async function shareLink(set: DJSet): Promise<string> {
  const data = b64u(await deflate(JSON.stringify(slim(makeBundle({ setIds: [set.id] })))));
  return location.origin + location.pathname + '#share=' + data;
}

export async function readShare(fragment: string): Promise<Bundle | null> {
  try {
    const raw = JSON.parse(await inflate(unb64u(fragment)));
    if (raw.v !== 1) return null;
    const now = Date.now();
    const tracks: Track[] = raw.t.map((x: any[]) => {
      const key = x[6] ? parseKey(x[6]) ?? undefined : undefined;
      return { id: x[0], appleId: String(x[0]).startsWith('am:') ? String(x[0]).slice(3) : undefined, title: x[1], artist: x[2], artwork: x[3] || undefined, previewUrl: x[4] || undefined,
        imported: x[5] || key ? { bpm: x[5] || undefined, key } : undefined, durationMs: x[7] || undefined, url: x[8] || undefined, tags: [], origin: { kind: 'share' }, addedAt: now, updatedAt: now } as Track;
    });
    const links: Link[] = raw.l.map((x: any[], i: number) => ({ id: 'ln:sh' + now.toString(36) + i, from: x[0], to: x[1], kind: x[2] ? 'mashup' : 'transition', rating: x[3], technique: x[4] || undefined, notes: x[5] || undefined, status: x[6] || 'idea', createdAt: now, updatedAt: now }));
    const sets: DJSet[] = raw.s.map((x: any[], i: number) => ({ id: 'set:sh' + now.toString(36) + i, name: x[0], items: x[1].map((tid: string, j: number) => ({ id: 'i' + j + now.toString(36), trackId: tid })), notes: x[2] || undefined, date: x[3] || undefined, createdAt: now, updatedAt: now }));
    return { app: 'segue', version: 1, exportedAt: new Date().toISOString(), tracks, links, sets };
  } catch { return null; }
}

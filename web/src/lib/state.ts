import { createStore } from './store.ts';
import type { Candidate, DJSet, Idea, Link, Settings, Track, TrackId, TrackOrigin, LinkKind } from './model.ts';
import { candidateToTrack } from './model.ts';
import { uid, debounce } from './util.ts';
import { kvGet, kvSet, wfDelete } from './db.ts';

export interface State {
  schema: number;
  tracks: Record<TrackId, Track>;
  links: Record<string, Link>;
  sets: Record<string, DJSet>;
  ideas: Record<string, Idea>;
  settings: Settings;
}

export const DEFAULT_SETTINGS: Settings = { notation: 'camelot', bpmMin: 88, bpmMax: 176, autoAnalyze: true, autoGain: true, storefront: 'us' };
export const emptyState = (): State => ({ schema: 1, tracks: {}, links: {}, sets: {}, ideas: {}, settings: { ...DEFAULT_SETTINGS } });

export const app = createStore<State>(emptyState());
export const useApp = app.use;

let loaded = false;
/** 'failed' means the library couldn't be read, so nothing is saved over it. */
export const storageStore = createStore<{ status: 'ok' | 'failed' | 'save-error'; message?: string }>({ status: 'ok' });
const save = () => kvSet('state', app.get())
  .then(() => { if (storageStore.get().status === 'save-error') storageStore.set({ status: 'ok' }); })
  .catch(e => storageStore.set({ status: 'save-error', message: e?.message || String(e) }));
const persist = debounce(() => { if (loaded) save(); }, 350);
app.subscribe(persist);
let askedPersist = false;
app.subscribe(() => {
  if (askedPersist || !loaded) return;
  askedPersist = true;
  try { navigator.storage?.persist?.(); } catch { /* not supported */ }
});
if (typeof window !== 'undefined') {
  const flush = () => { persist.flush(); if (loaded) save(); };
  window.addEventListener('pagehide', flush);
  document.addEventListener('visibilitychange', () => { if (document.visibilityState === 'hidden') flush(); });
}

export async function loadState(): Promise<boolean> {
  for (let attempt = 0; attempt < 3; attempt++) {
    try {
      const s = await kvGet<State>('state');
      if (s && s.tracks) app.set({ ...emptyState(), ...s, settings: { ...DEFAULT_SETTINGS, ...s.settings } });
      loaded = true;
      return !!(s && s.tracks);
    } catch (e: any) {
      await new Promise(r => setTimeout(r, 300 * (attempt + 1)));
      if (attempt === 2) storageStore.set({ status: 'failed', message: e?.message || String(e) });
    }
  }
  return false;
}

/* ---------- undo ----------
   Each entry puts back only what its action removed or changed, so work done after it survives. */
const undoStack: { label: string; restore: (s: State) => State }[] = [];
export const undoStore = createStore<{ label: string | null; n: number }>({ label: null, n: 0 });
function remember(label: string, restore: (s: State) => State) {
  undoStack.push({ label, restore });
  if (undoStack.length > 40) undoStack.shift();
  undoStore.set({ label, n: undoStack.length });
}
export function undo(): string | null {
  const u = undoStack.pop();
  if (!u) return null;
  app.set(u.restore);
  undoStore.set({ label: undoStack[undoStack.length - 1]?.label ?? null, n: undoStack.length });
  return u.label;
}
/** Restore helper: puts records back where they're missing, never over newer ones. */
const putBack = <T extends { id: string }>(cur: Record<string, T>, old: T[]) => {
  const out = { ...cur };
  for (const o of old) if (!out[o.id]) out[o.id] = o;
  return out;
};

const now = () => Date.now();

/* ---------- tracks ---------- */
export function addCandidates(cands: Candidate[], origin?: TrackOrigin): TrackId[] {
  const ids: TrackId[] = [];
  app.set(s => {
    const tracks = { ...s.tracks };
    for (const c of cands) {
      const id = 'am:' + c.appleId;
      ids.push(id);
      const existing = tracks[id];
      if (existing) {
        // fill gaps (e.g. a preview URL we didn't have) without clobbering user data
        tracks[id] = { ...existing, previewUrl: existing.previewUrl ?? c.previewUrl, artwork: existing.artwork ?? c.artwork, isrc: existing.isrc ?? c.isrc, url: existing.url ?? c.url, durationMs: existing.durationMs ?? c.durationMs };
        continue;
      }
      tracks[id] = candidateToTrack(c, origin);
    }
    return { ...s, tracks };
  });
  return ids;
}

export function addCustomTrack(t: { title: string; artist: string; bpm?: number; key?: Track['override'] extends infer O ? O extends { key?: infer K } ? K : never : never; notes?: string; origin?: TrackOrigin }): TrackId {
  const id = 'local:' + uid();
  app.set(s => ({ ...s, tracks: { ...s.tracks, [id]: { id, title: t.title, artist: t.artist, tags: [], notes: t.notes, origin: t.origin ?? { kind: 'manual' }, override: (t.bpm || t.key) ? { bpm: t.bpm, key: t.key } : undefined, addedAt: now(), updatedAt: now() } } }));
  return id;
}

export function updateTrack(id: TrackId, patch: Partial<Track> | ((t: Track) => Partial<Track>)) {
  app.set(s => {
    const t = s.tracks[id];
    if (!t) return s;
    const p = typeof patch === 'function' ? patch(t) : patch;
    return { ...s, tracks: { ...s.tracks, [id]: { ...t, ...p, updatedAt: now() } } };
  });
}

/** Swap a track for a different catalog match, keeping its links, set slots and notes. */
export function replaceTrack(oldId: TrackId, c: Candidate) {
  const newId = 'am:' + c.appleId;
  if (newId === oldId) return newId;
  const before = app.get();
  const old = before.tracks[oldId];
  if (!old) return oldId;
  const existed = before.tracks[newId];
  const movedLinks = Object.values(before.links).filter(l => l.from === oldId || l.to === oldId);
  const movedItems = new Set(Object.values(before.sets).flatMap(st => st.items.filter(i => i.trackId === oldId).map(i => i.id)));
  remember('Change match', s => {
    const tracks = { ...s.tracks, [oldId]: old };
    if (!existed) delete tracks[newId];
    const links = { ...s.links };
    for (const l of movedLinks) if (links[l.id]) links[l.id] = { ...links[l.id], from: l.from, to: l.to };
    const sets = Object.fromEntries(Object.entries(s.sets).map(([k, st]) => [k, { ...st, items: st.items.map(i => (movedItems.has(i.id) ? { ...i, trackId: oldId } : i)) }]));
    return { ...s, tracks, links, sets };
  });
  app.set(s => {
    const tracks = { ...s.tracks };
    delete tracks[oldId];
    const fresh = candidateToTrack(c, old.origin ? { ...old.origin, confidence: 'exact' } : undefined);
    const target = tracks[newId];
    // a song already in the crate keeps its own notes; otherwise the old entry's notes carry over
    tracks[newId] = target
      ? { ...target, notes: target.notes || old.notes, tags: [...new Set([...target.tags, ...old.tags])], rating: target.rating || old.rating, cues: target.cues ?? old.cues }
      : { ...fresh, tags: old.tags, notes: old.notes, rating: old.rating, cues: old.cues, addedAt: old.addedAt };
    const links: Record<string, Link> = {};
    for (const l of Object.values(s.links)) {
      const nl = { ...l, from: l.from === oldId ? newId : l.from, to: l.to === oldId ? newId : l.to };
      if (nl.from !== nl.to) links[l.id] = nl;
    }
    const sets: Record<string, DJSet> = {};
    for (const st of Object.values(s.sets)) sets[st.id] = { ...st, items: st.items.map(it => (it.trackId === oldId ? { ...it, trackId: newId } : it)) };
    return { ...s, tracks, links, sets, settings: s.settings.lastFocus === oldId ? { ...s.settings, lastFocus: newId } : s.settings };
  });
  wfDelete(oldId).catch(() => {});
  return newId;
}

export function deleteTracks(ids: TrackId[]) {
  if (!ids.length) return;
  const st = app.get();
  const del = new Set(ids);
  const gone = ids.map(id => st.tracks[id]).filter(Boolean);
  const goneLinks = Object.values(st.links).filter(l => del.has(l.from) || del.has(l.to));
  const setsBefore = Object.values(st.sets).filter(d => d.items.some(i => del.has(i.trackId)));
  remember(ids.length === 1 ? `Delete “${gone[0]?.title ?? 'song'}”` : `Delete ${ids.length} songs`, s => {
    const sets = { ...s.sets };
    for (const d of setsBefore) {
      const cur = sets[d.id];
      if (!cur) continue;
      // put the removed slots back in their old places, keeping anything added since
      const items = [...cur.items];
      d.items.forEach((it, idx) => { if (del.has(it.trackId) && !items.some(x => x.id === it.id)) items.splice(Math.min(idx, items.length), 0, it); });
      sets[d.id] = { ...cur, items };
    }
    return { ...s, tracks: putBack(s.tracks, gone), links: putBack(s.links, goneLinks), sets };
  });
  app.set(s => {
    const tracks = { ...s.tracks };
    ids.forEach(id => delete tracks[id]);
    const links = Object.fromEntries(Object.entries(s.links).filter(([, l]) => !del.has(l.from) && !del.has(l.to)));
    const sets = Object.fromEntries(Object.entries(s.sets).map(([k, v]) => [k, { ...v, items: v.items.filter(i => !del.has(i.trackId)) }]));
    return { ...s, tracks, links, sets };
  });
}

/* ---------- links ---------- */
export function findLink(from: TrackId, to: TrackId, kind?: LinkKind): Link | undefined {
  return Object.values(app.get().links).find(l => (
    (l.from === from && l.to === to) || (l.kind === 'mashup' && l.from === to && l.to === from)
  ) && (!kind || l.kind === kind));
}

export function addLink(from: TrackId, to: TrackId, init: Partial<Link> = {}): string {
  const kind = init.kind ?? 'transition';
  const existing = findLink(from, to, kind);
  if (existing) {
    // never overwrite what was set in the app; only fill gaps and never demote the status
    const rank = { idea: 0, tested: 1, played: 2 } as const;
    const patch: Partial<Link> = {};
    if (!existing.rating && init.rating) patch.rating = init.rating;
    if (!existing.notes && init.notes) patch.notes = init.notes;
    if (!existing.technique && init.technique) patch.technique = init.technique;
    if (init.status && rank[init.status] > rank[existing.status]) patch.status = init.status;
    if (Object.keys(patch).length) updateLink(existing.id, patch);
    return existing.id;
  }
  const id = 'ln:' + uid();
  const link: Link = { id, from, to, kind, rating: 0, status: 'idea', createdAt: now(), updatedAt: now(), ...init };
  app.set(s => ({ ...s, links: { ...s.links, [id]: link } }));
  return id;
}

export function updateLink(id: string, patch: Partial<Link>) {
  app.set(s => {
    const l = s.links[id];
    if (!l) return s;
    return { ...s, links: { ...s.links, [id]: { ...l, ...patch, updatedAt: now() } } };
  });
}

export function deleteLink(id: string) {
  const l = app.get().links[id];
  if (!l) return;
  const st = app.get();
  remember(`Delete ${st.tracks[l.from]?.title ?? '?'} → ${st.tracks[l.to]?.title ?? '?'}`, s => (s.tracks[l.from] && s.tracks[l.to] ? { ...s, links: putBack(s.links, [l]) } : s));
  app.set(s => { const links = { ...s.links }; delete links[id]; return { ...s, links }; });
}

export function reverseLink(id: string) {
  const l = app.get().links[id];
  if (!l) return;
  updateLink(id, { from: l.to, to: l.from, outAt: l.inAt, inAt: l.outAt });
}

/* ---------- sets ---------- */
export function createSet(name: string, trackIds: TrackId[] = []): string {
  const id = 'set:' + uid();
  const set: DJSet = { id, name, items: trackIds.map(t => ({ id: uid('i'), trackId: t })), createdAt: now(), updatedAt: now() };
  app.set(s => ({ ...s, sets: { ...s.sets, [id]: set } }));
  return id;
}
export function updateSet(id: string, patch: Partial<DJSet> | ((d: DJSet) => Partial<DJSet>)) {
  app.set(s => {
    const d = s.sets[id];
    if (!d) return s;
    const p = typeof patch === 'function' ? patch(d) : patch;
    return { ...s, sets: { ...s.sets, [id]: { ...d, ...p, updatedAt: now() } } };
  });
}
export function addToSet(id: string, trackIds: TrackId[], index?: number) {
  updateSet(id, d => {
    const items = [...d.items];
    const add = trackIds.map(t => ({ id: uid('i'), trackId: t }));
    items.splice(index ?? items.length, 0, ...add);
    return { items };
  });
}
export function removeFromSet(id: string, itemId: string) {
  const d0 = app.get().sets[id];
  const idx = d0?.items.findIndex(i => i.id === itemId) ?? -1;
  if (!d0 || idx < 0) return;
  const item = d0.items[idx];
  remember('Remove from set', s => {
    const d = s.sets[id];
    if (!d || d.items.some(i => i.id === itemId) || !s.tracks[item.trackId]) return s;
    const items = [...d.items];
    items.splice(Math.min(idx, items.length), 0, item);
    return { ...s, sets: { ...s.sets, [id]: { ...d, items } } };
  });
  updateSet(id, d => ({ items: d.items.filter(i => i.id !== itemId) }));
}
export function moveInSet(id: string, from: number, to: number) {
  updateSet(id, d => {
    const items = [...d.items];
    const [it] = items.splice(from, 1);
    items.splice(to, 0, it);
    return { items };
  });
}
export function deleteSet(id: string) {
  const d = app.get().sets[id];
  if (!d) return;
  remember(`Delete set “${d.name}”`, s => ({ ...s, sets: putBack(s.sets, [{ ...d, items: d.items.filter(i => s.tracks[i.trackId]) }]) }));
  app.set(s => { const sets = { ...s.sets }; delete sets[id]; return { ...s, sets }; });
}

/* ---------- ideas ---------- */
export function addIdeas(items: Omit<Idea, 'id' | 'createdAt'>[]) {
  app.set(s => {
    const ideas = { ...s.ideas };
    const have = new Set(Object.values(ideas).map(i => i.text.toLowerCase()));
    for (const it of items) {
      if (have.has(it.text.toLowerCase())) continue;
      const id = 'idea:' + uid();
      ideas[id] = { ...it, id, createdAt: now() };
    }
    return { ...s, ideas };
  });
}
export function deleteIdea(id: string) {
  app.set(s => { const ideas = { ...s.ideas }; delete ideas[id]; return { ...s, ideas }; });
}

export function updateSettings(patch: Partial<Settings>) {
  app.set(s => ({ ...s, settings: { ...s.settings, ...patch } }));
}

/* ---------- import / export of whole libraries ---------- */
export interface Bundle { app: 'segue'; version: 1; exportedAt: string; tracks: Track[]; links: Link[]; sets: DJSet[]; ideas?: Idea[] }

export function makeBundle(opts?: { setIds?: string[] }): Bundle {
  const s = app.get();
  if (!opts?.setIds) {
    return { app: 'segue', version: 1, exportedAt: new Date().toISOString(), tracks: Object.values(s.tracks), links: Object.values(s.links), sets: Object.values(s.sets), ideas: Object.values(s.ideas) };
  }
  const sets = opts.setIds.map(id => s.sets[id]).filter(Boolean);
  const ids = new Set(sets.flatMap(d => d.items.map(i => i.trackId)));
  return {
    app: 'segue', version: 1, exportedAt: new Date().toISOString(),
    tracks: [...ids].map(id => s.tracks[id]).filter(Boolean).map(t => ({ ...t, analysis: t.analysis ? { ...t.analysis, chroma: [] } : undefined })),
    links: Object.values(s.links).filter(l => ids.has(l.from) && ids.has(l.to)),
    sets,
  };
}

/** Merges a bundle in. Existing songs keep their own notes and ratings; new links and sets are added. */
export function mergeBundle(b: Bundle, mode: 'merge' | 'replace' = 'merge'): { tracks: number; links: number; sets: number } {
  const counts = { tracks: 0, links: 0, sets: 0 };
  if (mode === 'replace') { const old = app.get(); remember('Replace library', s => ({ ...s, tracks: putBack(s.tracks, Object.values(old.tracks)), links: putBack(s.links, Object.values(old.links)), sets: putBack(s.sets, Object.values(old.sets)), ideas: putBack(s.ideas, Object.values(old.ideas)) })); }
  app.set(s0 => {
    const s = mode === 'replace' ? { ...emptyState(), settings: s0.settings } : s0;
    const tracks = { ...s.tracks };
    for (const t of b.tracks) { if (!tracks[t.id]) { tracks[t.id] = t; counts.tracks++; } }
    const links = { ...s.links };
    const have = new Set(Object.values(links).map(l => l.kind + l.from + '>' + l.to));
    for (const l of b.links) {
      if (!tracks[l.from] || !tracks[l.to] || have.has(l.kind + l.from + '>' + l.to)) continue;
      links[l.id] = l; counts.links++;
    }
    const sets = { ...s.sets };
    for (const d of b.sets) { const id = sets[d.id] ? 'set:' + uid() : d.id; sets[id] = { ...d, id }; counts.sets++; }
    const ideas = { ...s.ideas };
    for (const i of b.ideas ?? []) if (!ideas[i.id]) ideas[i.id] = i;
    return { ...s, tracks, links, sets, ideas };
  });
  return counts;
}

export function resetLibrary() {
  const old = app.get();
  remember('Clear library', s => ({ ...s, tracks: putBack(s.tracks, Object.values(old.tracks)), links: putBack(s.links, Object.values(old.links)), sets: putBack(s.sets, Object.values(old.sets)), ideas: putBack(s.ideas, Object.values(old.ideas)) }));
  app.set(s => ({ ...emptyState(), settings: s.settings }));
}

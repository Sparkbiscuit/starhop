import { createStore } from './store.ts';
import type { TrackId } from './model.ts';

export type View = 'map' | 'network' | 'crate' | 'sets' | 'wheel' | 'import' | 'settings';
export interface Route { view: View; id?: string }

export function parseHash(h: string): Route {
  const parts = h.replace(/^#\/?/, '').split('/').filter(Boolean).map(decodeURIComponent);
  const v = parts[0] as View;
  const views: View[] = ['map', 'network', 'crate', 'sets', 'wheel', 'import', 'settings'];
  if (!views.includes(v)) return { view: 'map' };
  return { view: v, id: parts[1] };
}
export const routeHash = (r: Route) => '#/' + r.view + (r.id ? '/' + encodeURIComponent(r.id) : '');

export type Selection = { type: 'track'; id: TrackId } | { type: 'link'; id: string } | null;

export interface Toast { id: number; text: string; action?: { label: string; run: () => void }; tone?: 'default' | 'error' }

export interface UI {
  route: Route;
  selection: Selection;
  inspector: boolean;
  palette: boolean;
  paletteMode?: 'go' | 'target';
  paletteQuery?: string;
  linkPicker: { from: TrackId; dir: 'out' | 'in' } | null;
  addToSet: TrackId[] | null;
  toasts: Toast[];
  mapDepth: number;
  mapDir: 'both' | 'out' | 'in';
  target: TrackId | null;
  expanded: string[];
  editTrack: TrackId | null;
  shareView: string | null;
}

export const ui = createStore<UI>({
  route: typeof location !== 'undefined' ? parseHash(location.hash) : { view: 'map' },
  selection: null, inspector: false, palette: false, linkPicker: null, addToSet: null, toasts: [],
  mapDepth: 2, mapDir: 'both', target: null, expanded: [], editTrack: null, shareView: null,
});
export const useUI = ui.use;

export function navigate(r: Route, replace = false) {
  const h = routeHash(r);
  if (location.hash !== h) {
    if (replace) history.replaceState(null, '', h);
    else history.pushState(null, '', h);
  }
  ui.set(s => ({ ...s, route: r }));
}
if (typeof window !== 'undefined') window.addEventListener('popstate', () => ui.set(s => ({ ...s, route: parseHash(location.hash) })));

export const select = (sel: Selection, openInspector = true) => ui.set(s => ({ ...s, selection: sel, inspector: sel ? openInspector || s.inspector : false }));
export const closeInspector = () => ui.set(s => ({ ...s, inspector: false }));

let toastN = 0;
export function toast(text: string, action?: Toast['action'], tone: Toast['tone'] = 'default', ms = 4200) {
  const id = ++toastN;
  ui.set(s => ({ ...s, toasts: [...s.toasts.slice(-2), { id, text, action, tone }] }));
  setTimeout(() => ui.set(s => ({ ...s, toasts: s.toasts.filter(t => t.id !== id) })), ms);
}
export const dismissToast = (id: number) => ui.set(s => ({ ...s, toasts: s.toasts.filter(t => t.id !== id) }));

export function focusTrack(id: TrackId) {
  ui.set(s => ({ ...s, selection: { type: 'track', id }, expanded: [] }));
  navigate({ view: 'map', id });
}

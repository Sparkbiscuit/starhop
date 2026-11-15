import { useCallback, useEffect, useLayoutEffect, useMemo, useRef, useState, type CSSProperties, type PointerEvent as RPE } from 'react';
import { Play, Pause, Plus, ListPlus, Crosshair, Maximize, Target, X, MoreHorizontal, Route, Headphones, Waypoints, ExternalLink, Music2, Trash2, PencilLine, ArrowRight } from 'lucide-react';
import { app, useApp, createSet, deleteTracks, undo } from '../lib/state.ts';
import { ui, useUI, select, navigate, toast } from '../lib/ui.ts';
import { useGraph, getGraph } from '../lib/hooks.ts';
import { buildTree, hopsTo, bestPaths, degree, longestChain, type TreeNode, type Edge, type Path } from '../lib/graph.ts';
import type { Track, TrackId } from '../lib/model.ts';
import { trackBpm, trackKey, trackEnergy } from '../lib/model.ts';
import { keyColor } from '../lib/camelot.ts';
import { Artwork, KeyBadge, Bpm, Energy, Flames, RelationChips, TrackMeta } from '../components/music.tsx';
import { Button, Segmented, Menu, Empty } from '../components/ui.tsx';
import { usePlayer, togglePlay, auditionPair, playChain, playFull, audioTime, chainIndexAt } from '../lib/audio/engine.ts';
import { amStore } from '../lib/musickit.ts';
import { artworkUrl } from '../lib/util.ts';
import { Onboarding } from './Onboarding.tsx';

const NODE_W = 248, NODE_H = 64, VGAP = 12, COL_GAP = 84, FOCUS_W = 250, FOCUS_H = 388, MORE_H = 30;

interface Placed { key: string; trackId: TrackId; x: number; y: number; w: number; h: number; depth: number; side: 'out' | 'in' | 'root'; edge?: Edge; parentKey?: string; hidden: number; hiddenIds: TrackId[]; node?: TreeNode }
interface EdgeDraw { key: string; x1: number; y1: number; x2: number; y2: number; edge: Edge; from: TrackId; to: TrackId }
interface MoreDraw { key: string; x: number; y: number; n: number; nodeKey: string; side: 'out' | 'in' }

function layoutSide(root: TreeNode, side: 'out' | 'in'): { placed: Placed[]; edges: EdgeDraw[]; more: MoreDraw[] } {
  const placed: Placed[] = [];
  const edges: EdgeDraw[] = [];
  const more: MoreDraw[] = [];
  const colX = (d: number) => side === 'out' ? FOCUS_W / 2 + COL_GAP + (d - 1) * (NODE_W + COL_GAP) : -(FOCUS_W / 2 + COL_GAP + (d - 1) * (NODE_W + COL_GAP)) - NODE_W;
  let cursor = 0;
  const rec = (n: TreeNode): number => {
    // returns centre y
    let cy: number;
    if (!n.children.length) {
      cy = cursor + NODE_H / 2;
      cursor += NODE_H + VGAP;
    } else {
      const ys = n.children.map(rec);
      if (n.hidden > 0) {
        more.push({ key: n.key + '#more', x: colX(n.depth + 1), y: cursor, n: n.hidden, nodeKey: n.key, side });
        cursor += MORE_H + VGAP;
      }
      cy = (ys[0] + ys[ys.length - 1]) / 2;
    }
    if (n.depth > 0) placed.push({ key: n.key, trackId: n.trackId, x: colX(n.depth), y: cy - NODE_H / 2, w: NODE_W, h: NODE_H, depth: n.depth, side, edge: n.edge, hidden: n.children.length ? 0 : n.hidden, hiddenIds: n.hiddenIds, node: n });
    return cy;
  };
  const kidsY = root.children.map(rec);
  if (root.hidden > 0) { more.push({ key: root.key + '#more', x: colX(1), y: cursor, n: root.hidden, nodeKey: root.key, side }); cursor += MORE_H + VGAP; }
  // centre the side on y=0
  const mid = kidsY.length ? (kidsY[0] + kidsY[kidsY.length - 1]) / 2 : 0;
  for (const p of placed) p.y -= mid;
  for (const m of more) m.y -= mid;
  // edges
  const byKey = new Map(placed.map(p => [p.key, p]));
  for (const p of placed) {
    const parentKey = p.key.slice(0, p.key.lastIndexOf('/'));
    const parent = byKey.get(parentKey);
    const px = parent ? (side === 'out' ? parent.x + parent.w : parent.x) : (side === 'out' ? FOCUS_W / 2 : -FOCUS_W / 2);
    const py = parent ? parent.y + parent.h / 2 : 0;
    const cx = side === 'out' ? p.x : p.x + p.w;
    const cy = p.y + p.h / 2;
    const e = p.edge!;
    edges.push(side === 'out'
      ? { key: p.key, x1: px, y1: py, x2: cx, y2: cy, edge: e, from: e.from, to: e.to }
      : { key: p.key, x1: cx, y1: cy, x2: px, y2: py, edge: e, from: e.from, to: e.to });
  }
  return { placed, edges, more };
}

export function MapView() {
  const tracks = useApp(s => s.tracks, Object.is);
  const lastFocus = useApp(s => s.settings.lastFocus);
  const route = useUI(s => s.route);
  const { mapDepth, mapDir, target, expanded } = useUI(s => ({ mapDepth: s.mapDepth, mapDir: s.mapDir, target: s.target, expanded: s.expanded }));
  const g = useGraph();

  const focusId = useMemo(() => {
    const cand = [route.id, lastFocus].find(id => id && tracks[id]);
    if (cand) return cand;
    // start where the longest run of saved transitions begins
    let best: TrackId | undefined, bestS = -1;
    for (const id of Object.keys(tracks)) {
      const seen = new Set([id]); const q = [id];
      while (q.length) { const u = q.shift()!; for (const e of g.out.get(u) ?? []) if (e.link.kind !== 'mashup' && !seen.has(e.to)) { seen.add(e.to); q.push(e.to); } }
      const d = degree(g, id);
      const s = seen.size * 2 + d.out - d.in * 0.5;
      if (s > bestS) { bestS = s; best = id; }
    }
    return best;
  }, [route.id, lastFocus, tracks, g]);

  useEffect(() => {
    if (focusId && focusId !== app.get().settings.lastFocus) app.set(s => ({ ...s, settings: { ...s.settings, lastFocus: focusId } }));
  }, [focusId]);

  if (!Object.keys(tracks).length) return <Onboarding />;
  if (!focusId) return null;
  return <MapCanvas focusId={focusId} depth={mapDepth} dir={mapDir} target={target} expanded={expanded} />;
}

function MapCanvas({ focusId, depth, dir, target, expanded }: { focusId: TrackId; depth: number; dir: 'both' | 'out' | 'in'; target: TrackId | null; expanded: string[] }) {
  const g = useGraph();
  const tracks = useApp(s => s.tracks, Object.is);
  const sel = useUI(s => s.selection);
  const focus = tracks[focusId];

  const layout = useMemo(() => {
    const exp = new Set(expanded);
    const limits = [8, 4, 3, 3];
    const outT = dir !== 'in' ? buildTree(g, focusId, 'out', depth, limits, exp) : null;
    const inT = dir !== 'out' ? buildTree(g, focusId, 'in', depth, limits, exp) : null;
    const o = outT ? layoutSide(outT, 'out') : { placed: [], edges: [], more: [] };
    const i = inT ? layoutSide(inT, 'in') : { placed: [], edges: [], more: [] };
    return { placed: [...i.placed, ...o.placed], edges: [...i.edges, ...o.edges], more: [...i.more, ...o.more], outCount: outT?.children.length ?? 0, inCount: inT?.children.length ?? 0, outHidden: outT?.hidden ?? 0 };
  }, [g, focusId, depth, dir, expanded]);

  const hops = useMemo(() => (target ? hopsTo(g, target) : null), [g, target]);
  const paths = useMemo(() => (target && target !== focusId ? bestPaths(g, focusId, target, 5) : []), [g, target, focusId]);
  const pathEdges = useMemo(() => new Set(paths.slice(0, 1).flatMap(p => p.edges.map(e => e.from + '>' + e.to))), [paths]);

  // ---- pan & zoom ----
  const viewport = useRef<HTMLDivElement>(null);
  const [view, setView] = useState({ x: 0, y: 0, z: 1 });
  const [animate, setAnimate] = useState(false);
  const drag = useRef<{ id: number; x: number; y: number; vx: number; vy: number; moved: boolean } | null>(null);
  const pinch = useRef<Map<number, { x: number; y: number }>>(new Map());
  const prevFocus = useRef<{ id: TrackId; placed: Placed[] } | null>(null);

  const bounds = useMemo(() => {
    let x0 = -FOCUS_W / 2, x1 = FOCUS_W / 2, y0 = -FOCUS_H / 2, y1 = FOCUS_H / 2;
    for (const p of layout.placed) { x0 = Math.min(x0, p.x); x1 = Math.max(x1, p.x + p.w); y0 = Math.min(y0, p.y); y1 = Math.max(y1, p.y + p.h); }
    for (const m of layout.more) { y1 = Math.max(y1, m.y + MORE_H); }
    if (dir !== 'in') x1 = Math.max(x1, FOCUS_W / 2 + COL_GAP + NODE_W);
    if (dir !== 'out') x0 = Math.min(x0, -FOCUS_W / 2 - COL_GAP - NODE_W);
    return { x0, x1, y0, y1 };
  }, [layout, dir]);

  const fit = useCallback((anim = true) => {
    const el = viewport.current;
    if (!el) return;
    const W = el.clientWidth, H = el.clientHeight;
    const pad = W < 700 ? 24 : 64;
    const bw = bounds.x1 - bounds.x0, bh = bounds.y1 - bounds.y0;
    const small = W < 700;
    const z = Math.max(small ? 0.66 : 0.74, Math.min(1.05, (W - pad * 2) / bw, (H - pad * 2 - 40) / bh));
    let cx = (bounds.x0 + bounds.x1) / 2;
    if (bw * z > W - pad * 2) {
      // too wide: put the focus card a little left of centre so what comes next has room
      if (dir === 'out') cx = -FOCUS_W / 2 + (W / 2 - pad) / z;
      else if (dir === 'in') cx = FOCUS_W / 2 - (W / 2 - pad) / z;
      else cx = Math.max(bounds.x0 + (W / 2 - pad) / z, Math.min(bounds.x1 - (W / 2 - pad) / z, (W * 0.12) / z));
    }
    const cy = Math.max(bounds.y0 + (H / 2 - pad - 40) / z, Math.min(bounds.y1 - (H / 2 - pad) / z, 0));
    setAnimate(anim);
    setView({ x: W / 2 - cx * z, y: H / 2 - (bh * z > H - pad * 2 - 40 ? cy : (bounds.y0 + bounds.y1) / 2) * z + 20, z });
  }, [bounds, dir]);

  // focus change: start the new layout where the clicked node was, then glide to fit
  useLayoutEffect(() => {
    const prev = prevFocus.current;
    const el = viewport.current;
    if (prev && prev.id !== focusId && el) {
      const hit = prev.placed.find(p => p.trackId === focusId);
      if (hit) {
        setAnimate(false);
        setView(v => ({ ...v, x: v.x + (hit.x + hit.w / 2) * v.z, y: v.y + (hit.y + hit.h / 2) * v.z }));
        requestAnimationFrame(() => requestAnimationFrame(() => fit(true)));
      } else fit(false);
    } else if (!prev) fit(false);
    prevFocus.current = { id: focusId, placed: layout.placed };
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [focusId]);
  useEffect(() => { prevFocus.current = { id: focusId, placed: layout.placed }; }, [layout, focusId]);
  useEffect(() => { fit(true); }, [depth, dir, expanded.length, fit]);
  useEffect(() => {
    const el = viewport.current;
    if (!el) return;
    const ro = new ResizeObserver(() => fit(false));
    ro.observe(el);
    return () => ro.disconnect();
  }, [fit]);

  const onWheel = useCallback((e: WheelEvent) => {
    e.preventDefault();
    setAnimate(false);
    const el = viewport.current!;
    const r = el.getBoundingClientRect();
    if (e.ctrlKey || e.metaKey) {
      const mx = e.clientX - r.left, my = e.clientY - r.top;
      setView(v => {
        const z = Math.max(0.25, Math.min(2.2, v.z * Math.exp(-e.deltaY * 0.0085)));
        return { z, x: mx - ((mx - v.x) / v.z) * z, y: my - ((my - v.y) / v.z) * z };
      });
    } else setView(v => ({ ...v, x: v.x - e.deltaX, y: v.y - e.deltaY }));
  }, []);
  useEffect(() => {
    const el = viewport.current;
    if (!el) return;
    el.addEventListener('wheel', onWheel, { passive: false });
    return () => el.removeEventListener('wheel', onWheel);
  }, [onWheel]);

  const onPointerDown = (e: RPE<HTMLDivElement>) => {
    if ((e.target as HTMLElement).closest('.node, .focus-card, .edge-hit, .map-more, .map-ghost, .map-panel, .map-toolbar')) return;
    (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
    pinch.current.set(e.pointerId, { x: e.clientX, y: e.clientY });
    drag.current = { id: e.pointerId, x: e.clientX, y: e.clientY, vx: view.x, vy: view.y, moved: false };
    setAnimate(false);
  };
  const onPointerMove = (e: RPE<HTMLDivElement>) => {
    if (!pinch.current.has(e.pointerId)) return;
    const prev = pinch.current.get(e.pointerId)!;
    pinch.current.set(e.pointerId, { x: e.clientX, y: e.clientY });
    if (pinch.current.size === 2) {
      const pts = [...pinch.current.values()];
      const other = pts.find(p => p !== pinch.current.get(e.pointerId))!;
      const d0 = Math.hypot(prev.x - other.x, prev.y - other.y), d1 = Math.hypot(e.clientX - other.x, e.clientY - other.y);
      const r = viewport.current!.getBoundingClientRect();
      const mx = (e.clientX + other.x) / 2 - r.left, my = (e.clientY + other.y) / 2 - r.top;
      setView(v => { const z = Math.max(0.25, Math.min(2.2, v.z * (d1 / Math.max(1, d0)))); return { z, x: mx - ((mx - v.x) / v.z) * z, y: my - ((my - v.y) / v.z) * z }; });
      drag.current = null;
      return;
    }
    const d = drag.current;
    if (!d || d.id !== e.pointerId) return;
    const dx = e.clientX - d.x, dy = e.clientY - d.y;
    if (Math.abs(dx) + Math.abs(dy) > 3) d.moved = true;
    setView(v => ({ ...v, x: d.vx + dx, y: d.vy + dy }));
  };
  const onPointerUp = (e: RPE<HTMLDivElement>) => {
    pinch.current.delete(e.pointerId);
    const d = drag.current;
    drag.current = null;
    if (d && !d.moved && !(e.target as HTMLElement).closest('.node, .focus-card, .edge-hit')) {
      if (sel?.type === 'link') select({ type: 'track', id: focusId }, false);
    }
  };

  const [hoverEdge, setHoverEdge] = useState<string | null>(null);
  const playing = usePlayer(s => ({ mode: s.mode, trackId: s.trackId, playing: s.playing, plan: s.plan }));
  const activeLinkKey = useActiveTransition();

  const goFocus = (id: TrackId) => { ui.set(s => ({ ...s, expanded: [], selection: { type: 'track', id } })); navigate({ view: 'map', id }); };

  const art = artworkUrl(focus?.artwork, 600);
  return (
    <div className="map">
      {art && <div className="ambient" style={{ backgroundImage: `url("${art}")` }} key={focusId} />}
      <MapToolbar focus={focus} depth={depth} dir={dir} target={target} onFit={() => fit(true)} />
      <div ref={viewport} className={`map-viewport${drag.current ? ' is-dragging' : ''}`} onPointerDown={onPointerDown} onPointerMove={onPointerMove} onPointerUp={onPointerUp} onPointerCancel={onPointerUp}
        style={{ '--gx': view.x + 'px', '--gy': view.y + 'px', '--gz': view.z } as CSSProperties}>
        <div className={`map-world${animate ? ' is-animating' : ''}`} style={{ transform: `translate(${view.x}px, ${view.y}px) scale(${view.z})` }}>
          <svg className="map-edges" style={{ overflow: 'visible' }} width="1" height="1">
            <defs>
              {layout.edges.map(e => (
                <linearGradient key={e.key} id={'g' + cssId(e.key)} gradientUnits="userSpaceOnUse" x1={e.x1} y1={e.y1} x2={e.x2} y2={e.y2}>
                  <stop offset="0" stopColor={keyColor(trackKey(tracks[e.from]), 0.9)} />
                  <stop offset="1" stopColor={keyColor(trackKey(tracks[e.to]), 0.9)} />
                </linearGradient>
              ))}
            </defs>
            {layout.edges.map(e => {
              const l = e.edge.link;
              const dx = Math.max(40, (e.x2 - e.x1) * 0.5);
              const d = `M${e.x1},${e.y1} C${e.x1 + dx},${e.y1} ${e.x2 - dx},${e.y2} ${e.x2},${e.y2}`;
              const onPath = pathEdges.has(e.from + '>' + e.to);
              const dimmed = !!hops && !hops.has(e.to) && !onPath;
              const active = activeLinkKey === e.from + '>' + e.to;
              const selected = sel?.type === 'link' && sel.id === l.id;
              return (
                <g key={e.key} className={`edge${hoverEdge === e.key || selected ? ' is-hot' : ''}${dimmed ? ' is-dim' : ''}${onPath ? ' is-path' : ''}${active ? ' is-active' : ''}${l.kind === 'mashup' ? ' is-mashup' : ''}${l.status === 'idea' ? ' is-idea' : ''}`}>
                  <path d={d} className="edge-glow" />
                  <path d={d} className="edge-line" stroke={`url(#g${cssId(e.key)})`} style={{ strokeWidth: 1.6 + l.rating * 0.6 }} />
                  {active && <path d={d} className="edge-flow" />}
                  <path d={d} className="edge-hit" onPointerEnter={() => setHoverEdge(e.key)} onPointerLeave={() => setHoverEdge(h => (h === e.key ? null : h))}
                    onClick={ev => { ev.stopPropagation(); select({ type: 'link', id: l.id }); }} />
                  <circle cx={e.x2} cy={e.y2} r={3} className="edge-end" fill={keyColor(trackKey(tracks[e.to]))} />
                </g>
              );
            })}
          </svg>

          {layout.edges.map(e => {
            if (hoverEdge !== e.key && !(sel?.type === 'link' && sel.id === e.edge.link.id)) return null;
            const l = e.edge.link;
            const mx = (e.x1 + e.x2) / 2, my = (e.y1 + e.y2) / 2;
            return (
              <div key={'pill' + e.key} className="edge-pill" style={{ left: mx, top: my }} onPointerEnter={() => setHoverEdge(e.key)} onPointerLeave={() => setHoverEdge(null)}>
                {l.kind === 'mashup' && <span className="edge-x">×</span>}
                <RelationChips a={tracks[e.from]} b={tracks[e.to]} compact neutral={l.rating > 0 || l.status !== 'idea'} />
                {l.rating > 0 && <Flames value={l.rating} readOnly size={11} />}
                <button className="edge-play" title="Audition this transition" onClick={ev => { ev.stopPropagation(); auditionPair(e.from, e.to, { technique: l.technique, bars: l.bars, linkId: l.id, mashup: l.kind === 'mashup' }); }}><Headphones size={13} /></button>
              </div>
            );
          })}

          {focus && <FocusCard track={focus} outCount={layout.outCount} inCount={layout.inCount} dir={dir} hop={hops?.get(focusId)} isTarget={target === focusId} />}

          {layout.placed.map((p, i) => {
            const t = tracks[p.trackId];
            if (!t) return null;
            const hop = hops?.get(p.trackId);
            const dim = !!hops && hop == null && target !== p.trackId;
            return (
              <div key={p.key} className={`node side-${p.side} d${p.depth}${dim ? ' is-dim' : ''}${target === p.trackId ? ' is-target' : ''}${playing.trackId === p.trackId && playing.playing ? ' is-playing' : ''}`}
                style={{ left: p.x, top: p.y, width: p.w, height: p.h, '--i': i, '--k': keyColor(trackKey(t)) } as CSSProperties}
                onClick={() => goFocus(p.trackId)} title={`${t.title} — ${t.artist}`}>
                <span className="node-art">
                  <Artwork track={t} size={46} />
                  <button className="node-play" aria-label="Preview" onClick={ev => { ev.stopPropagation(); togglePlay(p.trackId); }}>
                    {playing.trackId === p.trackId && playing.playing && playing.mode === 'preview' ? <Pause size={14} /> : <Play size={14} />}
                  </button>
                </span>
                <span className="node-text">
                  <span className="node-title">{t.title}</span>
                  <span className="node-artist">{t.artist}</span>
                </span>
                <span className="node-meta"><TrackMeta t={t} /></span>
                {hop != null && hop > 0 && <span className="node-hops" title="Transitions to the target">{hop}<Target size={10} /></span>}
                {p.hidden > 0 && <span className="node-more" title={`${p.hidden} more after this`}>+{p.hidden}</span>}
              </div>
            );
          })}

          {layout.more.map(m => (
            <button key={m.key} className={`map-more side-${m.side}`} style={{ left: m.x, top: m.y, width: NODE_W }} onClick={() => ui.set(s => ({ ...s, expanded: [...s.expanded, m.nodeKey] }))}>
              +{m.n} more
            </button>
          ))}

          {dir !== 'in' && (
            <button className="map-ghost side-out" style={{ left: FOCUS_W / 2 + COL_GAP, top: layout.outCount ? lowestY(layout.placed, 'out', layout.more) + VGAP : -NODE_H / 2, width: NODE_W, height: layout.outCount ? 40 : NODE_H }}
              onClick={() => ui.set(s => ({ ...s, linkPicker: { from: focusId, dir: 'out' } }))}>
              <Plus size={15} /> {layout.outCount ? 'Add another' : 'Add what comes next'}
            </button>
          )}
          {dir !== 'out' && (
            <button className="map-ghost side-in" style={{ left: -FOCUS_W / 2 - COL_GAP - NODE_W, top: layout.inCount ? lowestY(layout.placed, 'in', layout.more) + VGAP : -NODE_H / 2, width: NODE_W, height: layout.inCount ? 40 : NODE_H }}
              onClick={() => ui.set(s => ({ ...s, linkPicker: { from: focusId, dir: 'in' } }))}>
              <Plus size={15} /> {layout.inCount ? 'Add another' : 'Add what leads in'}
            </button>
          )}
        </div>
      </div>
      {target && <PathPanel focusId={focusId} target={target} paths={paths} hops={hops} />}
    </div>
  );
}

const cssId = (k: string) => k.replace(/[^a-zA-Z0-9_-]/g, '_');
function lowestY(placed: Placed[], side: 'out' | 'in', more: MoreDraw[]) {
  let y = -Infinity;
  for (const p of placed) if (p.side === side && p.depth === 1) y = Math.max(y, p.y + p.h);
  for (const m of more) if (m.side === side && m.nodeKey === side) y = Math.max(y, m.y + MORE_H);
  return y === -Infinity ? 0 : y;
}

/** "from>to" of the transition being heard right now, for the flowing edge. */
function useActiveTransition(): string | null {
  const plan = usePlayer(s => s.plan, Object.is);
  const playing = usePlayer(s => s.playing);
  const [key, setKey] = useState<string | null>(null);
  useEffect(() => {
    if (!plan || !playing) { setKey(null); return; }
    let raf = 0;
    const tick = () => {
      const t = audioTime();
      const tr = plan.transitions.find(x => t >= x.tb - 0.5 && t <= x.te + 0.5);
      setKey(tr ? plan.tracks[tr.from].trackId + '>' + plan.tracks[tr.to].trackId : null);
      raf = requestAnimationFrame(tick);
    };
    tick();
    return () => cancelAnimationFrame(raf);
  }, [plan, playing]);
  return key;
}

function FocusCard({ track: t, outCount, inCount, dir, hop, isTarget }: { track: Track; outCount: number; inCount: number; dir: string; hop?: number; isTarget: boolean }) {
  const p = usePlayer(s => ({ trackId: s.trackId, playing: s.playing, mode: s.mode, loading: s.loading }));
  const am = amStore.use(s => s.status);
  const isMe = p.trackId === t.id;
  const art = artworkUrl(t.artwork, 520);
  return (
    <div className="focus-card" style={{ left: -FOCUS_W / 2, top: -FOCUS_H / 2, width: FOCUS_W, height: FOCUS_H, '--k': keyColor(trackKey(t)) } as CSSProperties}
      onClick={() => select({ type: 'track', id: t.id })}>
      <div className="focus-art">
        {art && <img className="focus-art-glow" src={art} alt="" aria-hidden crossOrigin="anonymous" />}
        <Artwork track={t} size={FOCUS_W - 24} />
        <button className={`focus-play${isMe && p.playing ? ' is-on' : ''}`} onClick={e => { e.stopPropagation(); togglePlay(t.id); }} aria-label="Preview">
          {isMe && p.playing && p.mode !== 'chain' ? <Pause size={22} fill="currentColor" /> : <Play size={22} fill="currentColor" />}
        </button>
        {isTarget && <span className="focus-target"><Target size={13} /> Target</span>}
        {hop != null && hop > 0 && <span className="focus-target">{hop} to target</span>}
      </div>
      <div className="focus-text">
        <h2 title={t.title}>{t.title}</h2>
        <p title={t.artist}>{t.artist}</p>
      </div>
      <div className="focus-stats">
        <KeyBadge k={trackKey(t)} size="lg" />
        <Bpm bpm={trackBpm(t)} unit className="focus-bpm" />
        <Energy value={trackEnergy(t)} />
      </div>
      <div className="focus-actions" onClick={e => e.stopPropagation()}>
        <Button size="sm" icon={<Plus size={14} />} onClick={() => ui.set(s => ({ ...s, linkPicker: { from: t.id, dir: 'out' } }))}>Add next</Button>
        <Button size="sm" icon={<ListPlus size={14} />} onClick={() => ui.set(s => ({ ...s, addToSet: [t.id] }))}>Set</Button>
        <Button size="sm" variant="ghost" icon={<Crosshair size={14} />} title="Make this the target" onClick={() => ui.set(s => ({ ...s, target: s.target === t.id ? null : t.id }))} />
        <Menu trigger={(open) => <Button size="sm" variant="ghost" icon={<MoreHorizontal size={15} />} onClick={open} aria-label="More" />} items={() => [
          { label: 'Play full song', icon: <Music2 size={15} />, disabled: !t.appleId || am !== 'authorized', hint: am !== 'authorized' ? 'Apple Music' : undefined, onSelect: () => playFull(t.id) },
          { label: 'Open in Apple Music', icon: <ExternalLink size={15} />, disabled: !t.url, onSelect: () => window.open(t.url, '_blank', 'noopener') },
          { label: 'Longest chain from here', icon: <Waypoints size={15} />, onSelect: () => chainFrom(t.id) },
          { label: 'Edit details', icon: <PencilLine size={15} />, onSelect: () => ui.set(s => ({ ...s, editTrack: t.id })) },
          { divider: true, label: '' },
          { label: 'Delete song', icon: <Trash2 size={15} />, danger: true, onSelect: () => { deleteTracks([t.id]); toast('Song deleted', { label: 'Undo', run: () => undo() }); } },
        ]} />
      </div>
    </div>
  );
}

function chainFrom(id: TrackId) {
  const p = longestChain(getGraph(), id, 80);
  if (p.nodes.length < 2) { toast('No saved transitions out of this song yet'); return; }
  const t = app.get().tracks[id];
  const setId = createSet(`From ${t?.title ?? 'here'}`, p.nodes);
  toast(`New set: ${p.nodes.length} songs`, { label: 'Open', run: () => navigate({ view: 'sets', id: setId }) });
}

function MapToolbar({ focus, depth, dir, target, onFit }: { focus?: Track; depth: number; dir: 'both' | 'out' | 'in'; target: TrackId | null; onFit: () => void }) {
  const tracks = useApp(s => s.tracks, Object.is);
  const tt = target ? tracks[target] : undefined;
  return (
    <div className="map-toolbar">
      <button className="map-focus-btn" onClick={() => ui.set(s => ({ ...s, palette: true }))} title="Jump to a song (⌘K)">
        {focus && <Artwork track={focus} size={22} />}
        <span>{focus?.title ?? 'Pick a song'}</span>
        <kbd>⌘K</kbd>
      </button>
      <div className="map-tools">
        <Segmented size="sm" value={dir} onChange={v => ui.set(s => ({ ...s, mapDir: v }))} options={[
          { value: 'in', label: 'Before', title: 'What leads into this song' },
          { value: 'both', label: 'Both' },
          { value: 'out', label: 'After', title: 'What this song leads to' },
        ]} />
        <span className="tools-label">Steps</span>
        <Segmented size="sm" value={depth} onChange={v => ui.set(s => ({ ...s, mapDepth: v }))} options={[1, 2, 3, 4].map(n => ({ value: n, label: String(n), title: `${n} ${n === 1 ? 'step' : 'steps'}` }))} />
        {tt ? (
          <span className="target-chip"><Target size={13} /><span>{tt.title}</span><button onClick={() => ui.set(s => ({ ...s, target: null }))} aria-label="Clear target"><X size={12} /></button></span>
        ) : (
          <Button size="sm" variant="ghost" icon={<Route size={14} />} onClick={() => ui.set(s => ({ ...s, palette: true, paletteMode: 'target' }))} title="Find paths to a song">Path to…</Button>
        )}
        <Button size="sm" variant="ghost" icon={<Maximize size={14} />} onClick={onFit} aria-label="Fit" title="Fit to screen" />
      </div>
    </div>
  );
}

function PathPanel({ focusId, target, paths, hops }: { focusId: TrackId; target: TrackId; paths: Path[]; hops: Map<TrackId, number> | null }) {
  const tracks = useApp(s => s.tracks, Object.is);
  const reach = hops ? hops.size - 1 : 0;
  const tt = tracks[target];
  return (
    <div className="map-panel path-panel">
      <header>
        <Route size={15} />
        <div><strong>Paths to {tt?.title}</strong><span>{reach ? `${reach} ${reach === 1 ? 'song leads' : 'songs lead'} there` : 'Nothing leads there yet'}</span></div>
      </header>
      {focusId === target ? <p className="muted">This is the target. Pick another song to see the way there.</p>
        : !paths.length ? <p className="muted">No saved path from {tracks[focusId]?.title}.</p>
        : (
          <ol>
            {paths.map((p, i) => (
              <li key={i}>
                <div className="path-row">
                  {p.nodes.map((id, j) => (
                    <span key={j} className="path-step">
                      {j > 0 && <ArrowRight size={11} />}
                      <button title={tracks[id]?.title} onClick={() => navigate({ view: 'map', id })}><Artwork track={tracks[id]} size={26} /></button>
                    </span>
                  ))}
                </div>
                <div className="path-actions">
                  <span className="muted">{p.edges.length} {p.edges.length === 1 ? 'step' : 'steps'}</span>
                  <button onClick={() => playChain(p.nodes.map((id, j) => ({ trackId: id, technique: p.edges[j]?.link.technique, linkId: p.edges[j]?.link.id, mashup: p.edges[j]?.link.kind === 'mashup' })), 'set')} title="Hear it"><Headphones size={13} /></button>
                  <button onClick={() => { const id = createSet(`To ${tt?.title}`, p.nodes); navigate({ view: 'sets', id }); }} title="Make a set"><ListPlus size={13} /></button>
                </div>
              </li>
            ))}
          </ol>
        )}
    </div>
  );
}

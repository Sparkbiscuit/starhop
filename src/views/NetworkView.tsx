import { useEffect, useMemo, useRef, useState, type CSSProperties } from 'react';
import { forceSimulation, forceLink, forceManyBody, forceCenter, forceCollide, forceX, forceY, type SimulationNodeDatum, type SimulationLinkDatum } from 'd3-force';
import { Waypoints, Maximize } from 'lucide-react';
import { useApp } from '../lib/state.ts';
import { useUI, select, navigate } from '../lib/ui.ts';
import { useGraph } from '../lib/hooks.ts';
import { components } from '../lib/graph.ts';
import type { Link, Track } from '../lib/model.ts';
import { trackKey } from '../lib/model.ts';
import { keyColor } from '../lib/camelot.ts';
import { artworkUrl } from '../lib/util.ts';
import { Empty, Segmented, Button } from '../components/ui.tsx';

interface N extends SimulationNodeDatum { id: string; t: Track; r: number; deg: number }
interface E extends SimulationLinkDatum<N> { l: Link }

export function NetworkView() {
  const tracks = useApp(s => s.tracks, Object.is);
  const links = useApp(s => s.links, Object.is);
  const g = useGraph();
  const sel = useUI(s => s.selection);
  const [scope, setScope] = useState<'linked' | 'all'>('linked');
  const [, setTick] = useState(0);
  const [view, setView] = useState({ x: 0, y: 0, z: 1 });
  const wrap = useRef<HTMLDivElement>(null);
  const drag = useRef<{ node?: N; px: number; py: number; vx: number; vy: number; moved: boolean } | null>(null);

  const comps = useMemo(() => components(g), [g]);
  const { nodes, edges } = useMemo(() => {
    const ids = scope === 'linked' ? [...g.nodes] : Object.keys(tracks);
    const nodes: N[] = ids.filter(id => tracks[id]).map(id => {
      const deg = (g.out.get(id)?.length ?? 0) + (g.inn.get(id)?.length ?? 0);
      return { id, t: tracks[id], deg, r: 16 + Math.min(14, deg * 3) };
    });
    const byId = new Map(nodes.map(n => [n.id, n]));
    const edges: E[] = Object.values(links).filter(l => byId.has(l.from) && byId.has(l.to)).map(l => ({ source: byId.get(l.from)!, target: byId.get(l.to)!, l }));
    return { nodes, edges };
  }, [g, tracks, links, scope]);

  useEffect(() => {
    const el = wrap.current;
    const W = el?.clientWidth ?? 1000, H = el?.clientHeight ?? 700;
    const compOf = new Map<string, number>();
    comps.forEach((c, i) => c.forEach(id => compOf.set(id, i)));
    const sim = forceSimulation<N>(nodes)
      .force('link', forceLink<N, E>(edges).distance(110).strength(0.7))
      .force('charge', forceManyBody().strength(-420))
      .force('collide', forceCollide<N>().radius(n => n.r + 18))
      .force('x', forceX(0).strength(0.04))
      .force('y', forceY(0).strength(0.06))
      .force('center', forceCenter(0, 0))
      .alphaDecay(0.03);
    sim.on('tick', () => setTick(t => t + 1));
    simRef.current = sim;
    setView({ x: W / 2, y: H / 2, z: nodes.length > 40 ? 0.6 : 0.9 });
    return () => { sim.stop(); };
  }, [nodes, edges, comps]);
  const simRef = useRef<ReturnType<typeof forceSimulation<N>> | null>(null);

  useEffect(() => {
    const el = wrap.current;
    if (!el) return;
    const onWheel = (e: WheelEvent) => {
      e.preventDefault();
      const r = el.getBoundingClientRect();
      if (e.ctrlKey || e.metaKey) {
        const mx = e.clientX - r.left, my = e.clientY - r.top;
        setView(v => { const z = Math.max(0.2, Math.min(2.5, v.z * Math.exp(-e.deltaY * 0.0085))); return { z, x: mx - ((mx - v.x) / v.z) * z, y: my - ((my - v.y) / v.z) * z }; });
      } else setView(v => ({ ...v, x: v.x - e.deltaX, y: v.y - e.deltaY }));
    };
    el.addEventListener('wheel', onWheel, { passive: false });
    return () => el.removeEventListener('wheel', onWheel);
  }, []);

  const fit = () => {
    const el = wrap.current;
    if (!el || !nodes.length) return;
    const xs = nodes.map(n => n.x ?? 0), ys = nodes.map(n => n.y ?? 0);
    const x0 = Math.min(...xs) - 60, x1 = Math.max(...xs) + 60, y0 = Math.min(...ys) - 60, y1 = Math.max(...ys) + 80;
    const z = Math.min(1.4, el.clientWidth / (x1 - x0), el.clientHeight / (y1 - y0));
    setView({ z, x: el.clientWidth / 2 - ((x0 + x1) / 2) * z, y: el.clientHeight / 2 - ((y0 + y1) / 2) * z });
  };

  if (!Object.keys(tracks).length) return <Empty icon={<Waypoints size={28} />} title="No songs yet" />;
  if (!nodes.length) return <Empty icon={<Waypoints size={28} />} title="No transitions yet">Save a transition from the map or a set and it shows up here.</Empty>;

  const toWorld = (cx: number, cy: number) => { const r = wrap.current!.getBoundingClientRect(); return { x: (cx - r.left - view.x) / view.z, y: (cy - r.top - view.y) / view.z }; };
  return (
    <div className="network">
      <div className="map-toolbar">
        <div className="view-title"><h1>Network</h1><span className="muted">{nodes.length} songs · {edges.length} links · {comps.length} {comps.length === 1 ? 'group' : 'groups'}</span></div>
        <div className="map-tools">
          <Segmented size="sm" value={scope} onChange={setScope} options={[{ value: 'linked', label: 'Linked' }, { value: 'all', label: 'Everything' }]} />
          <Button size="sm" variant="ghost" icon={<Maximize size={14} />} onClick={fit} aria-label="Fit" />
        </div>
      </div>
      <div ref={wrap} className="net-viewport"
        onPointerDown={e => {
          const el = (e.target as Element).closest('[data-node]');
          const node = el ? nodes.find(n => n.id === el.getAttribute('data-node')) : undefined;
          (e.currentTarget as HTMLElement).setPointerCapture(e.pointerId);
          drag.current = { node, px: e.clientX, py: e.clientY, vx: view.x, vy: view.y, moved: false };
          if (node) { node.fx = node.x; node.fy = node.y; simRef.current?.alphaTarget(0.25).restart(); }
        }}
        onPointerMove={e => {
          const d = drag.current;
          if (!d) return;
          if (Math.abs(e.clientX - d.px) + Math.abs(e.clientY - d.py) > 3) d.moved = true;
          if (d.node) { const w = toWorld(e.clientX, e.clientY); d.node.fx = w.x; d.node.fy = w.y; }
          else setView(v => ({ ...v, x: d.vx + e.clientX - d.px, y: d.vy + e.clientY - d.py }));
        }}
        onPointerUp={() => {
          const d = drag.current;
          drag.current = null;
          if (d?.node) { d.node.fx = null; d.node.fy = null; simRef.current?.alphaTarget(0); if (!d.moved) select({ type: 'track', id: d.node.id }); }
        }}
        onDoubleClick={e => { const el = (e.target as Element).closest('[data-node]'); if (el) navigate({ view: 'map', id: el.getAttribute('data-node')! }); }}>
        <svg className="net-svg">
          <defs>
            <marker id="arrow" viewBox="0 0 10 10" refX="10" refY="5" markerWidth="9" markerHeight="9" markerUnits="userSpaceOnUse" orient="auto-start-reverse"><path d="M0,1 L10,5 L0,9 z" fill="rgba(255,255,255,0.55)" /></marker>
            {nodes.map(n => <clipPath key={n.id} id={'c' + n.id.replace(/[^\w]/g, '')}><circle r={n.r} /></clipPath>)}
          </defs>
          <g transform={`translate(${view.x},${view.y}) scale(${view.z})`}>
            {edges.map(e => {
              const s = e.source as N, t = e.target as N;
              if (s.x == null || t.x == null) return null;
              const dx = t.x - s.x, dy = (t.y ?? 0) - (s.y ?? 0), len = Math.hypot(dx, dy) || 1;
              const x1 = s.x + (dx / len) * (s.r + 2), y1 = (s.y ?? 0) + (dy / len) * (s.r + 2);
              const x2 = t.x - (dx / len) * (t.r + 4), y2 = (t.y ?? 0) - (dy / len) * (t.r + 4);
              const mx = (x1 + x2) / 2 - dy * 0.12, my = (y1 + y2) / 2 + dx * 0.12;
              const hot = sel?.type === 'link' ? sel.id === e.l.id : sel?.type === 'track' && (sel.id === s.id || sel.id === t.id);
              return <path key={e.l.id} d={`M${x1},${y1} Q${mx},${my} ${x2},${y2}`} className={`net-edge${hot ? ' is-hot' : ''}${e.l.kind === 'mashup' ? ' is-mashup' : ''}`}
                stroke={keyColor(trackKey(s.t), hot ? 0.95 : 0.5)} strokeWidth={1.2 + e.l.rating * 0.5} markerEnd={e.l.kind === 'mashup' ? undefined : 'url(#arrow)'}
                onClick={ev => { ev.stopPropagation(); select({ type: 'link', id: e.l.id }); }} />;
            })}
            {nodes.map(n => {
              if (n.x == null) return null;
              const url = artworkUrl(n.t.artwork, n.r * 2);
              const on = sel?.type === 'track' && sel.id === n.id;
              return (
                <g key={n.id} transform={`translate(${n.x},${n.y})`} data-node={n.id} className={`net-node${on ? ' is-on' : ''}`} style={{ '--k': keyColor(trackKey(n.t)) } as CSSProperties}>
                  <circle r={n.r + 3} className="net-ring" />
                  {url ? <image href={url} x={-n.r} y={-n.r} width={n.r * 2} height={n.r * 2} clipPath={`url(#c${n.id.replace(/[^\w]/g, '')})`} preserveAspectRatio="xMidYMid slice" /> : <><circle r={n.r} fill="var(--panel-3)" /><text y={5} className="net-initial">{n.t.title.slice(0, 1).toUpperCase()}</text></>}
                  {(view.z > 0.7 || on || n.deg >= 3) && <text y={n.r + 15} className="net-label">{n.t.title.length > 22 ? n.t.title.slice(0, 21) + '…' : n.t.title}</text>}
                </g>
              );
            })}
          </g>
        </svg>
      </div>
    </div>
  );
}

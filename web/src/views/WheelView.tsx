import { useMemo, useState, type CSSProperties } from 'react';
import { CircleDot } from 'lucide-react';
import { useApp } from '../lib/state.ts';
import { useUI, select, navigate } from '../lib/ui.ts';
import type { Track } from '../lib/model.ts';
import { trackBpm, trackKey } from '../lib/model.ts';
import { ALL_CAMELOT, camelotString, toCamelot, keyColor, fromCamelot, musicalName, keyRelation, type Camelot } from '../lib/camelot.ts';
import { Artwork, KeyBadge, Bpm, TrackMeta } from '../components/music.tsx';
import { Empty } from '../components/ui.tsx';

const R_OUT = 300, R_MID = 222, R_IN = 150, R_HUB = 92;
const angle = (n: number) => (n * 30 - 90) * (Math.PI / 180); // 12 at the top, like a clock
const pt = (r: number, a: number) => [Math.cos(a) * r, Math.sin(a) * r] as const;

function arc(r0: number, r1: number, a0: number, a1: number) {
  const [x0, y0] = pt(r1, a0), [x1, y1] = pt(r1, a1), [x2, y2] = pt(r0, a1), [x3, y3] = pt(r0, a0);
  return `M${x0},${y0} A${r1},${r1} 0 0 1 ${x1},${y1} L${x2},${y2} A${r0},${r0} 0 0 0 ${x3},${y3} Z`;
}

export function WheelView() {
  const tracks = useApp(s => s.tracks, Object.is);
  const links = useApp(s => s.links, Object.is);
  const sel = useUI(s => s.selection);
  const selTrack = sel?.type === 'track' ? tracks[sel.id] : undefined;
  const [picked, setPicked] = useState<string | null>(null);
  const all = Object.values(tracks);

  const byKey = useMemo(() => {
    const m = new Map<string, Track[]>();
    for (const t of all) { const k = trackKey(t); if (!k) continue; const c = camelotString(toCamelot(k)); if (!m.has(c)) m.set(c, []); m.get(c)!.push(t); }
    return m;
  }, [all]);
  const maxCount = Math.max(1, ...[...byKey.values()].map(v => v.length));

  const focusKey = picked ? fromCamelot({ n: parseInt(picked), l: picked.slice(-1) as 'A' | 'B' }) : trackKey(selTrack);
  const chords = useMemo(() => {
    const m = new Map<string, number>();
    for (const l of Object.values(links)) {
      const a = trackKey(tracks[l.from]), b = trackKey(tracks[l.to]);
      if (!a || !b) continue;
      const ca = camelotString(toCamelot(a)), cb = camelotString(toCamelot(b));
      if (ca === cb) continue;
      const k = ca + '>' + cb;
      m.set(k, (m.get(k) ?? 0) + 1);
    }
    return [...m.entries()];
  }, [links, tracks]);

  const segCenter = (c: Camelot) => { const a = angle(c.n); const r = c.l === 'B' ? (R_OUT + R_MID) / 2 : (R_MID + R_IN) / 2; return pt(r, a); };
  const listKeys = picked ? [picked] : focusKey ? ALL_CAMELOT.filter(c => keyRelation(focusKey, fromCamelot(c)).score >= 0.55).map(camelotString) : [];
  const ref = trackBpm(selTrack);
  const dist = (t: Track) => { const b = trackBpm(t); if (!b || !ref) return 999; return Math.min(Math.abs(b - ref), Math.abs(b * 2 - ref), Math.abs(b / 2 - ref)); };
  const list = (focusKey ? listKeys : [...byKey.keys()]).flatMap(k => byKey.get(k) ?? []).sort((a, b) => (ref && !picked ? dist(a) - dist(b) : (trackBpm(a) ?? 0) - (trackBpm(b) ?? 0)));

  if (!all.length) return <Empty icon={<CircleDot size={28} />} title="No songs yet" />;
  return (
    <div className="wheel-view">
      <div className="wheel-wrap">
        <svg viewBox="-320 -320 640 640" className="wheel">
          {ALL_CAMELOT.map(c => {
            const a0 = angle(c.n) - Math.PI / 12, a1 = angle(c.n) + Math.PI / 12;
            const [r0, r1] = c.l === 'B' ? [R_MID, R_OUT] : [R_IN, R_MID];
            const code = camelotString(c);
            const n = byKey.get(code)?.length ?? 0;
            const rel = focusKey ? keyRelation(focusKey, fromCamelot(c)) : null;
            const lit = !focusKey || (rel && rel.score >= 0.55);
            const [lx, ly] = segCenter(c);
            return (
              <g key={code} className={`wseg${picked === code ? ' is-picked' : ''}${!lit ? ' is-dim' : ''}${rel?.kind === 'same' ? ' is-same' : ''}`} onClick={() => setPicked(p => (p === code ? null : code))} style={{ '--k': keyColor(c) } as CSSProperties}>
                <path d={arc(r0 + 1.5, r1 - 1.5, a0 + 0.008, a1 - 0.008)} style={{ fill: keyColor(c, 0.16 + 0.6 * (n / maxCount)) }} className="wseg-fill" />
                <text x={lx} y={ly - 6} className="wseg-code">{code}</text>
                <text x={lx} y={ly + 10} className="wseg-name">{musicalName(fromCamelot(c))}</text>
                {n > 0 && <text x={lx} y={ly + 24} className="wseg-n">{n}</text>}
              </g>
            );
          })}
          <g className="chords">
            {chords.map(([k, count]) => {
              const [a, b] = k.split('>');
              const ca = { n: parseInt(a), l: a.slice(-1) as 'A' | 'B' }, cb = { n: parseInt(b), l: b.slice(-1) as 'A' | 'B' };
              const [x0, y0] = pt(R_IN - 6, angle(ca.n)), [x1, y1] = pt(R_IN - 6, angle(cb.n));
              const hot = !focusKey || camelotString(toCamelot(focusKey)) === a || camelotString(toCamelot(focusKey)) === b;
              return <path key={k} d={`M${x0},${y0} Q0,0 ${x1},${y1}`} stroke={keyColor(ca, hot ? 0.85 : 0.18)} strokeWidth={1 + count * 1.2} fill="none" />;
            })}
          </g>
          <circle r={R_HUB} className="hub" />
          {focusKey ? (
            <>
              <text y={-8} className="hub-code" style={{ fill: keyColor(focusKey) }}>{camelotString(toCamelot(focusKey))}</text>
              <text y={16} className="hub-name">{musicalName(focusKey)}</text>
              {selTrack && !picked && <text y={36} className="hub-sub">{selTrack.title.length > 18 ? selTrack.title.slice(0, 17) + '…' : selTrack.title}</text>}
            </>
          ) : <text y={6} className="hub-name">Pick a key</text>}
        </svg>
      </div>
      <aside className="wheel-list">
        <header>
          {focusKey ? <><KeyBadge k={focusKey} size="md" /><span>{picked ? `${list.length} in ${picked}` : `${list.length} that mix`}</span></> : <span>{all.length} songs</span>}
        </header>
        <div className="mini-list">
          {list.map(t => (
            <div key={t.id} className={`mini-row${sel?.type === 'track' && sel.id === t.id ? ' is-on' : ''}`} onClick={() => { setPicked(null); select({ type: 'track', id: t.id }); }} onDoubleClick={() => navigate({ view: 'map', id: t.id })}>
              <Artwork track={t} size={32} />
              <span className="mini-text"><span>{t.title}</span><span className="muted">{t.artist}</span></span>
              <TrackMeta t={t} />
            </div>
          ))}
        </div>
      </aside>
    </div>
  );
}

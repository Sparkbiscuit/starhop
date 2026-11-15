import { useMemo, useRef, useState, useEffect, type CSSProperties } from 'react';
import { Search, Play, Pause, ListPlus, Trash2, ArrowDownUp, Link2, AlertTriangle, Disc3, Download, Plus, X, Sparkles } from 'lucide-react';
import { useApp, deleteTracks, undo, addCandidates } from '../lib/state.ts';
import { ui, useUI, select, navigate, toast } from '../lib/ui.ts';
import { useGraph } from '../lib/hooks.ts';
import type { Track } from '../lib/model.ts';
import { trackBpm, trackKey, trackEnergy } from '../lib/model.ts';
import { compatScore, toCamelot, ALL_CAMELOT, camelotString, keyColor, sameKey, fromCamelot, formatKey } from '../lib/camelot.ts';
import { fmtTime } from '../lib/util.ts';
import { Artwork, KeyBadge, Bpm, Energy, RelationChips } from '../components/music.tsx';
import { Button, Segmented, Menu, Empty, Spinner } from '../components/ui.tsx';
import { usePlayer, togglePlay } from '../lib/audio/engine.ts';
import { analysisStore } from '../lib/audio/analysis.ts';
import { crateMatches, useCatalogSearch } from '../panels/search.ts';

type SortKey = 'added' | 'title' | 'artist' | 'bpm' | 'key' | 'energy' | 'links' | 'fit';
type Filter = 'all' | 'unlinked' | 'check' | 'pending';
const ROW = 52;

export function CrateView() {
  const tracksMap = useApp(s => s.tracks, Object.is);
  const g = useGraph();
  const sel = useUI(s => s.selection);
  const selTrack = sel?.type === 'track' ? tracksMap[sel.id] : undefined;
  const [q, setQ] = useState('');
  const [sort, setSort] = useState<{ k: SortKey; dir: 1 | -1 }>({ k: 'added', dir: -1 });
  const [filter, setFilter] = useState<Filter>('all');
  const [keyF, setKeyF] = useState<string | null>(null);
  const [fitTo, setFitTo] = useState<string | null>(null);
  const [checked, setChecked] = useState<Set<string>>(new Set());
  const analysis = analysisStore.use(s => ({ q: s.queue.length, r: s.running.length }));
  const all = useMemo(() => Object.values(tracksMap), [tracksMap]);
  const fitTrack = fitTo ? tracksMap[fitTo] : undefined;

  const rows = useMemo(() => {
    let list = q.trim() ? crateMatches(all, q, 5000) : all;
    if (filter === 'unlinked') list = list.filter(t => !g.out.get(t.id)?.length && !g.inn.get(t.id)?.length);
    if (filter === 'check') list = list.filter(t => t.origin?.confidence === 'check');
    if (filter === 'pending') list = list.filter(t => !t.analysis && !t.override?.key);
    if (keyF) list = list.filter(t => { const k = trackKey(t); return k && camelotString(toCamelot(k)) === keyF; });
    const fitScore = (t: Track) => fitTrack ? compatScore(trackKey(fitTrack), trackKey(t), trackBpm(fitTrack), trackBpm(t)) : 0;
    if (fitTrack) list = list.filter(t => t.id !== fitTrack.id && fitScore(t) >= 0.55);
    const val = (t: Track): number | string => {
      switch (sort.k) {
        case 'title': return t.title.toLowerCase();
        case 'artist': return t.artist.toLowerCase();
        case 'bpm': return trackBpm(t) ?? -1;
        case 'key': { const k = trackKey(t); if (!k) return 99; const c = toCamelot(k); return c.n * 2 + (c.l === 'B' ? 1 : 0); }
        case 'energy': return trackEnergy(t) ?? -1;
        case 'links': return (g.out.get(t.id)?.length ?? 0) + (g.inn.get(t.id)?.length ?? 0);
        case 'fit': return fitScore(t);
        default: return t.addedAt;
      }
    };
    const k = fitTrack && sort.k === 'added' ? 'fit' : sort.k;
    const sorted = [...list].sort((a, b) => {
      const va = k === 'fit' ? fitScore(a) : val(a), vb = k === 'fit' ? fitScore(b) : val(b);
      return (va < vb ? -1 : va > vb ? 1 : 0) * (k === 'fit' ? -1 : sort.dir);
    });
    return q.trim() && sort.k === 'added' && !fitTrack ? list : sorted;
  }, [all, q, filter, keyF, sort, g, fitTrack]);

  // simple windowing
  const scroller = useRef<HTMLDivElement>(null);
  const [scrollTop, setScrollTop] = useState(0);
  const [height, setHeight] = useState(800);
  useEffect(() => {
    const el = scroller.current;
    if (!el) return;
    const ro = new ResizeObserver(() => setHeight(el.clientHeight));
    ro.observe(el);
    return () => ro.disconnect();
  }, []);
  const start = Math.max(0, Math.floor(scrollTop / ROW) - 8);
  const end = Math.min(rows.length, Math.ceil((scrollTop + height) / ROW) + 8);

  const keyCounts = useMemo(() => {
    const m = new Map<string, number>();
    for (const t of all) { const k = trackKey(t); if (k) { const c = camelotString(toCamelot(k)); m.set(c, (m.get(c) ?? 0) + 1); } }
    return m;
  }, [all]);

  const cat = useCatalogSearch(q, q.trim().length >= 3 && rows.length < 4);
  const have = new Set(all.map(t => t.appleId));

  if (!all.length) return <Empty icon={<Disc3 size={28} />} title="Your crate is empty" actions={<><Button variant="primary" icon={<Download size={15} />} onClick={() => navigate({ view: 'import' })}>Import</Button><Button icon={<Search size={15} />} onClick={() => ui.set(s => ({ ...s, palette: true }))}>Search Apple Music</Button></>} />;

  const toggleSort = (k: SortKey) => setSort(s => (s.k === k ? { k, dir: (s.dir * -1) as 1 | -1 } : { k, dir: k === 'title' || k === 'artist' || k === 'key' ? 1 : -1 }));
  const th = (k: SortKey, label: string, cls = '') => (
    <button className={`th ${cls}${sort.k === k ? ' is-sorted' : ''}`} onClick={() => toggleSort(k)}>{label}{sort.k === k && <ArrowDownUp size={11} />}</button>
  );
  const checkedIds = [...checked].filter(id => tracksMap[id]);

  return (
    <div className="crate">
      <header className="view-head">
        <div className="view-title"><h1>Crate</h1><span className="muted">{all.length} songs{analysis.q + analysis.r > 0 && <> · analyzing {analysis.q + analysis.r} <Spinner size={11} /></>}</span></div>
        <div className="crate-tools">
          <div className="search-input"><Search size={15} /><input value={q} onChange={e => setQ(e.target.value)} placeholder="Filter by title, artist, tag" />{q && <button onClick={() => setQ('')} aria-label="Clear"><X size={13} /></button>}</div>
          <Segmented size="sm" value={filter} onChange={setFilter} options={[
            { value: 'all', label: 'All' }, { value: 'unlinked', label: 'Unlinked' }, { value: 'check', label: 'Check match' }, { value: 'pending', label: 'No key' },
          ]} />
          <Menu width={260} trigger={open => <Button size="sm" variant={keyF ? 'default' : 'ghost'} onClick={open}>{keyF ? <>Key {keyF}</> : 'Key'}</Button>} items={() => [
            { label: 'Any key', onSelect: () => setKeyF(null), checked: !keyF },
            ...ALL_CAMELOT.filter(c => keyCounts.get(camelotString(c))).map(c => ({ label: <span className="row-gap"><KeyBadge k={fromCamelot(c)} size="sm" /> <span className="muted">{keyCounts.get(camelotString(c))}</span></span>, onSelect: () => setKeyF(camelotString(c)), checked: keyF === camelotString(c) })),
          ]} />
          {selTrack && !fitTrack && <Button size="sm" variant="ghost" icon={<Sparkles size={14} />} onClick={() => setFitTo(selTrack.id)} title="Show songs that mix with the selected one">Fits {selTrack.title.length > 18 ? selTrack.title.slice(0, 17) + '…' : selTrack.title}</Button>}
          {fitTrack && <span className="target-chip"><Sparkles size={13} /><span>Fits {fitTrack.title}</span><button onClick={() => setFitTo(null)} aria-label="Clear"><X size={12} /></button></span>}
        </div>
      </header>
      {checkedIds.length > 0 && (
        <div className="bulk">
          <span>{checkedIds.length} selected</span>
          <Button size="sm" icon={<ListPlus size={14} />} onClick={() => ui.set(s => ({ ...s, addToSet: checkedIds }))}>Add to set</Button>
          <Button size="sm" variant="danger" icon={<Trash2 size={14} />} onClick={() => { deleteTracks(checkedIds); setChecked(new Set()); toast(`Deleted ${checkedIds.length} songs`, { label: 'Undo', run: () => undo() }); }}>Delete</Button>
          <Button size="sm" variant="ghost" onClick={() => setChecked(new Set())}>Clear</Button>
        </div>
      )}
      <div className="table">
        <div className="tr thead">
          <span className="td c-check"><input type="checkbox" checked={checkedIds.length > 0 && checkedIds.length === rows.length} onChange={e => setChecked(e.target.checked ? new Set(rows.map(r => r.id)) : new Set())} aria-label="Select all" /></span>
          <span className="td c-art" />
          {th('title', 'Title', 'td c-title')}
          {th('bpm', 'BPM', 'td c-num')}
          {th('key', 'Key', 'td c-key')}
          {th('energy', 'Energy', 'td c-energy')}
          {th('links', 'Links', 'td c-links')}
          {fitTrack ? <span className="td c-fit">Fit</span> : th('added', 'Added', 'td c-added')}
          <span className="td c-act" />
        </div>
        <div className="tbody" ref={scroller} onScroll={e => setScrollTop(e.currentTarget.scrollTop)}>
          <div style={{ height: rows.length * ROW, position: 'relative' }}>
            {rows.slice(start, end).map((t, i) => (
              <Row key={t.id} t={t} top={(start + i) * ROW} selected={sel?.type === 'track' && sel.id === t.id} checked={checked.has(t.id)}
                onCheck={v => setChecked(s => { const n = new Set(s); if (v) n.add(t.id); else n.delete(t.id); return n; })}
                links={{ out: g.out.get(t.id)?.length ?? 0, in: g.inn.get(t.id)?.length ?? 0 }} fit={fitTrack} />
            ))}
          </div>
          {!rows.length && <div className="pal-empty">No songs match.</div>}
          {cat.results.filter(c => !have.has(c.appleId)).length > 0 && (
            <div className="crate-catalog">
              <div className="pal-section">Apple Music</div>
              {cat.results.filter(c => !have.has(c.appleId)).slice(0, 6).map(c => (
                <button key={c.appleId} className="pick-row" onClick={() => { const [id] = addCandidates([c], { kind: 'search', label: q }); select({ type: 'track', id }); toast('Added to crate'); }}>
                  <Artwork track={c} size={34} /><span className="pick-text"><span className="pick-title">{c.title}</span><span className="pick-sub">{c.artist}</span></span><span className="pal-add"><Plus size={13} /> Add</span>
                </button>
              ))}
            </div>
          )}
        </div>
      </div>
    </div>
  );
}

function Row({ t, top, selected, checked, onCheck, links, fit }: { t: Track; top: number; selected: boolean; checked: boolean; onCheck: (v: boolean) => void; links: { in: number; out: number }; fit?: Track }) {
  const p = usePlayer(s => s.trackId === t.id && s.playing && s.mode === 'preview');
  const pending = analysisStore.use(s => s.running.includes(t.id) || s.queue.includes(t.id));
  return (
    <div className={`tr${selected ? ' is-selected' : ''}${checked ? ' is-checked' : ''}`} style={{ top, height: ROW, '--k': keyColor(trackKey(t)) } as CSSProperties}
      onClick={() => select({ type: 'track', id: t.id })} onDoubleClick={() => navigate({ view: 'map', id: t.id })}
      draggable onDragStart={e => { e.dataTransfer.setData('application/x-segue-tracks', JSON.stringify([t.id])); e.dataTransfer.effectAllowed = 'copy'; }}>
      <span className="td c-check" onClick={e => e.stopPropagation()}><input type="checkbox" checked={checked} onChange={e => onCheck(e.target.checked)} aria-label="Select" /></span>
      <span className="td c-art">
        <Artwork track={t} size={36} />
        <button className="row-play" onClick={e => { e.stopPropagation(); togglePlay(t.id); }} aria-label="Preview">{p ? <Pause size={13} fill="currentColor" /> : <Play size={13} fill="currentColor" />}</button>
      </span>
      <span className="td c-title"><span className="t1">{t.title}{t.origin?.confidence === 'check' && <AlertTriangle size={12} className="warn" />}</span><span className="t2">{t.artist}</span></span>
      <span className="td c-num"><Bpm bpm={trackBpm(t)} /></span>
      <span className="td c-key"><KeyBadge k={trackKey(t)} size="sm" pending={pending && !trackKey(t)} /></span>
      <span className="td c-energy"><Energy value={trackEnergy(t)} compact /></span>
      <span className="td c-links">{links.in + links.out > 0 ? <><Link2 size={12} /> {links.in}·{links.out}</> : <span className="muted">—</span>}</span>
      {fit ? <span className="td c-fit"><RelationChips a={fit} b={t} compact /></span> : <span className="td c-added muted">{new Date(t.addedAt).toLocaleDateString(undefined, { month: 'short', day: 'numeric' })}</span>}
      <span className="td c-act" onClick={e => e.stopPropagation()}>
        <button className="icon-btn" onClick={() => ui.set(s => ({ ...s, addToSet: [t.id] }))} title="Add to set"><ListPlus size={15} /></button>
      </span>
    </div>
  );
}

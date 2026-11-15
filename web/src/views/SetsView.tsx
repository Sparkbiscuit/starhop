import { useEffect, useMemo, useState, type CSSProperties } from 'react';
import { Plus, Play, Pause, Download, MoreHorizontal, Trash2, Copy, Link as LinkIcon, Printer, Music2, ListMusic, GripVertical, X, Headphones, ArrowDown, ArrowUp, FileText, Sheet, Waypoints, Search, ChevronLeft } from 'lucide-react';
import { useApp, createSet, updateSet, deleteSet, removeFromSet, moveInSet, addToSet, addLink, findLink, undo, app, addCandidates } from '../lib/state.ts';
import { ui, useUI, select, navigate, toast } from '../lib/ui.ts';
import { useGraph } from '../lib/hooks.ts';
import type { DJSet, Track, TrackId } from '../lib/model.ts';
import { trackBpm, trackKey, trackEnergy, TECHNIQUES, STATUS_LABEL } from '../lib/model.ts';
import { keyColor, keyRelation, tempoRelation, compatScore, formatKey } from '../lib/camelot.ts';
import { fmtTime, fmtDuration, download } from '../lib/util.ts';
import { exportText, exportCsv, exportM3u, exportJson, shareLink, setRows } from '../lib/export.ts';
import { Artwork, KeyBadge, Bpm, Energy, Flames, RelationChips } from '../components/music.tsx';
import { Button, Menu, Empty, InlineEdit, Spinner } from '../components/ui.tsx';
import { usePlayer, player, playChain, togglePlay, auditionPair, audioTime, chainIndexAt } from '../lib/audio/engine.ts';
import { amStore, createLibraryPlaylist } from '../lib/musickit.ts';
import { longestChain } from '../lib/graph.ts';
import { crateMatches, useCatalogSearch } from '../panels/search.ts';

export function SetsView() {
  const route = useUI(s => s.route);
  const set = useApp(s => (route.id ? s.sets[route.id] : undefined), Object.is);
  if (route.id && set) return <SetEditor set={set} key={set.id} />;
  return <SetList />;
}

function SetList() {
  const sets = useApp(s => s.sets, Object.is);
  const tracks = useApp(s => s.tracks, Object.is);
  const list = Object.values(sets).sort((a, b) => b.updatedAt - a.updatedAt);
  const newSet = () => { const id = createSet(`Set ${list.length + 1}`); navigate({ view: 'sets', id }); };
  return (
    <div className="sets">
      <header className="view-head">
        <div className="view-title"><h1>Sets</h1><span className="muted">{list.length || ''}</span></div>
        <Button variant="primary" icon={<Plus size={15} />} onClick={newSet}>New set</Button>
      </header>
      {!list.length ? (
        <Empty icon={<ListMusic size={28} />} title="No sets yet" actions={<Button variant="primary" icon={<Plus size={15} />} onClick={newSet}>New set</Button>}>
          A set is an ordered run of songs. Build one by hand, from a path on the map, or from the longest chain of your saved transitions.
        </Empty>
      ) : (
        <div className="set-grid">
          {list.map(st => {
            const ts = st.items.map(i => tracks[i.trackId]).filter(Boolean) as Track[];
            const dur = ts.reduce((a, t) => a + (t.durationMs ?? 0), 0);
            return (
              <button key={st.id} className="set-card" onClick={() => navigate({ view: 'sets', id: st.id })}>
                <span className="mosaic">{[0, 1, 2, 3].map(i => <Artwork key={i} track={ts[i]} size={84} />)}</span>
                <span className="set-card-name">{st.name}</span>
                <span className="muted small">{ts.length} songs{dur ? ' · ' + fmtDuration(dur) : ''}</span>
                <KeyStrip tracks={ts} />
              </button>
            );
          })}
        </div>
      )}
    </div>
  );
}

function KeyStrip({ tracks }: { tracks: Track[] }) {
  if (!tracks.length) return <span className="keystrip" />;
  return <span className="keystrip">{tracks.map((t, i) => <i key={i} style={{ background: keyColor(trackKey(t), 0.9) }} />)}</span>;
}

function SetEditor({ set }: { set: DJSet }) {
  const tracks = useApp(s => s.tracks, Object.is);
  const links = useApp(s => s.links, Object.is);
  const g = useGraph();
  const am = amStore.use(s => s.status);
  const p = usePlayer(s => ({ mode: s.mode, playing: s.playing, setId: s.chainSetId, plan: s.plan, loading: s.loading }));
  const rows = useMemo(() => setRows(set), [set, tracks, links]);
  const dur = rows.reduce((a, r) => a + (r.track.durationMs ?? 0), 0);
  const bpms = rows.map(r => trackBpm(r.track)).filter(Boolean) as number[];
  const [hover, setHover] = useState<number | null>(null);
  const [dragFrom, setDragFrom] = useState<number | null>(null);
  const [dropAt, setDropAt] = useState<number | null>(null);
  const playingThis = p.mode === 'chain' && p.setId === set.id;
  const curIdx = useChainRow(playingThis);

  const mix = () => playChain(set.items.map((it, i) => {
    const l = set.items[i + 1] ? findLink(it.trackId, set.items[i + 1].trackId) : undefined;
    return { trackId: it.trackId, technique: l?.technique, bars: l?.bars, linkId: l?.id, mashup: l?.kind === 'mashup', index: i };
  }), 'set', { setId: set.id });

  const last = rows[rows.length - 1]?.track;
  const nexts = last ? (g.out.get(last.id) ?? []).filter(e => !set.items.some(i => i.trackId === e.to)) : [];
  const fits = useMemo(() => {
    if (!last) return [];
    const inSet = new Set(set.items.map(i => i.trackId));
    const linked = new Set(nexts.map(e => e.to));
    return Object.values(tracks).filter(t => !inSet.has(t.id) && !linked.has(t.id) && (trackKey(t) || trackBpm(t)))
      .map(t => ({ t, s: compatScore(trackKey(last), trackKey(t), trackBpm(last), trackBpm(t)) })).filter(x => x.s >= 0.7)
      .sort((a, b) => b.s - a.s).slice(0, 6).map(x => x.t);
  }, [last, tracks, set.items, nexts]);

  const onDrop = (e: React.DragEvent, at: number) => {
    e.preventDefault();
    const data = e.dataTransfer.getData('application/x-segue-tracks');
    if (data) { addToSet(set.id, JSON.parse(data), at); }
    else if (dragFrom != null) { moveInSet(set.id, dragFrom, at > dragFrom ? at - 1 : at); }
    setDragFrom(null); setDropAt(null);
  };

  const exportItems = () => [
    { label: 'Copy tracklist', icon: <Copy size={15} />, onSelect: () => { navigator.clipboard.writeText(exportText(set)); toast('Tracklist copied'); } },
    { label: 'Copy share link', icon: <LinkIcon size={15} />, onSelect: () => copyLater(shareLink(set), 'Share link copied') },
    { label: 'Print set sheet', icon: <Printer size={15} />, onSelect: () => printSheet(set) },
    { divider: true, label: '' },
    { label: 'Text (.txt)', icon: <FileText size={15} />, onSelect: () => download(fname(set, 'txt'), exportText(set, { times: true })) },
    { label: 'Spreadsheet (.csv)', icon: <Sheet size={15} />, onSelect: () => download(fname(set, 'csv'), exportCsv(set), 'text/csv') },
    { label: 'Playlist with Apple Music links (.m3u8)', icon: <ListMusic size={15} />, onSelect: () => download(fname(set, 'm3u8'), exportM3u(set), 'audio/x-mpegurl') },
    { label: 'Segue file (.json)', icon: <Download size={15} />, onSelect: () => download(fname(set, 'segue.json'), exportJson(set), 'application/json') },
    { divider: true, label: '' },
    { label: 'Save to Apple Music', icon: <Music2 size={15} />, disabled: am !== 'authorized', hint: am !== 'authorized' ? 'Sign in' : undefined, onSelect: async () => {
      const ids = rows.map(r => r.track.appleId).filter((x): x is string => !!x && !x.startsWith('lib-'));
      try { await createLibraryPlaylist(set.name, 'Planned in Segue', ids); toast(`“${set.name}” is in your Apple Music library`); }
      catch (e: any) { toast('Apple Music: ' + (e?.message || 'could not create the playlist'), undefined, 'error'); }
    } },
  ];

  return (
    <div className="set-ed">
      <header className="view-head set-head">
        <button className="back" onClick={() => navigate({ view: 'sets' })} aria-label="All sets"><ChevronLeft size={18} /></button>
        <div className="set-title">
          <InlineEdit value={set.name} onSave={v => updateSet(set.id, { name: v || 'Untitled set' })} className="h1-edit" />
          <span className="muted small">{rows.length} songs{dur ? ' · ' + fmtDuration(dur) : ''}{bpms.length ? ` · ${Math.round(Math.min(...bpms))}–${Math.round(Math.max(...bpms))} BPM` : ''}</span>
        </div>
        <div className="set-actions">
          <Button variant="primary" icon={playingThis && p.playing ? <Pause size={15} /> : p.loading && playingThis ? <Spinner /> : <Headphones size={15} />} disabled={rows.length < 2}
            onClick={() => (playingThis ? togglePlay() : mix())} title="Hear the set as a mix of the previews, beatmatched">
            {playingThis ? (p.playing ? 'Pause mix' : 'Resume') : 'Play mix'}
          </Button>
          <Menu width={240} trigger={open => <Button icon={<Download size={15} />} onClick={open}>Export</Button>} items={exportItems} />
          <Menu trigger={open => <Button variant="ghost" icon={<MoreHorizontal size={16} />} onClick={open} aria-label="More" />} items={() => [
            { label: 'Duplicate', icon: <Copy size={15} />, onSelect: () => { const id = createSet(set.name + ' copy', set.items.map(i => i.trackId)); navigate({ view: 'sets', id }); } },
            { label: 'Extend with longest chain', icon: <Waypoints size={15} />, disabled: !last, onSelect: () => {
              const chain = longestChain(g, last!.id, 80, new Set(set.items.map(i => i.trackId)));
              if (chain.nodes.length < 2) { toast('No saved transitions to follow'); return; }
              addToSet(set.id, chain.nodes.slice(1)); toast(`Added ${chain.nodes.length - 1} songs`);
            } },
            { divider: true, label: '' },
            { label: 'Delete set', icon: <Trash2 size={15} />, danger: true, onSelect: () => { deleteSet(set.id); navigate({ view: 'sets' }); toast('Set deleted', { label: 'Undo', run: () => undo() }); } },
          ]} />
        </div>
      </header>

      <div className="set-body">
        {rows.length > 1 && <FlowChart rows={rows.map(r => r.track)} hover={hover} onHover={setHover} current={curIdx} />}

        <ol className="set-list" onDragOver={e => { e.preventDefault(); if (!rows.length) setDropAt(0); }} onDrop={e => onDrop(e, dropAt ?? rows.length)}>
          {rows.map((r, i) => {
            const t = r.track;
            const next = rows[i + 1]?.track;
            const item = set.items[r.i];
            return (
              <li key={item.id} className={`set-item${hover === i ? ' is-hover' : ''}${curIdx === r.i ? ' is-current' : ''}${dropAt === i ? ' drop-before' : ''}`}
                onMouseEnter={() => setHover(i)} onMouseLeave={() => setHover(null)}
                onDragOver={e => { e.preventDefault(); const rect = e.currentTarget.getBoundingClientRect(); setDropAt(e.clientY < rect.top + rect.height / 2 ? i : i + 1); }}>
                <div className="set-row" style={{ '--k': keyColor(trackKey(t)) } as CSSProperties} onClick={() => select({ type: 'track', id: t.id })}
                  draggable onDragStart={e => { setDragFrom(i); e.dataTransfer.effectAllowed = 'move'; e.dataTransfer.setData('text/plain', String(i)); }} onDragEnd={() => { setDragFrom(null); setDropAt(null); }}>
                  <span className="grip"><GripVertical size={14} /></span>
                  <span className="set-n">{String(i + 1).padStart(2, '0')}</span>
                  <Artwork track={t} size={40} />
                  <span className="set-text"><span className="t1">{t.title}</span><span className="t2">{t.artist}</span></span>
                  <KeyBadge k={trackKey(t)} size="sm" />
                  <Bpm bpm={trackBpm(t)} />
                  <Energy value={trackEnergy(t)} compact />
                  <span className="set-time muted">{fmtTime(r.start)}</span>
                  <span className="set-row-act" onClick={e => e.stopPropagation()}>
                    <Menu trigger={open => <button className="icon-btn" onClick={open} aria-label="Song options"><MoreHorizontal size={15} /></button>} items={[
                      { label: 'Move up', icon: <ArrowUp size={15} />, disabled: i === 0, onSelect: () => moveInSet(set.id, r.i, r.i - 1) },
                      { label: 'Move down', icon: <ArrowDown size={15} />, disabled: i === rows.length - 1, onSelect: () => moveInSet(set.id, r.i, r.i + 1) },
                      { label: 'Show on map', icon: <Waypoints size={15} />, onSelect: () => navigate({ view: 'map', id: t.id }) },
                      { label: 'Remove from set', icon: <X size={15} />, danger: true, onSelect: () => removeFromSet(set.id, item.id) },
                    ]} />
                  </span>
                </div>
                {next && <TransitionRow a={t} b={next} />}
              </li>
            );
          })}
          {dropAt === rows.length && rows.length > 0 && <li className="drop-end" />}
        </ol>

        <AddSongs set={set} />

        {last && (nexts.length > 0 || fits.length > 0) && (
          <section className="continue">
            <h3>After {last.title}</h3>
            <div className="continue-grid">
              {nexts.map(e => { const t = tracks[e.to]; return t && <ContinueCard key={e.link.id} t={t} from={last} rating={e.link.rating} onAdd={() => addToSet(set.id, [t.id])} />; })}
              {fits.map(t => <ContinueCard key={t.id} t={t} from={last} onAdd={() => addToSet(set.id, [t.id])} unsaved />)}
            </div>
          </section>
        )}
      </div>
    </div>
  );
}

/** Row index of the song carrying a playing set mix, ticking while it plays. */
function useChainRow(on: boolean): number {
  const [idx, setIdx] = useState(-1);
  useEffect(() => {
    if (!on) { setIdx(-1); return; }
    let raf = 0;
    const tick = () => {
      const pl = player.get().plan;
      if (pl) { const t = pl.tracks[chainIndexAt(pl, audioTime())]; setIdx(t?.index ?? -1); }
      raf = requestAnimationFrame(tick);
    };
    tick();
    return () => cancelAnimationFrame(raf);
  }, [on]);
  return idx;
}

/** Copies text that's still being made, keeping Safari's click permission. */
function copyLater(text: Promise<string>, done: string) {
  const fallback = (t: string) => { window.prompt('Copy this link', t); };
  try {
    if (typeof ClipboardItem !== 'undefined' && navigator.clipboard?.write) {
      navigator.clipboard.write([new ClipboardItem({ 'text/plain': text.then(t => new Blob([t], { type: 'text/plain' })) })])
        .then(() => toast(done)).catch(() => text.then(fallback));
      return;
    }
  } catch { /* fall through */ }
  text.then(t => navigator.clipboard.writeText(t).then(() => toast(done)).catch(() => fallback(t)));
}

function ContinueCard({ t, from, rating, onAdd, unsaved }: { t: Track; from: Track; rating?: number; onAdd: () => void; unsaved?: boolean }) {
  return (
    <button className={`cont-card${unsaved ? ' is-unsaved' : ''}`} onClick={onAdd} title={unsaved ? 'Fits by key and tempo' : 'Saved transition'}>
      <Artwork track={t} size={40} />
      <span className="cont-text"><span className="t1">{t.title}</span><span className="t2">{t.artist}</span></span>
      <span className="cont-meta">{rating ? <Flames value={rating} readOnly size={11} /> : null}<RelationChips a={from} b={t} compact /></span>
      <Plus size={15} className="cont-plus" />
    </button>
  );
}

function TransitionRow({ a, b }: { a: Track; b: Track }) {
  const link = useApp(() => findLink(a.id, b.id), Object.is);
  const kr = keyRelation(trackKey(a), trackKey(b));
  const tr = tempoRelation(trackBpm(a), trackBpm(b));
  const score = Math.min(kr.score, tr?.score ?? 1);
  const proven = !!link && (link.rating > 0 || link.status !== 'idea');
  return (
    <div className={`trans trans-${score >= 0.85 ? 'good' : score >= 0.5 ? 'ok' : 'bad'}${link ? ' is-saved' : ''}`}>
      <span className="trans-line" style={{ '--a': keyColor(trackKey(a)), '--b': keyColor(trackKey(b)) } as CSSProperties} />
      <button className="trans-aud" title="Audition this transition" onClick={() => auditionPair(a.id, b.id, { technique: link?.technique, bars: link?.bars, linkId: link?.id, mashup: link?.kind === 'mashup' })}><Headphones size={13} /></button>
      <RelationChips a={a} b={b} compact neutral={proven} />
      {link ? (
        <button className="trans-link" onClick={() => select({ type: 'link', id: link.id })}>
          {link.kind === 'mashup' && <b>×</b>}
          {link.rating > 0 ? <Flames value={link.rating} readOnly size={11} /> : <span className="muted">{STATUS_LABEL[link.status]}</span>}
          {link.technique && <span className="muted">{TECHNIQUES.find(x => x.id === link.technique)?.label}</span>}
          {link.notes && <span className="trans-note">{link.notes}</span>}
        </button>
      ) : (
        <button className="trans-save" onClick={() => { const id = addLink(a.id, b.id); select({ type: 'link', id }); }}>Save transition</button>
      )}
    </div>
  );
}

function AddSongs({ set }: { set: DJSet }) {
  const tracksMap = useApp(s => s.tracks, Object.is);
  const [q, setQ] = useState('');
  const cat = useCatalogSearch(q);
  const all = useMemo(() => Object.values(tracksMap), [tracksMap]);
  const res = q.trim() ? crateMatches(all, q, 6) : [];
  const have = new Set(all.map(t => t.appleId));
  const catRes = cat.results.filter(c => !have.has(c.appleId)).slice(0, 5);
  return (
    <div className="addsongs">
      <div className="search-input"><Search size={15} /><input value={q} onChange={e => setQ(e.target.value)} placeholder="Add a song from your crate or Apple Music" />{cat.pending && <Spinner />}</div>
      {(res.length > 0 || catRes.length > 0) && (
        <div className="addsongs-list">
          {res.map(t => <button key={t.id} className="pick-row" onClick={() => { addToSet(set.id, [t.id]); setQ(''); }}><Artwork track={t} size={32} /><span className="pick-text"><span className="pick-title">{t.title}</span><span className="pick-sub">{t.artist}</span></span><KeyBadge k={trackKey(t)} size="sm" /><Plus size={14} /></button>)}
          {catRes.map(c => <button key={c.appleId} className="pick-row" onClick={() => { const ids = addCandidates([c], { kind: 'search', label: q }); addToSet(set.id, ids); setQ(''); }}><Artwork track={c} size={32} /><span className="pick-text"><span className="pick-title">{c.title}</span><span className="pick-sub">{c.artist} · Apple Music</span></span><Plus size={14} /></button>)}
        </div>
      )}
    </div>
  );
}

function FlowChart({ rows, hover, onHover, current }: { rows: Track[]; hover: number | null; onHover: (i: number | null) => void; current: number }) {
  const W = 1000, H = 150, padX = 44, top = 18, bottom = 38;
  const n = rows.length;
  const x = (i: number) => padX + (n === 1 ? (W - 2 * padX) / 2 : (i * (W - 2 * padX)) / (n - 1));
  const energies = rows.map(t => trackEnergy(t));
  const bpms = rows.map(t => trackBpm(t));
  const bv = bpms.filter(Boolean) as number[];
  const bMin = bv.length ? Math.min(...bv) - 4 : 100, bMax = bv.length ? Math.max(...bv) + 4 : 140;
  const yE = (e: number) => top + (1 - (e - 1) / 9) * (H - top - bottom);
  const yB = (b: number) => top + (1 - (b - bMin) / Math.max(1, bMax - bMin)) * (H - top - bottom);
  const smooth = (pts: [number, number][]) => pts.reduce((d, p, i) => {
    if (!i) return `M${p[0]},${p[1]}`;
    const q = pts[i - 1]; const mx = (q[0] + p[0]) / 2;
    return d + ` C${mx},${q[1]} ${mx},${p[1]} ${p[0]},${p[1]}`;
  }, '');
  const ePts = energies.map((e, i) => (e ? [x(i), yE(e)] as [number, number] : null)).filter(Boolean) as [number, number][];
  const bPts = bpms.map((b, i) => (b ? [x(i), yB(b)] as [number, number] : null)).filter(Boolean) as [number, number][];
  return (
    <div className="flow">
      <div className="flow-legend"><span className="lg-e">Energy</span><span className="lg-b">BPM</span><span className="lg-k">Key</span></div>
      <svg viewBox={`0 0 ${W} ${H}`} preserveAspectRatio="none" className="flow-svg" onMouseLeave={() => onHover(null)}>
        <defs>
          <linearGradient id="eFill" x1="0" x2="0" y1="0" y2="1"><stop offset="0" stopColor="var(--accent)" stopOpacity="0.28" /><stop offset="1" stopColor="var(--accent)" stopOpacity="0" /></linearGradient>
        </defs>
        {[0.25, 0.5, 0.75].map(f => <line key={f} x1={0} x2={W} y1={top + f * (H - top - bottom)} y2={top + f * (H - top - bottom)} className="flow-grid" />)}
        {ePts.length > 1 && <path d={smooth(ePts) + ` L${ePts[ePts.length - 1][0]},${H - bottom} L${ePts[0][0]},${H - bottom} Z`} fill="url(#eFill)" />}
        {ePts.length > 1 && <path d={smooth(ePts)} className="flow-e" />}
        {bPts.length > 1 && <path d={smooth(bPts)} className="flow-b" />}
        {rows.map((t, i) => (
          <g key={i} onMouseEnter={() => onHover(i)}>
            <rect x={x(i) - (W / n) / 2} y={0} width={W / n} height={H} fill="transparent" />
            {(hover === i || current === i) && <line x1={x(i)} x2={x(i)} y1={top - 6} y2={H - bottom + 4} className="flow-cursor" />}
            {energies[i] && <circle cx={x(i)} cy={yE(energies[i]!)} r={hover === i ? 4.5 : 3} className="flow-dot-e" />}
            {bpms[i] && <circle cx={x(i)} cy={yB(bpms[i]!)} r={hover === i ? 3.5 : 2.2} className="flow-dot-b" />}
            <rect x={x(i) - Math.min(20, (W / n) * 0.42)} y={H - bottom + 10} width={Math.min(40, (W / n) * 0.84)} height={17} rx={4} fill={keyColor(trackKey(t), hover === i ? 1 : 0.82)} />
          </g>
        ))}
      </svg>
      <div className="flow-keys">{rows.map((t, i) => <span key={i} style={{ left: `${(x(i) / W) * 100}%` }} className={hover === i ? 'is-hover' : ''}>{trackKey(t) ? formatKey(trackKey(t)) : ''}</span>)}</div>
    </div>
  );
}

const fname = (s: DJSet, ext: string) => s.name.replace(/[^\w\- ]+/g, '').trim().replace(/\s+/g, '-').toLowerCase() + '.' + ext;

function printSheet(set: DJSet) {
  const rows = setRows(set);
  const esc = (s: string) => s.replace(/[&<>"]/g, c => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' }[c]!));
  const html = `<div class="sheet"><header><h1>${esc(set.name)}</h1><p>${rows.length} songs${set.date ? ' · ' + esc(set.date) : ''}</p></header><table>${rows.map(r => {
    const k = trackKey(r.track), b = trackBpm(r.track);
    const l = r.link;
    return `<tr><td class="n">${r.i + 1}</td><td class="k" style="--k:${keyColor(k)}">${k ? formatKey(k) : ''}</td><td class="b">${b ? Math.round(b) : ''}</td><td><b>${esc(r.track.title)}</b><br><span>${esc(r.track.artist)}</span></td><td class="t">${fmtTime(r.start)}</td></tr>${l ? `<tr class="tr"><td></td><td colspan="4">↳ ${esc([l.technique ? TECHNIQUES.find(x => x.id === l.technique)?.label ?? '' : '', l.rating ? '🔥'.repeat(l.rating) : '', l.notes ?? ''].filter(Boolean).join(' · '))}</td></tr>` : ''}`;
  }).join('')}</table></div>`;
  let el = document.getElementById('print-root');
  if (!el) { el = document.createElement('div'); el.id = 'print-root'; document.body.appendChild(el); }
  el.innerHTML = html;
  setTimeout(() => window.print(), 50);
}

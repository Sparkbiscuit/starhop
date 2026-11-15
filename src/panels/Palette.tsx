import { useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { createPortal } from 'react-dom';
import { Search, Map as MapIcon, Disc3, ListMusic, CircleDot, Download, Settings2, Plus, Waypoints, Target, CornerDownLeft } from 'lucide-react';
import { useApp, addCandidates, createSet } from '../lib/state.ts';
import { ui, useUI, navigate, select } from '../lib/ui.ts';
import type { Candidate, Track } from '../lib/model.ts';
import { Artwork, TrackMeta } from '../components/music.tsx';
import { Spinner } from '../components/ui.tsx';
import { crateMatches, useCatalogSearch } from './search.ts';

interface Item { id: string; section: string; render: ReactNode; run: () => void }

export function Palette() {
  const open = useUI(s => s.palette);
  const mode = useUI(s => s.paletteMode ?? 'go');
  if (!open) return null;
  return <PaletteInner mode={mode} />;
}

function PaletteInner({ mode }: { mode: 'go' | 'target' }) {
  const [q, setQ] = useState(() => ui.get().paletteQuery ?? '');
  const [idx, setIdx] = useState(0);
  const tracksMap = useApp(s => s.tracks, Object.is);
  const sets = useApp(s => s.sets, Object.is);
  const tracks = useMemo(() => Object.values(tracksMap), [tracksMap]);
  const cat = useCatalogSearch(q, mode === 'go');
  const input = useRef<HTMLInputElement>(null);
  const list = useRef<HTMLDivElement>(null);
  const close = () => ui.set(s => ({ ...s, palette: false, paletteMode: 'go', paletteQuery: undefined }));

  useEffect(() => { input.current?.focus(); }, []);

  const items: Item[] = useMemo(() => {
    const out: Item[] = [];
    const goTrack = (t: Track) => {
      close();
      if (mode === 'target') { ui.set(s => ({ ...s, target: t.id })); return; }
      select({ type: 'track', id: t.id }, false);
      navigate({ view: 'map', id: t.id });
    };
    const crate = q.trim() ? crateMatches(tracks, q, 30) : [...tracks].sort((a, b) => b.updatedAt - a.updatedAt).slice(0, 8);
    for (const t of crate) out.push({ id: t.id, section: q.trim() ? 'Your crate' : 'Recent', run: () => goTrack(t), render: <TrackItem t={t} /> });
    if (mode === 'go') {
      const have = new Set(tracks.map(t => t.appleId));
      for (const c of cat.results.filter(c => !have.has(c.appleId)).slice(0, 8)) {
        out.push({ id: 'am' + c.appleId, section: 'Apple Music', render: <CandItem c={c} />, run: () => { const [id] = addCandidates([c], { kind: 'search', label: q }); close(); navigate({ view: 'map', id }); select({ type: 'track', id }, false); } });
      }
      const cmds: { label: string; icon: ReactNode; run: () => void; k?: string }[] = [
        { label: 'Map', icon: <MapIcon size={16} />, run: () => navigate({ view: 'map' }) },
        { label: 'Network', icon: <Waypoints size={16} />, run: () => navigate({ view: 'network' }) },
        { label: 'Crate', icon: <Disc3 size={16} />, run: () => navigate({ view: 'crate' }) },
        { label: 'Sets', icon: <ListMusic size={16} />, run: () => navigate({ view: 'sets' }) },
        { label: 'Key wheel', icon: <CircleDot size={16} />, run: () => navigate({ view: 'wheel' }) },
        { label: 'Import', icon: <Download size={16} />, run: () => navigate({ view: 'import' }) },
        { label: 'Settings', icon: <Settings2 size={16} />, run: () => navigate({ view: 'settings' }) },
        { label: 'New set', icon: <Plus size={16} />, run: () => { const id = createSet('New set'); navigate({ view: 'sets', id }); } },
        ...Object.values(sets).map(st => ({ label: st.name, icon: <ListMusic size={16} />, run: () => navigate({ view: 'sets', id: st.id }) })),
      ];
      const qq = q.trim().toLowerCase();
      for (const c of cmds.filter(c => !qq || c.label.toLowerCase().includes(qq)).slice(0, qq ? 6 : 8)) {
        out.push({ id: 'cmd' + c.label, section: 'Go to', run: () => { close(); c.run(); }, render: <span className="pal-cmd">{c.icon}<span>{c.label}</span></span> });
      }
    }
    return out;
  }, [q, tracks, cat.results, mode, sets]);

  useEffect(() => setIdx(0), [q]);
  useEffect(() => {
    list.current?.querySelector('.pal-item.is-on')?.scrollIntoView({ block: 'nearest' });
  }, [idx]);

  const onKey = (e: React.KeyboardEvent) => {
    if (e.key === 'ArrowDown') { e.preventDefault(); setIdx(i => Math.min(items.length - 1, i + 1)); }
    else if (e.key === 'ArrowUp') { e.preventDefault(); setIdx(i => Math.max(0, i - 1)); }
    else if (e.key === 'Enter') { e.preventDefault(); items[idx]?.run(); }
    else if (e.key === 'Escape') { e.preventDefault(); close(); }
  };

  let lastSection = '';
  return createPortal(
    <div className="modal-scrim pal-scrim" onMouseDown={e => { if (e.target === e.currentTarget) close(); }}>
      <div className="palette" role="dialog" aria-label="Search">
        <div className="pal-input">
          {mode === 'target' ? <Target size={17} /> : <Search size={17} />}
          <input ref={input} value={q} onChange={e => setQ(e.target.value)} onKeyDown={onKey} placeholder={mode === 'target' ? 'Find paths to…' : 'Search your crate, Apple Music, or jump to…'} spellCheck={false} />
          {cat.pending && <Spinner />}
        </div>
        <div className="pal-list" ref={list}>
          {items.map((it, i) => {
            const head = it.section !== lastSection ? <div className="pal-section" key={'s' + it.section}>{it.section}</div> : null;
            lastSection = it.section;
            return [head, (
              <div key={it.id} className={`pal-item${i === idx ? ' is-on' : ''}`} onMouseMove={() => setIdx(i)} onClick={() => it.run()}>
                {it.render}
                {i === idx && <CornerDownLeft size={14} className="pal-enter" />}
              </div>
            )];
          })}
          {!items.length && <div className="pal-empty">{cat.error ?? (q.trim().length >= 2 && !cat.pending ? 'Nothing found' : 'Type to search')}</div>}
        </div>
      </div>
    </div>,
    document.body,
  );
}

function TrackItem({ t }: { t: Track }) {
  return (
    <span className="pal-track">
      <Artwork track={t} size={34} />
      <span className="pal-text"><span className="pal-title">{t.title}</span><span className="pal-sub">{t.artist}</span></span>
      <TrackMeta t={t} />
    </span>
  );
}
function CandItem({ c }: { c: Candidate }) {
  return (
    <span className="pal-track">
      <Artwork track={c} size={34} />
      <span className="pal-text"><span className="pal-title">{c.title}</span><span className="pal-sub">{c.artist}{c.album && c.album !== c.title ? ' · ' + c.album : ''}</span></span>
      <span className="pal-add"><Plus size={13} /> Add</span>
    </span>
  );
}

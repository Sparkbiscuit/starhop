import { useEffect, useMemo, useRef, useState } from 'react';
import { Search, ArrowRight, Plus, Link2, Headphones, Play } from 'lucide-react';
import { auditionPair, playPreview } from '../lib/audio/engine.ts';
import { useApp, addLink, addCandidates, findLink } from '../lib/state.ts';
import { ui, useUI, select, toast } from '../lib/ui.ts';
import type { Candidate, Track, TrackId } from '../lib/model.ts';
import { trackBpm, trackKey } from '../lib/model.ts';
import { compatScore } from '../lib/camelot.ts';
import { Artwork, RelationChips, TrackMeta, KeyBadge, Bpm } from '../components/music.tsx';
import { Modal, Segmented, Spinner } from '../components/ui.tsx';
import { crateMatches, useCatalogSearch } from './search.ts';

export function LinkPicker() {
  const lp = useUI(s => s.linkPicker);
  if (!lp) return null;
  return <Picker from={lp.from} dir={lp.dir} />;
}

function Picker({ from, dir }: { from: TrackId; dir: 'out' | 'in' }) {
  const tracksMap = useApp(s => s.tracks, Object.is);
  const base = tracksMap[from];
  const [q, setQ] = useState('');
  const [kind, setKind] = useState<'transition' | 'mashup'>('transition');
  const cat = useCatalogSearch(q);
  const input = useRef<HTMLInputElement>(null);
  useEffect(() => { input.current?.focus(); }, []);
  const close = () => ui.set(s => ({ ...s, linkPicker: null }));

  const crate = useMemo(() => {
    const all = Object.values(tracksMap).filter(t => t.id !== from);
    if (q.trim()) return crateMatches(all, q, 40);
    const bk = trackKey(base), bb = trackBpm(base);
    return all
      .map(t => ({ t, s: dir === 'out' ? compatScore(bk, trackKey(t), bb, trackBpm(t)) : compatScore(trackKey(t), bk, trackBpm(t), bb) }))
      .sort((a, b) => b.s - a.s)
      .slice(0, 60)
      .map(x => x.t);
  }, [tracksMap, q, from, base, dir]);

  const pick = (id: TrackId) => {
    const [a, b] = dir === 'out' ? [from, id] : [id, from];
    const existed = findLink(a, b);
    const lid = addLink(a, b, existed ? {} : { kind });
    close();
    select({ type: 'link', id: lid });
    toast(existed ? 'Already linked' : kind === 'mashup' ? 'Mashup saved' : 'Transition saved');
  };
  const pickCand = (c: Candidate) => { const [id] = addCandidates([c], { kind: 'search', label: q }); pick(id); };
  const have = new Set(Object.values(tracksMap).map(t => t.appleId));
  const catalog = cat.results.filter(c => !have.has(c.appleId)).slice(0, 10);

  return (
    <Modal open onClose={close} width={620} className="picker"
      title={<span className="picker-title"><Artwork track={base} size={28} /><span>{dir === 'out' ? <>After <b>{base?.title}</b></> : <>Before <b>{base?.title}</b></>}</span></span>}>
      <div className="picker-bar">
        <div className="search-input"><Search size={15} /><input ref={input} value={q} onChange={e => setQ(e.target.value)} placeholder="Search your crate or Apple Music" spellCheck={false} />{cat.pending && <Spinner />}</div>
        <Segmented size="sm" value={kind} onChange={setKind} options={[{ value: 'transition', label: 'Transition' }, { value: 'mashup', label: 'Mashup' }]} />
      </div>
      {base && !q && (
        <div className="picker-hint"><KeyBadge k={trackKey(base)} size="sm" /><Bpm bpm={trackBpm(base)} unit /><span>Best matches first</span></div>
      )}
      <div className="picker-list">
        {crate.map(t => <PickRow key={t.id} t={t} base={base} dir={dir} onPick={() => pick(t.id)} linked={!!(dir === 'out' ? findLink(from, t.id) : findLink(t.id, from))} />)}
        {!!catalog.length && <div className="pal-section">Apple Music</div>}
        {catalog.map(c => (
          <div key={c.appleId} className="pick-row" role="button" tabIndex={0} onClick={() => pickCand(c)}>
            {c.previewUrl ? <button className="pick-aud" title="Preview" onClick={e => { e.stopPropagation(); playPreview('cand:' + c.appleId, 0, { id: 'cand:' + c.appleId, previewUrl: c.previewUrl }); }}><Play size={13} /></button> : <span className="pick-aud is-off" />}
            <Artwork track={c} size={38} />
            <span className="pick-text"><span className="pick-title">{c.title}</span><span className="pick-sub">{c.artist}</span></span>
            <span className="pal-add"><Plus size={13} /> Add</span>
          </div>
        ))}
        {!crate.length && !catalog.length && <div className="pal-empty">{cat.error ?? (q ? (cat.pending ? 'Searching…' : 'Nothing found') : 'Your crate is empty')}</div>}
      </div>
    </Modal>
  );
}

function PickRow({ t, base, dir, onPick, linked }: { t: Track; base?: Track; dir: 'out' | 'in'; onPick: () => void; linked: boolean }) {
  return (
    <div className="pick-row" role="button" tabIndex={0} onClick={onPick} onKeyDown={e => { if (e.key === 'Enter') onPick(); }}>
      {base && t.previewUrl && base.previewUrl
        ? <button className="pick-aud" title="Hear the transition" onClick={e => { e.stopPropagation(); if (dir === 'out') auditionPair(base.id, t.id); else auditionPair(t.id, base.id); }}><Headphones size={14} /></button>
        : <span className="pick-aud is-off" />}
      <Artwork track={t} size={38} />
      <span className="pick-text"><span className="pick-title">{t.title}</span><span className="pick-sub">{t.artist}</span></span>
      {linked && <span className="pick-linked" title="Already linked"><Link2 size={13} /></span>}
      <RelationChips a={dir === 'out' ? base : t} b={dir === 'out' ? t : base} compact />
      <TrackMeta t={t} />
      <ArrowRight size={14} className="pick-go" />
    </div>
  );
}

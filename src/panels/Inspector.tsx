import { useMemo, type CSSProperties } from 'react';
import { X, Play, Pause, Headphones, ArrowRight, ArrowLeftRight, Trash2, ExternalLink, Music2, ListPlus, Plus, PencilLine, Crosshair, Map as MapIcon, Star, AlertTriangle, RefreshCw, Shuffle } from 'lucide-react';
import { useApp, updateTrack, updateLink, deleteLink, reverseLink, deleteTracks, replaceTrack, undo, addLink } from '../lib/state.ts';
import { ui, useUI, select, closeInspector, toast, navigate } from '../lib/ui.ts';
import { useGraph } from '../lib/hooks.ts';
import type { Link, Track, TrackId } from '../lib/model.ts';
import { trackBpm, trackKey, trackEnergy, TECHNIQUES, STATUS_LABEL } from '../lib/model.ts';
import { keyColor, compatScore, formatKey, musicalLong, keyRelation, tempoRelation } from '../lib/camelot.ts';
import { fmtTime, parseTime, artworkUrl } from '../lib/util.ts';
import { Artwork, KeyBadge, Bpm, Energy, Flames, RelationChips, TrackMeta } from '../components/music.tsx';
import { Button, Segmented, InlineEdit, Menu } from '../components/ui.tsx';
import { Waveform } from '../components/Waveform.tsx';
import { usePlayer, togglePlay, auditionPair, previewPosition, seekPreview, playFull, playPreview } from '../lib/audio/engine.ts';
import { amStore } from '../lib/musickit.ts';
import { analysisStore, reanalyze } from '../lib/audio/analysis.ts';

export function Inspector() {
  const sel = useUI(s => s.selection);
  const open = useUI(s => s.inspector);
  const track = useApp(s => (sel?.type === 'track' ? s.tracks[sel.id] : undefined), Object.is);
  const link = useApp(s => (sel?.type === 'link' ? s.links[sel.id] : undefined), Object.is);
  if (!open || (!track && !link)) return null;
  return (
    <aside className="inspector" aria-label="Details">
      <button className="insp-close" onClick={closeInspector} aria-label="Close"><X size={16} /></button>
      {track && <TrackInspector t={track} key={track.id} />}
      {link && <LinkInspector l={link} key={link.id} />}
    </aside>
  );
}

function TrackInspector({ t }: { t: Track }) {
  const g = useGraph();
  const tracks = useApp(s => s.tracks, Object.is);
  const p = usePlayer(s => ({ trackId: s.trackId, playing: s.playing, mode: s.mode, loading: s.loading }));
  const am = amStore.use(s => s.status);
  const analyzing = analysisStore.use(s => s.running.includes(t.id) || s.queue.includes(t.id));
  const isMe = p.trackId === t.id && p.mode === 'preview';
  const outs = g.out.get(t.id) ?? [];
  const ins = g.inn.get(t.id) ?? [];
  const k = trackKey(t), bpm = trackBpm(t);
  const fits = useMemo(() => {
    if (!k && !bpm) return [];
    const linked = new Set([...outs.map(e => e.to), ...ins.map(e => e.from), t.id]);
    return Object.values(tracks).filter(x => !linked.has(x.id) && (trackKey(x) || trackBpm(x)))
      .map(x => ({ x, s: compatScore(k, trackKey(x), bpm, trackBpm(x)) })).filter(z => z.s >= 0.7)
      .sort((a, b) => b.s - a.s).slice(0, 6).map(z => z.x);
  }, [tracks, k, bpm, outs, ins, t.id]);
  const a = t.analysis;
  const alt = a?.keyCandidates?.[1];
  const art = artworkUrl(t.artwork, 400);

  return (
    <div className="insp" style={{ '--k': keyColor(k) } as CSSProperties}>
      {art && <div className="insp-ambient" style={{ backgroundImage: `url("${art}")` }} />}
      <header className="insp-head">
        <Artwork track={t} size={92} />
        <div className="insp-titles">
          <h2>{t.title}</h2>
          <p>{t.artist}</p>
          <p className="muted small">{[t.album !== t.title ? t.album : null, t.releaseDate?.slice(0, 4), t.genre].filter(Boolean).join(' · ')}</p>
        </div>
      </header>

      {t.origin?.confidence === 'check' && <MatchCheck t={t} />}

      <div className="stat-grid">
        <div className="stat"><span className="stat-l">Key</span><KeyBadge k={k} size="lg" pending={analyzing && !k} />{k && <span className="stat-s">{musicalLong(k)}</span>}</div>
        <div className="stat"><span className="stat-l">BPM</span><Bpm bpm={bpm} className="stat-v" /></div>
        <div className="stat"><span className="stat-l">Energy</span><span className="stat-v">{trackEnergy(t) ?? '—'}</span><Energy value={trackEnergy(t)} compact /></div>
        <div className="stat"><span className="stat-l">Length</span><span className="stat-v">{t.durationMs ? fmtTime(t.durationMs / 1000) : '—'}</span></div>
      </div>

      {t.previewUrl ? (
        <div className="insp-wave">
          <button className={`round-play${isMe && p.playing ? ' is-on' : ''}`} onClick={() => togglePlay(t.id)} aria-label="Preview">
            {isMe && p.playing ? <Pause size={16} fill="currentColor" /> : <Play size={16} fill="currentColor" />}
          </button>
          <Waveform trackId={t.id} height={46} progress={isMe ? () => { const pp = previewPosition(); return pp.pos / pp.dur; } : undefined}
            onSeek={f => { if (isMe) seekPreview(f * previewPosition().dur); else playPreview(t.id, f * 30); }} />
          <span className="muted small">30 s</span>
        </div>
      ) : <p className="muted small insp-note">No preview, so no automatic key or BPM. Set them in Edit.</p>}
      {a && !t.override?.key && (a.keyCandidates?.length ?? 0) > 1 && (
        <div className="alts small"><span className="muted">Key could also be</span>
          {a.keyCandidates.slice(1, 3).map(c => <button key={c.key.tonic + c.key.mode} onClick={() => { updateTrack(t.id, { override: { ...t.override, key: c.key } }); toast('Key set to ' + formatKey(c.key)); }}><KeyBadge k={c.key} size="sm" /></button>)}
          {(a.bpmCandidates?.length ?? 0) > 1 && <><span className="muted">· or</span>{a.bpmCandidates.slice(1, 2).map(c => <button key={c.bpm} className="alt-bpm" onClick={() => { updateTrack(t.id, { override: { ...t.override, bpm: Math.round(c.bpm * 10) / 10 } }); toast('BPM set to ' + Math.round(c.bpm)); }}>{Math.round(c.bpm)} BPM</button>)}</>}
        </div>
      )}
      {t.override?.key && <p className="alts small"><span className="muted">Key set by you</span><button className="link" onClick={() => updateTrack(t.id, { override: { ...t.override, key: undefined } })}>Use detected</button></p>}
      {t.analysisError && <p className="insp-note small"><AlertTriangle size={13} /> {t.analysisError} <button className="link" onClick={() => reanalyze(t.id)}>Retry</button></p>}

      <div className="insp-actions">
        <Button size="sm" variant="primary" icon={<Plus size={14} />} onClick={() => ui.set(s => ({ ...s, linkPicker: { from: t.id, dir: 'out' } }))}>Next</Button>
        <Button size="sm" icon={<ListPlus size={14} />} onClick={() => ui.set(s => ({ ...s, addToSet: [t.id] }))}>Set</Button>
        <Button size="sm" icon={<MapIcon size={14} />} onClick={() => navigate({ view: 'map', id: t.id })}>Map</Button>
        <Menu trigger={open => <Button size="sm" variant="ghost" icon={<PencilLine size={14} />} onClick={open}>More</Button>} items={() => [
          { label: 'Play full song', icon: <Music2 size={15} />, disabled: !t.appleId || am !== 'authorized', hint: am !== 'authorized' ? 'Apple Music' : undefined, onSelect: () => playFull(t.id) },
          { label: 'Open in Apple Music', icon: <ExternalLink size={15} />, disabled: !t.url, onSelect: () => window.open(t.url, '_blank', 'noopener') },
          { label: 'Add what leads in', icon: <ArrowRight size={15} style={{ transform: 'scaleX(-1)' }} />, onSelect: () => ui.set(s => ({ ...s, linkPicker: { from: t.id, dir: 'in' } })) },
          { label: 'Make target', icon: <Crosshair size={15} />, onSelect: () => { ui.set(s => ({ ...s, target: t.id })); navigate({ view: 'map' }); } },
          { label: 'Edit key, BPM, details', icon: <PencilLine size={15} />, onSelect: () => ui.set(s => ({ ...s, editTrack: t.id })) },
          { label: 'Analyze again', icon: <RefreshCw size={15} />, disabled: !t.previewUrl, onSelect: () => reanalyze(t.id) },
          { divider: true, label: '' },
          { label: 'Delete song', icon: <Trash2 size={15} />, danger: true, onSelect: () => { deleteTracks([t.id]); toast('Song deleted', { label: 'Undo', run: () => undo() }); } },
        ]} />
      </div>

      <LinkList title="Mixes into" empty="Nothing saved after this yet" edges={outs.map(e => ({ link: e.link, other: e.to }))} self={t} dir="out" onAdd={() => ui.set(s => ({ ...s, linkPicker: { from: t.id, dir: 'out' } }))} />
      <LinkList title="Comes from" empty="Nothing saved before this yet" edges={ins.map(e => ({ link: e.link, other: e.from }))} self={t} dir="in" onAdd={() => ui.set(s => ({ ...s, linkPicker: { from: t.id, dir: 'in' } }))} />

      {!!fits.length && (
        <section className="insp-sec">
          <h3>Fits well</h3>
          <div className="mini-list">
            {fits.map(x => (
              <div key={x.id} className="mini-row" onClick={() => select({ type: 'track', id: x.id })}>
                <Artwork track={x} size={30} />
                <span className="mini-text"><span>{x.title}</span><span className="muted">{x.artist}</span></span>
                <RelationChips a={t} b={x} compact />
                <button className="mini-act" title="Save as next" onClick={e => { e.stopPropagation(); const id = addLink(t.id, x.id); select({ type: 'link', id }); }}><Plus size={14} /></button>
              </div>
            ))}
          </div>
        </section>
      )}

      <section className="insp-sec">
        <h3>Notes</h3>
        <InlineEdit multiline value={t.notes ?? ''} placeholder="Where the vocal comes in, the drop, what it works with…" onSave={v => updateTrack(t.id, { notes: v })} />
        <CuePoints value={t.cues} onChange={cues => updateTrack(t.id, { cues })} labels={['Mix in', 'Mix out']} keys={['mixIn', 'mixOut']} />
        <div className="rating-row"><span className="muted small">Rating</span><Stars value={t.rating ?? 0} onChange={r => updateTrack(t.id, { rating: r })} /></div>
      </section>
      {t.origin?.raw && <p className="muted small insp-origin">From your notes: “{t.origin.raw}”</p>}
    </div>
  );
}

function Stars({ value, onChange }: { value: number; onChange: (v: number) => void }) {
  return <span className="stars">{[1, 2, 3, 4, 5].map(i => <button key={i} className={i <= value ? 'on' : ''} onClick={() => onChange(value === i ? 0 : i)} aria-label={`${i} stars`}><Star size={14} /></button>)}</span>;
}

function MatchCheck({ t }: { t: Track }) {
  const alts = (t.origin?.alternatives ?? []).filter(c => c.appleId !== t.appleId).slice(0, 4);
  return (
    <div className="match-check">
      <div className="match-head"><AlertTriangle size={14} /><span>Matched from “{t.origin?.raw}”. Right song?</span></div>
      <div className="match-alts">
        {alts.map(c => (
          <button key={c.appleId} className="match-alt" onClick={() => { const id = replaceTrack(t.id, c); select({ type: 'track', id }); toast('Match changed', { label: 'Undo', run: () => undo() }); }}>
            <Artwork track={c} size={28} /><span><span>{c.title}</span><span className="muted">{c.artist}</span></span>
          </button>
        ))}
        <button className="match-alt is-text" onClick={() => ui.set(s => ({ ...s, editTrack: t.id }))}><Shuffle size={14} /> Search</button>
        <button className="match-alt is-text" onClick={() => updateTrack(t.id, { origin: { ...t.origin!, confidence: 'exact' } })}>Yes, keep it</button>
      </div>
    </div>
  );
}

function LinkList({ title, empty, edges, self, dir, onAdd }: { title: string; empty: string; edges: { link: Link; other: TrackId }[]; self: Track; dir: 'out' | 'in'; onAdd: () => void }) {
  const tracks = useApp(s => s.tracks, Object.is);
  return (
    <section className="insp-sec">
      <h3>{title}<span className="count">{edges.length || ''}</span><button className="sec-add" onClick={onAdd} aria-label="Add"><Plus size={14} /></button></h3>
      {!edges.length ? <p className="muted small">{empty}</p> : (
        <div className="mini-list">
          {edges.map(({ link, other }) => {
            const o = tracks[other];
            if (!o) return null;
            const [a, b] = dir === 'out' ? [self, o] : [o, self];
            return (
              <div key={link.id + other} className="mini-row" onClick={() => select({ type: 'link', id: link.id })}>
                <Artwork track={o} size={30} />
                <span className="mini-text"><span>{link.kind === 'mashup' && <b className="x">× </b>}{o.title}</span><span className="muted">{o.artist}</span></span>
                <Flames value={link.rating} readOnly size={11} />
                <RelationChips a={a} b={b} compact />
                <button className="mini-act" title="Audition" onClick={e => { e.stopPropagation(); auditionPair(a.id, b.id, { technique: link.technique, bars: link.bars, linkId: link.id, mashup: link.kind === 'mashup' }); }}><Headphones size={14} /></button>
              </div>
            );
          })}
        </div>
      )}
    </section>
  );
}

function CuePoints<K extends string>({ value, onChange, labels, keys }: { value?: Partial<Record<K, number>>; onChange: (v: Partial<Record<K, number>>) => void; labels: [string, string]; keys: [K, K] }) {
  return (
    <div className="cues">
      {keys.map((k, i) => (
        <label key={k} className="cue">
          <span className="muted small">{labels[i]}</span>
          <input placeholder="m:ss" defaultValue={value?.[k] != null ? fmtTime(value[k]) : ''} key={String(value?.[k])}
            onBlur={e => { const v = parseTime(e.target.value); onChange({ ...(value ?? {}), [k]: v ?? undefined } as Partial<Record<K, number>>); }}
            onKeyDown={e => { if (e.key === 'Enter') (e.target as HTMLInputElement).blur(); }} />
        </label>
      ))}
    </div>
  );
}

function LinkInspector({ l }: { l: Link }) {
  const tracks = useApp(s => s.tracks, Object.is);
  const a = tracks[l.from], b = tracks[l.to];
  const p = usePlayer(s => ({ mode: s.mode, playing: s.playing, loading: s.loading, plan: s.plan }));
  if (!a || !b) return null;
  const kr = keyRelation(trackKey(a), trackKey(b));
  const tr = tempoRelation(trackBpm(a), trackBpm(b));
  const ea = trackEnergy(a), eb = trackEnergy(b);
  const auditioning = p.mode === 'chain' && p.plan?.kind === 'audition' && p.plan.tracks[0]?.trackId === a.id && p.plan.tracks[1]?.trackId === b.id;
  const audition = () => auditionPair(a.id, b.id, { technique: l.technique, bars: l.bars, linkId: l.id, mashup: l.kind === 'mashup' });
  return (
    <div className="insp">
      <header className="link-head">
        <button className="link-side" onClick={() => select({ type: 'track', id: a.id })}><Artwork track={a} size={72} /><span className="link-t">{a.title}</span><span className="muted small">{a.artist}</span><TrackMeta t={a} /></button>
        <span className="link-arrow" style={{ '--a': keyColor(trackKey(a)), '--b': keyColor(trackKey(b)) } as CSSProperties}>{l.kind === 'mashup' ? '×' : <ArrowRight size={18} />}</span>
        <button className="link-side" onClick={() => select({ type: 'track', id: b.id })}><Artwork track={b} size={72} /><span className="link-t">{b.title}</span><span className="muted small">{b.artist}</span><TrackMeta t={b} /></button>
      </header>

      <div className="link-facts">
        <div><span className="stat-l">Key</span><span className={`fact tone-${kr.score >= 0.85 ? 'good' : kr.score >= 0.5 ? 'ok' : 'bad'}`}>{kr.label}</span><span className="muted small">{kr.detail}</span></div>
        <div><span className="stat-l">Tempo</span><span className={`fact tone-${!tr ? 'ok' : tr.score >= 0.85 ? 'good' : tr.score >= 0.5 ? 'ok' : 'bad'}`}>{tr?.label ?? '—'}</span><span className="muted small">{trackBpm(a) && trackBpm(b) ? `${Math.round(trackBpm(a)!)} → ${Math.round(trackBpm(b)!)}` : ''}</span></div>
        <div><span className="stat-l">Energy</span><span className="fact">{ea && eb ? (eb - ea > 0 ? '+' : eb - ea < 0 ? '−' : '±') + Math.abs(eb - ea) : '—'}</span><span className="muted small">{ea && eb ? `${ea} → ${eb}` : ''}</span></div>
      </div>

      <Button variant="primary" size="lg" className="audition-btn" icon={auditioning && p.playing ? <Pause size={17} /> : <Headphones size={17} />} onClick={() => (auditioning ? togglePlay() : audition())}>
        {auditioning ? (p.playing ? 'Pause' : 'Resume') : p.loading ? 'Loading…' : 'Audition'}
      </Button>

      <section className="insp-sec">
        <h3>Technique</h3>
        <div className="chips">
          {TECHNIQUES.map(t => <button key={t.id} className={`chip${(l.technique ?? 'blend') === t.id ? ' is-on' : ''}`} onClick={() => updateLink(l.id, { technique: t.id })}>{t.label}</button>)}
        </div>
        <div className="row-gap">
          <span className="muted small">Length</span>
          <Segmented size="sm" value={l.bars ?? 8} onChange={v => updateLink(l.id, { bars: v })} options={[2, 4, 8, 16, 32].map(n => ({ value: n, label: String(n), title: `${n} bars` }))} />
          <span className="muted small">bars</span>
        </div>
      </section>

      <section className="insp-sec">
        <h3>How it went</h3>
        <div className="row-gap"><Flames value={l.rating} onChange={r => updateLink(l.id, { rating: r })} size={20} /></div>
        <Segmented value={l.status} onChange={v => updateLink(l.id, { status: v })} options={(['idea', 'tested', 'played'] as const).map(s => ({ value: s, label: STATUS_LABEL[s] }))} />
      </section>

      <section className="insp-sec">
        <h3>Cue points</h3>
        <CuePoints value={{ outAt: l.outAt, inAt: l.inAt }} onChange={v => updateLink(l.id, { outAt: v.outAt, inAt: v.inAt })} labels={[`Leave ${a.title}`, `Enter ${b.title}`]} keys={['outAt', 'inAt']} />
        <InlineEdit multiline value={l.notes ?? ''} placeholder="Loop the intro, bring the vocal in on the drop…" onSave={v => updateLink(l.id, { notes: v })} />
      </section>

      <div className="insp-actions end">
        <Button size="sm" variant="ghost" icon={<ArrowLeftRight size={14} />} onClick={() => reverseLink(l.id)}>Reverse</Button>
        <Button size="sm" variant="ghost" icon={<Shuffle size={14} />} onClick={() => updateLink(l.id, { kind: l.kind === 'mashup' ? 'transition' : 'mashup' })}>{l.kind === 'mashup' ? 'Make transition' : 'Make mashup'}</Button>
        <Button size="sm" variant="ghost" icon={<Star size={14} fill={l.highlighted ? 'currentColor' : 'none'} />} onClick={() => updateLink(l.id, { highlighted: !l.highlighted })}>{l.highlighted ? 'Starred' : 'Star'}</Button>
        <Button size="sm" variant="danger" icon={<Trash2 size={14} />} onClick={() => { deleteLink(l.id); select({ type: 'track', id: a.id }); toast('Transition deleted', { label: 'Undo', run: () => undo() }); }} aria-label="Delete" />
      </div>
      <p className="muted small insp-origin">Saved {new Date(l.createdAt).toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: 'numeric' })}</p>
    </div>
  );
}

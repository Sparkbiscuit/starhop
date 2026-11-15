import { useEffect, useMemo, useRef, useState, type ReactNode } from 'react';
import { StickyNote, Music2, Link as LinkIcon, FileUp, Database, Check, AlertTriangle, X, Loader2, ArrowRight, Search, ChevronDown, Lightbulb, LogIn, ListMusic, ChevronLeft } from 'lucide-react';
import { addCandidates, addLink, addIdeas, mergeBundle, makeBundle, app, useApp, addCustomTrack, type Bundle } from '../lib/state.ts';
import { navigate, toast, ui, select } from '../lib/ui.ts';
import { parseNotes, type ParsedNotes } from '../lib/notes-parser.ts';
import { resolveRefs, type Resolution } from '../lib/resolve.ts';
import type { Candidate, TrackId } from '../lib/model.ts';
import { parseKey } from '../lib/camelot.ts';
import { download, pluralize } from '../lib/util.ts';
import { amStore, authorize, libraryPlaylists, playlistSongs, catalogSearch, parseAppleMusicUrl, catalogSongs, catalogPlaylistName, type PlaylistRef } from '../lib/musickit.ts';
import { itunesAlbumSongs, itunesLookup } from '../lib/itunes.ts';
import { Artwork } from '../components/music.tsx';
import { Button, Segmented, Spinner, Menu } from '../components/ui.tsx';
import { useCatalogSearch } from '../panels/search.ts';

type Source = 'notes' | 'apple' | 'link' | 'rekordbox' | 'backup';

export function ImportView() {
  const [src, setSrc] = useState<Source>('notes');
  const sources: { id: Source; icon: ReactNode; label: string; sub: string }[] = [
    { id: 'notes', icon: <StickyNote size={18} />, label: 'Notes', sub: 'Paste “A > B” lines' },
    { id: 'apple', icon: <Music2 size={18} />, label: 'Apple Music', sub: 'Your playlists' },
    { id: 'link', icon: <LinkIcon size={18} />, label: 'Link', sub: 'Playlist, album or song' },
    { id: 'rekordbox', icon: <FileUp size={18} />, label: 'rekordbox', sub: 'Collection XML' },
    { id: 'backup', icon: <Database size={18} />, label: 'Backup', sub: 'Segue files' },
  ];
  return (
    <div className="import">
      <header className="view-head"><div className="view-title"><h1>Import</h1></div></header>
      <div className="import-body">
        <nav className="src-list">
          {sources.map(s => (
            <button key={s.id} className={`src${src === s.id ? ' is-on' : ''}`} onClick={() => setSrc(s.id)}>
              <span className="src-ic">{s.icon}</span><span><span className="src-l">{s.label}</span><span className="src-s">{s.sub}</span></span>
            </button>
          ))}
        </nav>
        <section className="src-panel">
          {src === 'notes' && <NotesImport />}
          {src === 'apple' && <AppleImport />}
          {src === 'link' && <LinkImport />}
          {src === 'rekordbox' && <RekordboxImport />}
          {src === 'backup' && <BackupPanel />}
        </section>
      </div>
    </div>
  );
}

/* ------------------------------ Notes ------------------------------ */
const EXAMPLE = `San Frandisco > Saving Up dom dolla 🔥🔥🔥
> Miracle Maker
Say my name / get lucky
Levels avicii`;

function NotesImport() {
  const [text, setText] = useState('');
  const [parsed, setParsed] = useState<ParsedNotes | null>(null);
  const [res, setRes] = useState<(Resolution | null)[]>([]);
  const abort = useRef<AbortController | null>(null);

  const read = () => {
    const p = parseNotes(text);
    setParsed(p);
    setRes(p.refs.map(() => null));
    abort.current?.abort();
    const ac = new AbortController();
    abort.current = ac;
    resolveRefs(p, (r, i) => setRes(prev => { const n = [...prev]; n[i] = r; return n; }), ac.signal);
  };
  useEffect(() => () => abort.current?.abort(), []);

  if (!parsed) return (
    <div className="notes-in">
      <h2>Paste your notes</h2>
      <p className="muted">One idea per line. <code>&gt;</code> links songs into transitions, a line starting with <code>&gt;</code> carries on from the line before, <code>x</code>, <code>vs</code> or <code>/</code> pairs a mashup, and each 🔥 rates the transition it follows.</p>
      <textarea value={text} onChange={e => setText(e.target.value)} placeholder={EXAMPLE} rows={12} spellCheck={false} />
      <div className="row-gap">
        <Button variant="primary" icon={<ArrowRight size={15} />} disabled={!text.trim()} onClick={read}>Read notes</Button>
        <Button variant="ghost" onClick={async () => { try { setText(await navigator.clipboard.readText()); } catch { toast('Clipboard not available; paste with ⌘V'); } }}>Paste</Button>
      </div>
    </div>
  );
  return <NotesReview parsed={parsed} res={res} setRes={setRes} onBack={() => { abort.current?.abort(); setParsed(null); }} />;
}

function NotesReview({ parsed, res, setRes, onBack }: { parsed: ParsedNotes; res: (Resolution | null)[]; setRes: (f: (r: (Resolution | null)[]) => (Resolution | null)[]) => void; onBack: () => void }) {
  const done = res.filter(Boolean).length;
  const total = parsed.refs.length;
  const songs = res.filter(r => r?.action === 'track').length;
  const ideas = res.filter(r => r?.action === 'idea').length;
  const refIndex = new Map(parsed.refs.map((r, i) => [r.id, i]));
  const linkable = parsed.links.filter(l => { const a = res[refIndex.get(l.from)!], b = res[refIndex.get(l.to)!]; return a?.action === 'track' && b?.action === 'track'; });

  const setOne = (i: number, patch: Partial<Resolution>) => setRes(prev => { const n = [...prev]; if (n[i]) n[i] = { ...n[i]!, ...patch }; return n; });

  const doImport = () => {
    const idMap = new Map<string, TrackId>();
    parsed.refs.forEach((ref, i) => {
      const r = res[i];
      if (!r) return;
      if (r.action === 'track' && r.choice) {
        const [id] = addCandidates([r.choice], { kind: 'notes', raw: ref.raw, confidence: r.confidence === 'exact' ? 'exact' : 'check', alternatives: r.alternatives.slice(0, 6) });
        idMap.set(ref.id, id);
      } else if (r.action === 'track') {
        const id = addCustomTrack({ title: ref.titleHint ?? ref.raw, artist: ref.artistHint ?? '', origin: { kind: 'notes', raw: ref.raw, confidence: 'check', alternatives: r.alternatives.slice(0, 6) } });
        idMap.set(ref.id, id);
      } else if (r.action === 'idea') {
        addIdeas([{ text: r.artist ?? ref.raw, kind: r.artist ? 'artist' : 'unresolved', source: 'notes' }]);
      }
    });
    let nLinks = 0;
    for (const l of parsed.links) {
      const a = idMap.get(l.from), b = idMap.get(l.to);
      if (a && b) {
        addLink(a, b, { kind: l.kind, rating: l.rating, notes: l.notes.join(' · ') || undefined, status: l.tentative ? 'idea' : l.rating > 0 ? 'tested' : 'idea' });
        nLinks++;
      } else {
        const ra = parsed.refs[refIndex.get(l.from)!], rb = parsed.refs[refIndex.get(l.to)!];
        addIdeas([{ text: `${ra.raw} ${l.kind === 'mashup' ? '×' : '→'} ${rb.raw}`, kind: 'note', source: 'notes' }]);
      }
    }
    const first = parsed.links.map(l => idMap.get(l.from)).find(Boolean) ?? [...idMap.values()][0];
    toast(`Imported ${pluralize(idMap.size, 'song')} and ${pluralize(nLinks, 'transition')}`);
    if (first) { select({ type: 'track', id: first }, false); navigate({ view: 'map', id: first }); }
  };

  return (
    <div className="review">
      <header className="review-head">
        <Button variant="ghost" size="sm" icon={<ChevronLeft size={15} />} onClick={onBack}>Edit</Button>
        <div className="review-stats">
          {done < total ? <span><Spinner size={12} /> Matching {done} of {total}</span> : <span>{pluralize(songs, 'song')} · {pluralize(linkable.length, 'transition')}{ideas ? ` · ${pluralize(ideas, 'idea')}` : ''}</span>}
        </div>
        <Button variant="primary" icon={<Check size={15} />} disabled={!songs || done < total} onClick={doImport}>Import</Button>
      </header>
      <div className="review-progress"><i style={{ width: `${(done / Math.max(1, total)) * 100}%` }} /></div>
      <ul className="review-list">
        {parsed.refs.map((ref, i) => <ReviewRow key={ref.id} raw={ref.raw} r={res[i]} onChange={p => setOne(i, p)} />)}
      </ul>
      {parsed.skipped.length > 0 && <p className="muted small">Skipped as a title: {parsed.skipped.map(s => '“' + s.text + '”').join(', ')}</p>}
      {parsed.links.length > 0 && (
        <div className="review-links">
          <h3>Transitions</h3>
          <ul>
            {parsed.links.map(l => {
              const a = res[refIndex.get(l.from)!], b = res[refIndex.get(l.to)!];
              const ok = a?.action === 'track' && b?.action === 'track';
              const ra = parsed.refs[refIndex.get(l.from)!], rb = parsed.refs[refIndex.get(l.to)!];
              return (
                <li key={l.id} className={ok ? '' : 'is-off'}>
                  <span>{a?.choice?.title ?? ra.raw}</span>
                  <span className="muted">{l.kind === 'mashup' ? '×' : '→'}</span>
                  <span>{b?.choice?.title ?? rb.raw}</span>
                  {l.fires > 0 && <span className="fires">{'🔥'.repeat(Math.min(l.fires, 9))}</span>}
                  {l.notes.length > 0 && <span className="muted">{l.notes.join(' · ')}</span>}
                  {l.tentative && <span className="muted">idea</span>}
                </li>
              );
            })}
          </ul>
        </div>
      )}
    </div>
  );
}

function ReviewRow({ raw, r, onChange }: { raw: string; r: Resolution | null; onChange: (p: Partial<Resolution>) => void }) {
  const [searching, setSearching] = useState(false);
  const [q, setQ] = useState(raw);
  const cat = useCatalogSearch(q, searching);
  const status = !r ? 'pending' : r.action === 'skip' ? 'skip' : r.action === 'idea' ? 'idea' : r.choice && r.confidence === 'exact' ? 'ok' : 'check';
  return (
    <li className={`rv rv-${status}`}>
      <span className="rv-status">{!r ? <Loader2 size={14} className="spin" /> : status === 'ok' ? <Check size={14} /> : status === 'check' ? <AlertTriangle size={14} /> : status === 'idea' ? <Lightbulb size={14} /> : <X size={14} />}</span>
      <span className="rv-raw" title={raw}>{raw}</span>
      <span className="rv-match">
        {!r ? <span className="muted">Searching…</span>
          : r.action === 'track' && r.choice ? (
            <Menu width={340} trigger={open => (
              <button className="rv-choice" onClick={open}><Artwork track={r.choice!} size={30} /><span className="rv-text"><span>{r.choice!.title}</span><span className="muted">{r.choice!.artist}</span></span><ChevronDown size={13} /></button>
            )} items={() => [
              ...r.alternatives.map(c => ({ label: <span className="rv-alt"><Artwork track={c} size={26} /><span className="rv-text"><span>{c.title}</span><span className="muted">{c.artist}</span></span></span>, onSelect: () => onChange({ choice: c, confidence: 'exact' }), checked: c.appleId === r.choice?.appleId })),
              { divider: true, label: '' },
              { label: 'Search…', icon: <Search size={14} />, onSelect: () => setSearching(true) },
            ]} />
          ) : r.action === 'track' ? <button className="rv-choice" onClick={() => setSearching(true)}><span className="rv-text"><span>Placeholder</span><span className="muted">Not found. Keeps the chain; match it later</span></span><Search size={13} /></button>
          : r.action === 'idea' ? <span className="muted">{r.artist ? <>Artist: <b>{r.artist}</b></> : 'Keep as an idea'}</span>
          : <span className="muted">Skipped</span>}
        {searching && (
          <div className="rv-search">
            <div className="search-input"><Search size={14} /><input value={q} onChange={e => setQ(e.target.value)} autoFocus />{cat.pending && <Spinner />}<button onClick={() => setSearching(false)} aria-label="Close"><X size={13} /></button></div>
            <div className="picker-list short">
              {cat.results.slice(0, 8).map(c => <button key={c.appleId} className="pick-row" onClick={() => { onChange({ choice: c, action: 'track', confidence: 'exact', alternatives: [c, ...(r?.alternatives ?? [])] }); setSearching(false); }}><Artwork track={c} size={30} /><span className="pick-text"><span className="pick-title">{c.title}</span><span className="pick-sub">{c.artist}</span></span></button>)}
            </div>
          </div>
        )}
      </span>
      {r && (
        <Segmented size="sm" value={r.action} onChange={v => onChange({ action: v })} options={[
          { value: 'track', label: 'Song' }, { value: 'idea', label: 'Idea' }, { value: 'skip', label: 'Skip' },
        ]} />
      )}
    </li>
  );
}

/* ------------------------------ Apple Music ------------------------------ */
function AppleImport() {
  const am = amStore.use(s => s.status);
  const err = amStore.use(s => s.error);
  const [lists, setLists] = useState<PlaylistRef[] | null>(null);
  const [open, setOpen] = useState<PlaylistRef | null>(null);
  const [q, setQ] = useState('');
  const [found, setFound] = useState<PlaylistRef[]>([]);
  useEffect(() => { if (am === 'authorized' && !lists) libraryPlaylists().then(setLists).catch(e => toast(e?.message ?? 'Could not load playlists', undefined, 'error')); }, [am, lists]);
  useEffect(() => {
    if ((am !== 'ready' && am !== 'authorized') || q.trim().length < 2) { setFound([]); return; }
    const t = setTimeout(() => catalogSearch(q, 'playlists', 12).then(r => setFound(r.playlists)).catch(() => {}), 400);
    return () => clearTimeout(t);
  }, [q, am]);

  if (open) return <PlaylistReview pl={open} onBack={() => setOpen(null)} />;
  if (am === 'no-token' || am === 'error') return (
    <div className="am-setup">
      <Music2 size={26} />
      <h2>Connect Apple Music</h2>
      <p className="muted">{am === 'error' ? err : 'Apple Music needs a MusicKit developer token for this site. Set it once in Settings, then sign in with your Apple ID to bring in your playlists and play full songs.'}</p>
      <p className="muted small">Until then, search and previews run through Apple’s public catalog.</p>
      <Button variant="primary" onClick={() => navigate({ view: 'settings' })}>Open Settings</Button>
    </div>
  );
  if (am === 'loading') return <div className="am-setup"><Spinner size={20} /></div>;
  return (
    <div className="am-import">
      {am === 'ready' && (
        <div className="am-signin"><div><h2>Sign in to see your library</h2><p className="muted">Your playlists, and full-length playback.</p></div><Button variant="primary" icon={<LogIn size={15} />} onClick={() => authorize().catch(e => toast(e?.message ?? 'Sign-in cancelled'))}>Sign in with Apple Music</Button></div>
      )}
      <div className="search-input"><Search size={15} /><input value={q} onChange={e => setQ(e.target.value)} placeholder="Search Apple Music playlists" /></div>
      {found.length > 0 && <PlaylistGrid lists={found} onOpen={setOpen} />}
      {am === 'authorized' && (<>
        <h3 className="sec-title">Your playlists</h3>
        {!lists ? <Spinner /> : <PlaylistGrid lists={lists.filter(l => !q || l.name.toLowerCase().includes(q.toLowerCase()))} onOpen={setOpen} />}
      </>)}
    </div>
  );
}

function PlaylistGrid({ lists, onOpen }: { lists: PlaylistRef[]; onOpen: (p: PlaylistRef) => void }) {
  return (
    <div className="pl-grid">
      {lists.map(l => (
        <button key={l.source + l.id} className="pl-card" onClick={() => onOpen(l)}>
          <Artwork track={{ artwork: l.artwork, title: l.name, artist: l.curator ?? '' }} size={132} />
          <span className="pl-name">{l.name}</span>
          <span className="muted small">{l.curator ?? (l.source === 'library' ? 'Library' : '')}</span>
        </button>
      ))}
    </div>
  );
}

function PlaylistReview({ pl, onBack }: { pl: PlaylistRef | { id: string; name: string; source: 'catalog' | 'library'; kind: 'playlist' | 'album' }; onBack: () => void }) {
  const [songs, setSongs] = useState<Candidate[] | null>(null);
  const [err, setErr] = useState<string | null>(null);
  const [checked, setChecked] = useState<Set<string>>(new Set());
  const [pairs, setPairs] = useState(false);
  useEffect(() => {
    playlistSongs(pl).then(s => { setSongs(s); setChecked(new Set(s.map(x => x.appleId))); }).catch(e => setErr(e?.message ?? 'Could not load songs'));
  }, [pl]);
  return <SongReview title={pl.name} songs={songs} err={err} checked={checked} setChecked={setChecked} pairs={pairs} setPairs={setPairs} onBack={onBack} origin={{ kind: 'apple-playlist', label: pl.name }} />;
}

function SongReview({ title, songs, err, checked, setChecked, pairs, setPairs, onBack, origin }: {
  title: string; songs: Candidate[] | null; err: string | null; checked: Set<string>; setChecked: (s: Set<string>) => void; pairs: boolean; setPairs: (v: boolean) => void; onBack: () => void; origin: { kind: 'apple-playlist' | 'search'; label: string };
}) {
  const have = useApp(s => s.tracks, Object.is);
  const doImport = () => {
    const pick = (songs ?? []).filter(s => checked.has(s.appleId));
    const ids = addCandidates(pick, origin);
    let n = 0;
    if (pairs) for (let i = 1; i < ids.length; i++) { if (ids[i - 1] !== ids[i]) { addLink(ids[i - 1], ids[i], { status: 'played' }); n++; } }
    toast(`Imported ${pluralize(ids.length, 'song')}${n ? ` and ${pluralize(n, 'transition')}` : ''}`, { label: 'Crate', run: () => navigate({ view: 'crate' }) });
    onBack();
  };
  return (
    <div className="review">
      <header className="review-head">
        <Button variant="ghost" size="sm" icon={<ChevronLeft size={15} />} onClick={onBack}>Back</Button>
        <div className="review-stats"><b>{title}</b>{songs && <span className="muted"> · {checked.size} of {songs.length}</span>}</div>
        <label className="toggle"><input type="checkbox" checked={pairs} onChange={e => setPairs(e.target.checked)} /> Save each pair in order as a transition</label>
        <Button variant="primary" icon={<Check size={15} />} disabled={!checked.size} onClick={doImport}>Import</Button>
      </header>
      {err && <p className="pl-error">{err}</p>}
      {!songs && !err && <Spinner />}
      <ul className="review-list">
        {(songs ?? []).map(s => (
          <li key={s.appleId} className="rv rv-ok" onClick={() => { const n = new Set(checked); if (n.has(s.appleId)) n.delete(s.appleId); else n.add(s.appleId); setChecked(n); }}>
            <input type="checkbox" checked={checked.has(s.appleId)} readOnly />
            <Artwork track={s} size={32} />
            <span className="rv-text"><span>{s.title}</span><span className="muted">{s.artist}</span></span>
            {have['am:' + s.appleId] && <span className="muted small">In crate</span>}
            {!s.previewUrl && <span className="muted small">No preview</span>}
          </li>
        ))}
      </ul>
    </div>
  );
}

/* ------------------------------ Link ------------------------------ */
function LinkImport() {
  const [url, setUrl] = useState('');
  const [state, setState] = useState<{ title: string; songs: Candidate[] | null; err: string | null } | null>(null);
  const [checked, setChecked] = useState<Set<string>>(new Set());
  const [pairs, setPairs] = useState(false);
  const am = amStore.use(s => s.status);
  const go = async () => {
    const p = parseAppleMusicUrl(url);
    if (!p) { toast('That isn’t an Apple Music link'); return; }
    setState({ title: 'Loading…', songs: null, err: null });
    try {
      let songs: Candidate[] = [];
      let title = '';
      const amOk = am === 'ready' || am === 'authorized';
      if (p.kind === 'song') { songs = amOk ? await catalogSongs([p.id]) : await itunesLookup([p.id]); title = songs[0]?.title ?? 'Song'; }
      else if (p.kind === 'album') { songs = amOk ? await playlistSongs({ id: p.id, source: 'catalog', kind: 'album' }) : await itunesAlbumSongs(p.id); title = songs[0]?.album ?? 'Album'; }
      else {
        if (!amOk) throw new Error('Playlists need Apple Music connected (Settings).');
        [songs, title] = await Promise.all([playlistSongs({ id: p.id, source: 'catalog', kind: 'playlist' }), catalogPlaylistName(p.id).then(n => n ?? 'Playlist')]);
      }
      setChecked(new Set(songs.map(s => s.appleId)));
      setState({ title, songs, err: null });
    } catch (e: any) { setState({ title: 'Link', songs: [], err: e?.message ?? String(e) }); }
  };
  if (state) return <SongReview title={state.title} songs={state.songs} err={state.err} checked={checked} setChecked={setChecked} pairs={pairs} setPairs={setPairs} onBack={() => setState(null)} origin={{ kind: 'search', label: url }} />;
  return (
    <div className="notes-in">
      <h2>Paste an Apple Music link</h2>
      <p className="muted">Share → Copy Link in the Music app. Albums and songs work right away; playlists need Apple Music connected.</p>
      <form className="row-gap" onSubmit={e => { e.preventDefault(); go(); }}>
        <div className="search-input grow"><LinkIcon size={15} /><input value={url} onChange={e => setUrl(e.target.value)} placeholder="https://music.apple.com/…" /></div>
        <Button type="submit" variant="primary" disabled={!url.trim()}>Open</Button>
      </form>
    </div>
  );
}

/* ------------------------------ rekordbox ------------------------------ */
interface RbTrack { id: string; name: string; artist: string; album?: string; bpm?: number; key?: string; seconds?: number }
function RekordboxImport() {
  const [data, setData] = useState<{ tracks: Map<string, RbTrack>; lists: { name: string; ids: string[] }[] } | null>(null);
  const [pick, setPick] = useState<Set<number>>(new Set());
  const [pairs, setPairs] = useState(true);
  const read = async (f: File) => {
    const doc = new DOMParser().parseFromString(await f.text(), 'application/xml');
    if (doc.querySelector('parsererror') || !doc.querySelector('DJ_PLAYLISTS')) { toast('Not a rekordbox collection XML', undefined, 'error'); return; }
    const tracks = new Map<string, RbTrack>();
    doc.querySelectorAll('COLLECTION > TRACK').forEach(t => {
      const g = (k: string) => t.getAttribute(k) ?? undefined;
      tracks.set(g('TrackID')!, { id: g('TrackID')!, name: g('Name') ?? 'Untitled', artist: g('Artist') ?? '', album: g('Album'), bpm: g('AverageBpm') ? parseFloat(g('AverageBpm')!) : undefined, key: g('Tonality'), seconds: g('TotalTime') ? +g('TotalTime')! : undefined });
    });
    const lists: { name: string; ids: string[] }[] = [];
    doc.querySelectorAll('NODE[Type="1"]').forEach(n => lists.push({ name: n.getAttribute('Name') ?? 'Playlist', ids: [...n.querySelectorAll('TRACK')].map(t => t.getAttribute('Key')!).filter(Boolean) }));
    setData({ tracks, lists });
    setPick(new Set(lists.map((_, i) => i)));
  };
  const doImport = () => {
    if (!data) return;
    const made = new Map<string, TrackId>();
    const ensure = (rid: string) => {
      if (made.has(rid)) return made.get(rid)!;
      const t = data.tracks.get(rid);
      if (!t) return null;
      const key = t.key ? parseKey(t.key) ?? undefined : undefined;
      const id = addCustomTrack({ title: t.name, artist: t.artist, origin: { kind: 'rekordbox', raw: t.name } });
      app.set(s => ({ ...s, tracks: { ...s.tracks, [id]: { ...s.tracks[id], album: t.album, durationMs: t.seconds ? t.seconds * 1000 : undefined, imported: { bpm: t.bpm, key }, override: undefined } } }));
      made.set(rid, id);
      return id;
    };
    let links = 0;
    data.lists.forEach((l, i) => {
      if (!pick.has(i)) return;
      const ids = l.ids.map(ensure).filter(Boolean) as TrackId[];
      if (pairs) for (let j = 1; j < ids.length; j++) { addLink(ids[j - 1], ids[j], { status: 'played' }); links++; }
    });
    if (!data.lists.length) data.tracks.forEach((_, id) => ensure(id));
    toast(`Imported ${pluralize(made.size, 'song')}${links ? ` and ${pluralize(links, 'transition')}` : ''}`, { label: 'Crate', run: () => navigate({ view: 'crate' }) });
    setData(null);
  };
  return (
    <div className="notes-in">
      <h2>rekordbox collection</h2>
      <p className="muted">In rekordbox: File → Export Collection in xml format. BPM and key come across from rekordbox’s own analysis; each playlist’s running order can become transitions.</p>
      {!data ? (
        <label className="dropzone"><FileUp size={22} /><span>Choose rekordbox.xml</span><input type="file" accept=".xml,text/xml" onChange={e => e.target.files?.[0] && read(e.target.files[0])} hidden /></label>
      ) : (
        <>
          <p>{pluralize(data.tracks.size, 'track')} in {pluralize(data.lists.length, 'playlist')}</p>
          <ul className="rb-lists">
            {data.lists.map((l, i) => (
              <li key={i}><label><input type="checkbox" checked={pick.has(i)} onChange={e => { const n = new Set(pick); if (e.target.checked) n.add(i); else n.delete(i); setPick(n); }} /> <ListMusic size={14} /> {l.name} <span className="muted">{l.ids.length}</span></label></li>
            ))}
          </ul>
          <label className="toggle"><input type="checkbox" checked={pairs} onChange={e => setPairs(e.target.checked)} /> Save each pair in order as a transition</label>
          <div className="row-gap"><Button variant="primary" onClick={doImport}>Import</Button><Button variant="ghost" onClick={() => setData(null)}>Cancel</Button></div>
        </>
      )}
    </div>
  );
}

/* ------------------------------ Backup ------------------------------ */
export async function importBundleFile(f: File) {
  try {
    const b = JSON.parse(await f.text()) as Bundle;
    if (b.app !== 'segue') throw new Error('Not a Segue file');
    const c = mergeBundle(b);
    toast(`Added ${pluralize(c.tracks, 'song')}, ${pluralize(c.links, 'transition')}, ${pluralize(c.sets, 'set')}`);
    return true;
  } catch (e: any) { toast(e?.message ?? 'Could not read that file', undefined, 'error'); return false; }
}

function BackupPanel() {
  const s = useApp(x => ({ t: Object.keys(x.tracks).length, l: Object.keys(x.links).length, s: Object.keys(x.sets).length }));
  return (
    <div className="notes-in">
      <h2>Backup</h2>
      <p className="muted">Everything lives in this browser. Save a backup to move it to another device or keep it safe.</p>
      <div className="row-gap">
        <Button variant="primary" icon={<Database size={15} />} onClick={() => download(`segue-backup-${new Date().toISOString().slice(0, 10)}.segue.json`, JSON.stringify(makeBundle()), 'application/json')}>Save backup</Button>
        <span className="muted small">{s.t} songs · {s.l} transitions · {s.s} sets</span>
      </div>
      <label className="dropzone"><FileUp size={22} /><span>Open a Segue file</span><span className="muted small">or drop it anywhere</span><input type="file" accept=".json,application/json" onChange={e => e.target.files?.[0] && importBundleFile(e.target.files[0])} hidden /></label>
    </div>
  );
}

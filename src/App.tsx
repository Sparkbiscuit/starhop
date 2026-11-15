import { useEffect, useState, type ReactNode } from 'react';
import { Map as MapIcon, Waypoints, Disc3, ListMusic, CircleDot, Download, Settings2, Search, Music2, Plus, Lightbulb, X } from 'lucide-react';
import { useApp, undo, createSet, mergeBundle, app, deleteIdea, updateLink, storageStore, type Bundle } from './lib/state.ts';
import { ui, useUI, navigate, toast, select, type View } from './lib/ui.ts';
import { useAutoAnalyze, analysisStore } from './lib/audio/analysis.ts';
import { togglePlay, auditionPair, player } from './lib/audio/engine.ts';
import { amStore } from './lib/musickit.ts';
import { readShare } from './lib/export.ts';
import { MapView } from './views/MapView.tsx';
import { NetworkView } from './views/NetworkView.tsx';
import { CrateView } from './views/CrateView.tsx';
import { SetsView } from './views/SetsView.tsx';
import { WheelView } from './views/WheelView.tsx';
import { ImportView, importBundleFile } from './views/ImportView.tsx';
import { SettingsView } from './views/SettingsView.tsx';
import { Inspector } from './panels/Inspector.tsx';
import { PlayerBar } from './panels/PlayerBar.tsx';
import { Palette } from './panels/Palette.tsx';
import { LinkPicker } from './panels/LinkPicker.tsx';
import { AddToSetModal } from './panels/AddToSet.tsx';
import { EditTrackModal } from './panels/EditTrack.tsx';
import { Toasts } from './panels/Toasts.tsx';
import { Logo } from './components/Logo.tsx';
import { Artwork } from './components/music.tsx';
import { Modal, Button, Spinner, Menu } from './components/ui.tsx';
import { AlertTriangle, MoreHorizontal } from 'lucide-react';

const NAV: { view: View; label: string; icon: ReactNode; key?: string }[] = [
  { view: 'map', label: 'Map', icon: <MapIcon size={18} />, key: 'M' },
  { view: 'network', label: 'Network', icon: <Waypoints size={18} /> },
  { view: 'crate', label: 'Crate', icon: <Disc3 size={18} />, key: 'C' },
  { view: 'sets', label: 'Sets', icon: <ListMusic size={18} />, key: 'S' },
  { view: 'wheel', label: 'Wheel', icon: <CircleDot size={18} />, key: 'W' },
  { view: 'import', label: 'Import', icon: <Download size={18} /> },
];

export function App() {
  const route = useUI(s => s.route);
  const inspector = useUI(s => s.inspector && !!s.selection);
  useAutoAnalyze();
  useShortcuts();
  const dragging = useFileDrop();
  useShareLink();
  usePlayerErrors();
  const storage = storageStore.use(s => s);

  return (
    <div className={`app${inspector ? ' has-inspector' : ''}`}>
      {storage.status !== 'ok' && (
        <div className="storage-banner" role="alert">
          <AlertTriangle size={15} />
          <span>{storage.status === 'failed' ? 'Couldn’t open your library in this browser, so changes aren’t being saved.' : 'Changes aren’t saving: ' + (storage.message ?? 'storage error') + '.'}</span>
          <button onClick={() => location.reload()}>Reload</button>
        </div>
      )}
      <Sidebar />
      <main className="main" key={route.view}>
        {route.view === 'map' && <MapView />}
        {route.view === 'network' && <NetworkView />}
        {route.view === 'crate' && <CrateView />}
        {route.view === 'sets' && <SetsView />}
        {route.view === 'wheel' && <WheelView />}
        {route.view === 'import' && <ImportView />}
        {route.view === 'settings' && <SettingsView />}
      </main>
      <Inspector />
      <PlayerBar />
      <TabBar />
      <Palette />
      <LinkPicker />
      <AddToSetModal />
      <EditTrackModal />
      <ShareModal />
      <Toasts />
      {dragging && <div className="drop-overlay"><Download size={28} /><span>Drop a Segue file to import it</span></div>}
    </div>
  );
}

function Sidebar() {
  const route = useUI(s => s.route);
  const counts = useApp(s => ({ t: Object.keys(s.tracks).length, l: Object.keys(s.links).length, s: Object.keys(s.sets).length }));
  const sets = useApp(s => s.sets, Object.is);
  const ideas = useApp(s => s.ideas, Object.is);
  const am = amStore.use(s => s.status);
  const an = analysisStore.use(s => s.queue.length + s.running.length);
  const [showIdeas, setShowIdeas] = useState(false);
  const recent = Object.values(sets).sort((a, b) => b.updatedAt - a.updatedAt).slice(0, 6);
  const ideaList = Object.values(ideas).sort((a, b) => b.createdAt - a.createdAt);
  return (
    <nav className="sidebar">
      <div className="brand"><Logo size={26} /><span>Segue</span></div>
      <button className="side-search" onClick={() => ui.set(s => ({ ...s, palette: true }))}><Search size={15} /><span>Search</span><kbd>⌘K</kbd></button>
      <div className="side-nav">
        {NAV.map(n => (
          <button key={n.view} className={`side-item${route.view === n.view ? ' is-on' : ''}`} onClick={() => navigate({ view: n.view })}>
            {n.icon}<span>{n.label}</span>
            {n.view === 'crate' && <span className="side-count">{counts.t || ''}</span>}
            {n.view === 'network' && <span className="side-count">{counts.l || ''}</span>}
          </button>
        ))}
      </div>
      <div className="side-sets">
        <div className="side-head"><span>Sets</span><button onClick={() => { const id = createSet(`Set ${counts.s + 1}`); navigate({ view: 'sets', id }); }} aria-label="New set"><Plus size={14} /></button></div>
        {recent.map(st => (
          <button key={st.id} className={`side-set${route.view === 'sets' && route.id === st.id ? ' is-on' : ''}`} onClick={() => navigate({ view: 'sets', id: st.id })}>
            <span className="side-set-dot" /><span>{st.name}</span><span className="side-count">{st.items.length}</span>
          </button>
        ))}
      </div>
      {ideaList.length > 0 && (
        <div className="side-ideas">
          <button className="side-head" onClick={() => setShowIdeas(v => !v)}><span><Lightbulb size={13} /> Ideas</span><span className="side-count">{ideaList.length}</span></button>
          {showIdeas && ideaList.map(i => (
            <div key={i.id} className="idea">
              <button className="idea-text" title="Search for it" onClick={() => ui.set(s => ({ ...s, palette: true, paletteQuery: i.text.replace(/[→×?]/g, ' ') }))}>{i.kind === 'artist' ? <b>{i.text}</b> : i.text}</button>
              <button className="idea-x" onClick={() => deleteIdea(i.id)} aria-label="Remove"><X size={12} /></button>
            </div>
          ))}
        </div>
      )}
      <div className="side-foot">
        {an > 0 && <div className="side-status"><Spinner size={11} /> Analyzing {an}</div>}
        <button className={`side-am st-${am}`} onClick={() => navigate({ view: 'settings' })}>
          <Music2 size={14} /><span>{am === 'authorized' ? 'Apple Music' : am === 'ready' ? 'Sign in to Apple Music' : am === 'loading' ? 'Connecting…' : am === 'error' ? 'Apple Music error' : 'Connect Apple Music'}</span>
          <i className="am-dot" />
        </button>
        <button className={`side-item${route.view === 'settings' ? ' is-on' : ''}`} onClick={() => navigate({ view: 'settings' })}><Settings2 size={18} /><span>Settings</span></button>
      </div>
    </nav>
  );
}

function TabBar() {
  const route = useUI(s => s.route);
  const items: { view: View | 'search'; label: string; icon: ReactNode }[] = [
    { view: 'map', label: 'Map', icon: <MapIcon size={20} /> },
    { view: 'crate', label: 'Crate', icon: <Disc3 size={20} /> },
    { view: 'search', label: 'Search', icon: <Search size={20} /> },
    { view: 'sets', label: 'Sets', icon: <ListMusic size={20} /> },
  ];
  const more: View[] = ['network', 'wheel', 'import', 'settings'];
  return (
    <nav className="tabbar">
      {items.map(i => (
        <button key={i.view} className={route.view === i.view ? 'is-on' : ''} onClick={() => (i.view === 'search' ? ui.set(s => ({ ...s, palette: true })) : navigate({ view: i.view as View }))}>
          {i.icon}<span>{i.label}</span>
        </button>
      ))}
      <Menu width={200} align="end" trigger={open => (
        <button className={more.includes(route.view) ? 'is-on' : ''} onClick={open}><MoreHorizontal size={20} /><span>More</span></button>
      )} items={[
        { label: 'Network', icon: <Waypoints size={15} />, onSelect: () => navigate({ view: 'network' }) },
        { label: 'Key wheel', icon: <CircleDot size={15} />, onSelect: () => navigate({ view: 'wheel' }) },
        { label: 'Import', icon: <Download size={15} />, onSelect: () => navigate({ view: 'import' }) },
        { label: 'Settings', icon: <Settings2 size={15} />, onSelect: () => navigate({ view: 'settings' }) },
      ]} />
    </nav>
  );
}

function usePlayerErrors() {
  useEffect(() => {
    let last: string | undefined;
    return player.subscribe(() => {
      const e = player.get().error;
      if (e && e !== last) toast(e, undefined, 'error');
      last = e;
    });
  }, []);
}

function useShortcuts() {
  useEffect(() => {
    const onKey = (e: KeyboardEvent) => {
      const el = e.target as HTMLElement;
      const typing = el && (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA' || el.isContentEditable || el.tagName === 'SELECT');
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'k') { e.preventDefault(); ui.set(s => ({ ...s, palette: !s.palette, paletteMode: 'go' })); return; }
      if ((e.metaKey || e.ctrlKey) && e.key.toLowerCase() === 'z' && !typing) { e.preventDefault(); const l = undo(); if (l) toast('Undid: ' + l); return; }
      if (typing || e.metaKey || e.ctrlKey || e.altKey) return;
      // a focused button already answers Space and Enter itself
      if ((e.key === ' ' || e.key === 'Enter') && el?.closest('button, a, [role=button], [role=radio], [role=menuitem]')) return;
      const st = ui.get();
      if (st.palette || st.linkPicker || st.addToSet || st.editTrack) return;
      const sel = st.selection;
      switch (e.key) {
        case ' ': e.preventDefault(); togglePlay(sel?.type === 'track' ? sel.id : undefined); break;
        case 'Escape': if (st.target) ui.set(s => ({ ...s, target: null })); else select(null); break;
        case '/': e.preventDefault(); ui.set(s => ({ ...s, palette: true })); break;
        case 'm': navigate({ view: 'map' }); break;
        case 'c': navigate({ view: 'crate' }); break;
        case 's': navigate({ view: 'sets' }); break;
        case 'w': navigate({ view: 'wheel' }); break;
        case 'n': if (sel?.type === 'track') ui.set(s => ({ ...s, linkPicker: { from: sel.id, dir: 'out' } })); break;
        case 'a': if (sel?.type === 'link') { const l = app.get().links[sel.id]; if (l) auditionPair(l.from, l.to, { technique: l.technique, bars: l.bars, linkId: l.id, mashup: l.kind === 'mashup' }); } break;
        case '0': case '1': case '2': case '3': case '4': case '5':
          if (sel?.type === 'link') { updateLink(sel.id, { rating: +e.key }); toast(`Rated ${e.key}`); }
          break;
      }
    };
    window.addEventListener('keydown', onKey);
    return () => window.removeEventListener('keydown', onKey);
  }, []);
}

function useFileDrop() {
  const [over, setOver] = useState(false);
  useEffect(() => {
    let depth = 0;
    const hasFile = (e: DragEvent) => !!e.dataTransfer && [...e.dataTransfer.types].includes('Files');
    const enter = (e: DragEvent) => { if (!hasFile(e)) return; depth++; setOver(true); };
    const leave = (e: DragEvent) => { if (!hasFile(e)) return; depth = Math.max(0, depth - 1); if (!depth) setOver(false); };
    const overH = (e: DragEvent) => { if (hasFile(e)) e.preventDefault(); };
    const drop = (e: DragEvent) => {
      if (!hasFile(e)) return;
      e.preventDefault(); depth = 0; setOver(false);
      const f = e.dataTransfer!.files[0];
      if (f && /\.json$/i.test(f.name)) importBundleFile(f);
      else if (f) toast('Drop a .segue.json file (rekordbox XML goes through Import)');
    };
    window.addEventListener('dragenter', enter); window.addEventListener('dragleave', leave); window.addEventListener('dragover', overH); window.addEventListener('drop', drop);
    return () => { window.removeEventListener('dragenter', enter); window.removeEventListener('dragleave', leave); window.removeEventListener('dragover', overH); window.removeEventListener('drop', drop); };
  }, []);
  return over;
}

function useShareLink() {
  useEffect(() => {
    const check = () => {
      const m = /#share=([\w-]+)/.exec(location.hash);
      if (m) ui.set(s => ({ ...s, shareView: m[1] }));
    };
    check();
    window.addEventListener('hashchange', check);
    return () => window.removeEventListener('hashchange', check);
  }, []);
}

function ShareModal() {
  const frag = useUI(s => s.shareView);
  const [b, setB] = useState<Bundle | null | undefined>(undefined);
  useEffect(() => { if (frag) readShare(frag).then(setB); else setB(undefined); }, [frag]);
  if (!frag) return null;
  const close = () => { ui.set(s => ({ ...s, shareView: null })); history.replaceState(null, '', '#/sets'); ui.set(s => ({ ...s, route: { view: 'sets' } })); };
  const set = b?.sets[0];
  return (
    <Modal open onClose={close} title={set ? set.name : 'Shared set'} width={480}
      footer={b ? <><Button variant="ghost" onClick={close}>Not now</Button><Button variant="primary" onClick={() => { mergeBundle(b); toast('Set added'); const id = Object.values(app.get().sets).find(x => x.name === set?.name)?.id; ui.set(s => ({ ...s, shareView: null })); navigate({ view: 'sets', id }, true); }}>Add to my library</Button></> : undefined}>
      {b === undefined ? <Spinner /> : !b ? <p>This link is broken or incomplete.</p> : (
        <div className="share-list">
          {set?.items.map((it, i) => { const t = b.tracks.find(x => x.id === it.trackId); return t && (
            <div key={i} className="mini-row"><span className="set-n">{String(i + 1).padStart(2, '0')}</span><Artwork track={t} size={30} /><span className="mini-text"><span>{t.title}</span><span className="muted">{t.artist}</span></span></div>
          ); })}
        </div>
      )}
    </Modal>
  );
}

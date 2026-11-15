import { useState } from 'react';
import { Music2, KeyRound, LogIn, LogOut, Check, AlertTriangle, RefreshCw, Trash2, Database, Keyboard } from 'lucide-react';
import { useApp, updateSettings, resetLibrary, undo, app, makeBundle } from '../lib/state.ts';
import { toast } from '../lib/ui.ts';
import { amStore, configureMusicKit, authorize, unauthorize } from '../lib/musickit.ts';
import { mintDeveloperToken, tokenInfo } from '../lib/token.ts';
import { reanalyze } from '../lib/audio/analysis.ts';
import { ANALYZER_VERSION } from '../lib/audio/analyze.ts';
import { download } from '../lib/util.ts';
import { Button, Segmented, Field, Spinner, Kbd } from '../components/ui.tsx';

export function SettingsView() {
  const s = useApp(x => x.settings, Object.is);
  return (
    <div className="settings">
      <header className="view-head"><div className="view-title"><h1>Settings</h1></div></header>
      <div className="settings-body">
        <AppleMusicSettings />
        <section className="card">
          <h2>Keys and tempo</h2>
          <Field label="Key notation">
            <Segmented value={s.notation} onChange={v => updateSettings({ notation: v })} options={[{ value: 'camelot', label: 'Camelot 8A' }, { value: 'open', label: 'Open Key 1m' }, { value: 'musical', label: 'Musical Am' }]} />
          </Field>
          <Field label="Tempo range" hint="Detected tempos fold into this range: in 88–176 an 80 BPM groove reads as 160, in 70–140 a 174 track reads as 87.">
            <Segmented value={`${s.bpmMin}-${s.bpmMax}`} onChange={v => { const [a, b] = v.split('-').map(Number); updateSettings({ bpmMin: a, bpmMax: b }); }} options={[
              { value: '70-140', label: '70–140' }, { value: '78-156', label: '78–156' }, { value: '88-176', label: '88–176' }, { value: '100-200', label: '100–200' },
            ]} />
          </Field>
          <div className="row-gap">
            <label className="toggle"><input type="checkbox" checked={s.autoAnalyze} onChange={e => updateSettings({ autoAnalyze: e.target.checked })} /> Analyze new songs automatically</label>
            <label className="toggle"><input type="checkbox" checked={s.autoGain} onChange={e => updateSettings({ autoGain: e.target.checked })} /> Level previews by loudness</label>
          </div>
          <div className="row-gap">
            <Button size="sm" icon={<RefreshCw size={14} />} onClick={() => { const ids = Object.values(app.get().tracks).filter(t => t.previewUrl).map(t => t.id); ids.forEach(reanalyze); toast(`Re-analyzing ${ids.length} songs`); }}>Analyze everything again</Button>
            <span className="muted small">Analyzer v{ANALYZER_VERSION} · reads the 30-second preview</span>
          </div>
        </section>
        <section className="card">
          <h2>Library</h2>
          <div className="row-gap">
            <Button size="sm" icon={<Database size={14} />} onClick={() => download(`segue-backup-${new Date().toISOString().slice(0, 10)}.segue.json`, JSON.stringify(makeBundle()), 'application/json')}>Save backup</Button>
            <Button size="sm" variant="danger" icon={<Trash2 size={14} />} onClick={() => { if (confirm('Clear every song, transition and set from this browser?')) { resetLibrary(); toast('Library cleared', { label: 'Undo', run: () => undo() }); } }}>Clear library</Button>
          </div>
          <p className="muted small">Your library is stored in this browser only. Backups move it between devices.</p>
        </section>
        <section className="card">
          <h2><Keyboard size={16} /> Shortcuts</h2>
          <dl className="shortcuts">
            <dt><Kbd>⌘</Kbd><Kbd>K</Kbd></dt><dd>Search and jump</dd>
            <dt><Kbd>Space</Kbd></dt><dd>Play or pause</dd>
            <dt><Kbd>N</Kbd></dt><dd>Add what comes next to the selected song</dd>
            <dt><Kbd>A</Kbd></dt><dd>Audition the selected transition</dd>
            <dt><Kbd>1</Kbd>–<Kbd>5</Kbd></dt><dd>Rate the selected transition</dd>
            <dt><Kbd>M</Kbd> <Kbd>C</Kbd> <Kbd>S</Kbd> <Kbd>W</Kbd></dt><dd>Map, Crate, Sets, Wheel</dd>
            <dt><Kbd>⌘</Kbd><Kbd>Z</Kbd></dt><dd>Undo a delete</dd>
            <dt><Kbd>Esc</Kbd></dt><dd>Close</dd>
          </dl>
        </section>
      </div>
    </div>
  );
}

function AppleMusicSettings() {
  const am = amStore.use(x => x);
  const token = useApp(x => x.settings.developerToken);
  const [paste, setPaste] = useState('');
  const [p8, setP8] = useState<string | null>(null);
  const [kid, setKid] = useState('');
  const [team, setTeam] = useState('');
  const [busy, setBusy] = useState(false);
  const info = tokenInfo(token || (window as any).__SEGUE_CONFIG__?.developerToken);
  const days = info ? Math.round((info.exp * 1000 - Date.now()) / 864e5) : null;

  const useToken = async (t: string) => {
    if (!tokenInfo(t)) { toast('That doesn’t look like a developer token', undefined, 'error'); return; }
    updateSettings({ developerToken: t });
    setBusy(true);
    await configureMusicKit(t);
    setBusy(false);
    if (amStore.get().status === 'ready' || amStore.get().status === 'authorized') toast('Apple Music connected');
  };
  const mint = async () => {
    if (!p8 || !kid || !team) return;
    setBusy(true);
    try {
      const t = await mintDeveloperToken(p8, kid, team, { days: 180 });
      setP8(null);
      await useToken(t);
    } catch (e: any) { toast('Could not sign: ' + (e?.message ?? e), undefined, 'error'); }
    setBusy(false);
  };
  return (
    <section className="card">
      <h2><Music2 size={16} /> Apple Music</h2>
      <div className={`am-status st-${am.status}`}>
        {am.status === 'authorized' && <><Check size={15} /> Signed in · storefront {am.storefront.toUpperCase()}</>}
        {am.status === 'ready' && <><Check size={15} /> Connected · not signed in</>}
        {am.status === 'loading' && <><Spinner /> Connecting…</>}
        {am.status === 'no-token' && <><KeyRound size={15} /> Not connected. Search and previews use Apple’s public catalog.</>}
        {am.status === 'error' && <><AlertTriangle size={15} /> {am.error}</>}
        {days != null && am.status !== 'no-token' && <span className="muted small">Token expires in {days} days</span>}
      </div>
      {am.status === 'ready' && <Button variant="primary" icon={<LogIn size={15} />} onClick={() => authorize().catch(e => toast(e?.message ?? 'Sign-in cancelled'))}>Sign in with Apple Music</Button>}
      {am.status === 'authorized' && <Button icon={<LogOut size={15} />} onClick={() => unauthorize()}>Sign out</Button>}
      <details className="token-box" open={am.status === 'no-token' || am.status === 'error'}>
        <summary>Developer token</summary>
        <p className="muted small">Make a MusicKit key at developer.apple.com → Certificates, Identifiers &amp; Profiles → Keys (tick Media Services). Drop the .p8 here with its Key ID and your Team ID; the token is signed in this browser and the key isn’t kept.</p>
        <div className="edit-grid three">
          <Field label=".p8 key"><label className="file-btn">{p8 ? 'Key loaded' : 'Choose file'}<input type="file" accept=".p8,text/plain" hidden onChange={async e => { const f = e.target.files?.[0]; if (f) { setP8(await f.text()); const m = /AuthKey_([A-Z0-9]{10})/.exec(f.name); if (m) setKid(m[1]); } }} /></label></Field>
          <Field label="Key ID"><input value={kid} onChange={e => setKid(e.target.value.trim())} placeholder="ABC123DEFG" /></Field>
          <Field label="Team ID"><input value={team} onChange={e => setTeam(e.target.value.trim())} placeholder="Team ID" /></Field>
        </div>
        <Button size="sm" variant="primary" disabled={!p8 || !kid || !team || busy} onClick={mint}>Create token</Button>
        <div className="or">or paste a token</div>
        <div className="row-gap"><input className="grow mono" value={paste} onChange={e => setPaste(e.target.value)} placeholder="eyJhbGciOiJFUzI1NiIs…" /><Button size="sm" disabled={!paste.trim() || busy} onClick={() => useToken(paste.trim())}>Use</Button></div>
        {token && <Button size="sm" variant="ghost" onClick={() => { updateSettings({ developerToken: undefined }); location.reload(); }}>Forget saved token</Button>}
      </details>
    </section>
  );
}

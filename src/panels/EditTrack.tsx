import { useRef, useState } from 'react';
import { Search, RotateCcw } from 'lucide-react';
import { useApp, updateTrack, replaceTrack, undo } from '../lib/state.ts';
import { ui, useUI, select, toast } from '../lib/ui.ts';
import type { Track } from '../lib/model.ts';
import { trackKey } from '../lib/model.ts';
import { ALL_CAMELOT, fromCamelot, camelotString, keyColor, sameKey, formatKey, musicalName } from '../lib/camelot.ts';
import { Modal, Button, Field, Spinner } from '../components/ui.tsx';
import { Artwork } from '../components/music.tsx';
import { useCatalogSearch } from './search.ts';

export function EditTrackModal() {
  const id = useUI(s => s.editTrack);
  const t = useApp(s => (id ? s.tracks[id] : undefined), Object.is);
  if (!id || !t) return null;
  return <Editor t={t} key={t.id} />;
}

function Editor({ t }: { t: Track }) {
  const close = () => ui.set(s => ({ ...s, editTrack: null }));
  const [title, setTitle] = useState(t.title);
  const [artist, setArtist] = useState(t.artist);
  const [bpm, setBpm] = useState(t.override?.bpm ? String(t.override.bpm) : '');
  const [key, setKey] = useState(t.override?.key);
  const [energy, setEnergy] = useState(t.override?.energy ? String(t.override.energy) : '');
  const taps = useRef<number[]>([]);
  const [q, setQ] = useState(t.appleId ? t.title + ' ' + t.artist : (t.origin?.raw ?? t.title));
  const [searching, setSearching] = useState(false);
  const cat = useCatalogSearch(q, searching);
  const detected = t.analysis;

  const tap = () => {
    const now = performance.now();
    taps.current = [...taps.current.filter(x => now - x < 3000), now].slice(-9);
    if (taps.current.length >= 3) {
      const iv = taps.current.slice(1).map((x, i) => x - taps.current[i]);
      setBpm((60000 / (iv.reduce((a, b) => a + b, 0) / iv.length)).toFixed(1));
    }
  };
  const save = () => {
    const b = parseFloat(bpm), e = parseFloat(energy);
    updateTrack(t.id, { title: title.trim() || t.title, artist: artist.trim() || t.artist, override: { bpm: isFinite(b) && b > 30 ? b : undefined, key, energy: isFinite(e) ? Math.max(1, Math.min(10, Math.round(e))) : undefined } });
    close();
  };
  return (
    <Modal open onClose={close} title="Edit song" width={600} footer={<><Button variant="ghost" onClick={close}>Cancel</Button><Button variant="primary" onClick={save}>Save</Button></>}>
      <div className="edit-grid">
        <Field label="Title"><input value={title} onChange={e => setTitle(e.target.value)} /></Field>
        <Field label="Artist"><input value={artist} onChange={e => setArtist(e.target.value)} /></Field>
      </div>
      <div className="edit-grid three">
        <Field label="BPM" hint={detected?.bpm ? `Detected ${detected.bpm.toFixed(1)}` : undefined}>
          <div className="input-row">
            <input value={bpm} onChange={e => setBpm(e.target.value)} placeholder={detected?.bpm ? detected.bpm.toFixed(1) : '—'} inputMode="decimal" />
            <Button size="sm" onClick={tap} title="Tap along to the beat">Tap</Button>
          </div>
        </Field>
        <Field label="Half / double"><div className="input-row"><Button size="sm" onClick={() => setBpm(v => String(+(parseFloat(v || String(detected?.bpm ?? 0)) / 2).toFixed(1)))}>÷2</Button><Button size="sm" onClick={() => setBpm(v => String(+(parseFloat(v || String(detected?.bpm ?? 0)) * 2).toFixed(1)))}>×2</Button></div></Field>
        <Field label="Energy" hint={detected?.energy ? `Detected ${detected.energy}` : undefined}><input value={energy} onChange={e => setEnergy(e.target.value)} placeholder={detected?.energy ? String(detected.energy) : '1–10'} inputMode="numeric" /></Field>
      </div>
      <Field label={<span className="row-gap">Key {detected?.key && <span className="muted">· detected {formatKey(detected.key)} ({musicalName(detected.key)})</span>}{key && <button className="link" onClick={() => setKey(undefined)}><RotateCcw size={12} /> Use detected</button>}</span>}>
        <div className="key-grid">
          {ALL_CAMELOT.map(c => {
            const k = fromCamelot(c);
            const on = key ? sameKey(key, k) : sameKey(trackKey(t), k);
            return <button key={camelotString(c)} className={`key-cell${on ? ' is-on' : ''}${!key && on ? ' is-detected' : ''}`} style={{ '--k': keyColor(c) } as React.CSSProperties} onClick={() => setKey(k)} title={musicalName(k)}>{camelotString(c)}<small>{musicalName(k)}</small></button>;
          })}
        </div>
      </Field>
      {(
        <div className="rematch">
          {!searching ? <Button size="sm" variant="ghost" icon={<Search size={14} />} onClick={() => setSearching(true)}>{t.appleId ? 'Wrong song? Find the right one' : 'Find it on Apple Music'}</Button> : (
            <>
              <div className="search-input"><Search size={15} /><input value={q} onChange={e => setQ(e.target.value)} autoFocus />{cat.pending && <Spinner />}</div>
              <div className="picker-list short">
                {cat.results.map(c => (
                  <button key={c.appleId} className={`pick-row${c.appleId === t.appleId ? ' is-current' : ''}`} onClick={() => { const id = replaceTrack(t.id, c); close(); select({ type: 'track', id }); toast('Match changed', { label: 'Undo', run: () => undo() }); }}>
                    <Artwork track={c} size={34} /><span className="pick-text"><span className="pick-title">{c.title}</span><span className="pick-sub">{c.artist} · {c.album}</span></span>
                  </button>
                ))}
              </div>
            </>
          )}
        </div>
      )}
    </Modal>
  );
}

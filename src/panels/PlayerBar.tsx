import { useEffect, useState, type CSSProperties } from 'react';
import { Play, Pause, Square, SkipForward, SkipBack, Volume2, VolumeX, Headphones, Music2, Loader2 } from 'lucide-react';
import { usePlayer, player, togglePlay, stopAll, previewPosition, seekPreview, setVolume, audioTime, chainIndexAt, chainFaderAt, playChain, type Plan } from '../lib/audio/engine.ts';
import { useApp } from '../lib/state.ts';
import { select } from '../lib/ui.ts';
import { amStore } from '../lib/musickit.ts';
import { Artwork, KeyBadge } from '../components/music.tsx';
import { Waveform } from '../components/Waveform.tsx';
import { trackKey, TECHNIQUES } from '../lib/model.ts';
import { keyColor } from '../lib/camelot.ts';
import { fmtTime } from '../lib/util.ts';

function useTicker(on: boolean, fps = 30) {
  const [, set] = useState(0);
  useEffect(() => {
    if (!on) return;
    let raf = 0, last = 0;
    const loop = (t: number) => { if (t - last > 1000 / fps) { last = t; set(x => x + 1); } raf = requestAnimationFrame(loop); };
    raf = requestAnimationFrame(loop);
    return () => cancelAnimationFrame(raf);
  }, [on, fps]);
}

export function PlayerBar() {
  const s = usePlayer(x => ({ mode: x.mode, trackId: x.trackId, playing: x.playing, loading: x.loading, plan: x.plan, volume: x.volume, error: x.error }));
  const tracks = useApp(x => x.tracks, Object.is);
  const am = amStore.use(x => ({ time: x.time, duration: x.duration }));
  useTicker(s.playing && s.mode !== 'apple');

  const plan = s.plan;
  const now = audioTime();
  const ci = plan ? chainIndexAt(plan, now) : 0;
  const curId = plan ? plan.tracks[ci]?.trackId : s.trackId;
  const cur = curId ? tracks[curId] : undefined;
  const idle = s.mode === 'idle' && !s.trackId;

  return (
    <footer className={`player${idle ? ' is-idle' : ''}`} style={{ '--k': keyColor(trackKey(cur)) } as CSSProperties}>
      <div className="pl-now" onClick={() => cur && select({ type: 'track', id: cur.id })}>
        {cur ? <Artwork track={cur} size={44} /> : <span className="art pl-empty-art" style={{ width: 44, height: 44 }}><Headphones size={18} /></span>}
        <div className="pl-text">
          <span className="pl-title">{cur?.title ?? 'Nothing playing'}</span>
          <span className="pl-sub">{cur ? cur.artist : ''}</span>
        </div>
        {cur && s.mode !== 'idle' && <span className={`pl-src src-${s.mode}`}>{s.mode === 'apple' ? <><Music2 size={11} /> Apple Music</> : s.mode === 'chain' ? (plan?.kind === 'set' ? 'Set mix' : 'Audition') : 'Preview'}</span>}
      </div>

      <div className="pl-center">
        <div className="pl-transport">
          {s.mode === 'chain' && plan?.kind === 'set' && <button className="pl-btn" onClick={() => skip(-1)} aria-label="Previous transition"><SkipBack size={16} /></button>}
          <button className="pl-btn pl-main" onClick={() => togglePlay()} disabled={idle} aria-label={s.playing ? 'Pause' : 'Play'}>
            {s.loading ? <Loader2 size={18} className="spin" /> : s.playing ? <Pause size={18} fill="currentColor" /> : <Play size={18} fill="currentColor" />}
          </button>
          {s.mode === 'chain' && plan?.kind === 'set' && <button className="pl-btn" onClick={() => skip(1)} aria-label="Next transition"><SkipForward size={16} /></button>}
          {!idle && <button className="pl-btn" onClick={stopAll} aria-label="Stop"><Square size={14} fill="currentColor" /></button>}
        </div>
        <div className="pl-progress">
          {s.mode === 'preview' && cur && <>
            <span className="pl-time">{fmtTime(previewPosition().pos)}</span>
            <Waveform trackId={cur.id} height={30} progress={() => { const p = previewPosition(); return p.pos / p.dur; }} onSeek={f => seekPreview(f * previewPosition().dur)} />
            <span className="pl-time">{fmtTime(previewPosition().dur)}</span>
          </>}
          {s.mode === 'chain' && plan && <ChainTimeline plan={plan} now={now} />}
          {s.mode === 'apple' && <>
            <span className="pl-time">{fmtTime(am.time)}</span>
            <div className="pl-bar" onPointerDown={e => { const r = e.currentTarget.getBoundingClientRect(); seekPreview(((e.clientX - r.left) / r.width) * am.duration); }}><i style={{ width: `${am.duration ? (am.time / am.duration) * 100 : 0}%` }} /></div>
            <span className="pl-time">{fmtTime(am.duration)}</span>
          </>}
          {s.error && <span className="pl-error">{s.error}</span>}
        </div>
      </div>

      <div className="pl-right">
        {s.mode === 'chain' && plan && <Crossfader plan={plan} now={now} />}
        <div className="pl-vol">
          <button className="pl-btn" onClick={() => setVolume(s.volume > 0 ? 0 : 0.9)} aria-label="Mute">{s.volume > 0 ? <Volume2 size={16} /> : <VolumeX size={16} />}</button>
          <input type="range" min={0} max={1} step={0.01} value={s.volume} onChange={e => setVolume(+e.target.value)} aria-label="Volume" />
        </div>
      </div>
    </footer>
  );
}

/** Restarts the mix one transition later or earlier, measured against the whole set. */
function skip(d: number) {
  const st = player.get();
  const all = st.chainAll ?? st.chainItems;
  if (!st.plan || !all) return;
  const cur = st.plan.tracks[chainIndexAt(st.plan, audioTime())];
  const at = Math.max(0, all.findIndex(x => x.index === cur?.index && x.trackId === cur?.trackId));
  const start = Math.max(0, Math.min(all.length - 2, at + d));
  playChain(all.slice(start), 'set', { setId: st.chainSetId, all });
}

function ChainTimeline({ plan, now }: { plan: Plan; now: number }) {
  const tracks = useApp(x => x.tracks, Object.is);
  const total = plan.end - plan.t0;
  const pos = Math.max(0, Math.min(1, (now - plan.t0) / total));
  return (
    <>
      <span className="pl-time">{fmtTime(now - plan.t0)}</span>
      <div className="chain-tl">
        {plan.tracks.map((t, i) => {
          const left = ((t.start - plan.t0) / total) * 100, w = ((t.end - t.start) / total) * 100;
          return <span key={i} className="chain-seg" style={{ left: left + '%', width: w + '%', top: i % 2 ? '52%' : '8%', '--k': keyColor(trackKey(tracks[t.trackId])) } as CSSProperties} title={tracks[t.trackId]?.title} />;
        })}
        {plan.transitions.map((tr, i) => <span key={'t' + i} className="chain-tr" style={{ left: ((tr.tb - plan.t0) / total) * 100 + '%', width: ((tr.te - tr.tb) / total) * 100 + '%' }} />)}
        <span className="chain-head" style={{ left: pos * 100 + '%' }} />
      </div>
      <span className="pl-time">{fmtTime(total)}</span>
    </>
  );
}

function Crossfader({ plan, now }: { plan: Plan; now: number }) {
  const tracks = useApp(x => x.tracks, Object.is);
  const { tr, x } = chainFaderAt(plan, now);
  const i = chainIndexAt(plan, now);
  const a = tr ? plan.tracks[tr.from] : plan.tracks[i];
  const b = tr ? plan.tracks[tr.to] : plan.tracks[i + 1];
  const tech = tr ? (tr.technique === 'mashup' ? 'Mashup' : TECHNIQUES.find(t => t.id === tr.technique)?.label) : null;
  const pb = b ? plan.tracks.indexOf(b) : -1;
  const synced = pb > 0 ? plan.tracks[pb].synced : false;
  const semis = pb > 0 ? plan.tracks[pb].semis : 0;
  return (
    <div className="xf">
      <div className="xf-labels">
        <KeyBadge k={trackKey(tracks[a?.trackId ?? ''])} size="sm" />
        <span className="xf-mid">{tech ? <>{tech}{synced ? ` · synced${Math.abs(semis) >= 0.05 ? ` ${semis > 0 ? '+' : '−'}${Math.abs(semis).toFixed(1)} st` : ''}` : ' · free'}</> : b ? 'Next' : 'Outro'}</span>
        {b && <KeyBadge k={trackKey(tracks[b.trackId])} size="sm" />}
      </div>
      <div className="xf-track"><i style={{ left: `${(tr ? x : 0) * 100}%` }} /></div>
    </div>
  );
}

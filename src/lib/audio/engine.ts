import { createStore } from '../store.ts';
import type { Track, TrackId, Technique } from '../model.ts';
import { trackBpm } from '../model.ts';
import { app } from '../state.ts';
import { loadBuffer } from './buffers.ts';
import { tempoRelation } from '../camelot.ts';
import { amPlay, amPause, amResume, amSeek, amStop, amSetVolume, amStore } from '../musickit.ts';
import { toast } from '../ui.ts';

/* Web Audio player for 30-second previews: single-song preview, plus scheduled chains that beatmatch and
   crossfade previews (a two-song audition of a transition, or a whole set as a short megamix). */

export interface ChainItem { trackId: TrackId; technique?: Technique; bars?: number; linkId?: string; mashup?: boolean; index?: number }
export interface PlanTrack { trackId: TrackId; start: number; end: number; offset: number; rate: number; synced: boolean; semis: number; gain: number; bpm?: number; index?: number }
export interface PlanTransition { from: number; to: number; tb: number; te: number; technique: Technique | 'mashup'; synced: boolean; bars: number; linkId?: string }
export interface Plan { t0: number; end: number; tracks: PlanTrack[]; transitions: PlanTransition[]; kind: 'audition' | 'set' }

export interface PlayerState {
  mode: 'idle' | 'preview' | 'chain' | 'apple';
  trackId: TrackId | null;
  playing: boolean;
  loading: boolean;
  plan: Plan | null;
  chainItems: ChainItem[] | null;
  /** the whole list a set mix came from, so skipping can go back past where it started */
  chainAll?: ChainItem[] | null;
  chainKind?: 'audition' | 'set';
  chainSetId?: string;
  error?: string;
  volume: number;
}
export const player = createStore<PlayerState>({ mode: 'idle', trackId: null, playing: false, loading: false, plan: null, chainItems: null, volume: 0.9 });
export const usePlayer = player.use;

let ctx: AudioContext | null = null;
let master: GainNode;
let analyserNode: AnalyserNode;
const DB = (db: number) => Math.pow(10, db / 20);

function ensureCtx(): AudioContext {
  if (!ctx) {
    try { const as = (navigator as any).audioSession; if (as) as.type = 'playback'; } catch { /* older Safari */ }
    ctx = new AudioContext({ latencyHint: 'interactive' });
    master = ctx.createGain();
    master.gain.value = player.get().volume;
    const limiter = ctx.createDynamicsCompressor();
    limiter.threshold.value = -1.5; limiter.knee.value = 0; limiter.ratio.value = 20; limiter.attack.value = 0.002; limiter.release.value = 0.1;
    analyserNode = ctx.createAnalyser();
    analyserNode.fftSize = 2048;
    master.connect(limiter); limiter.connect(analyserNode); analyserNode.connect(ctx.destination);
  }
  if (ctx.state === 'suspended' && player.get().playing !== false) ctx.resume();
  return ctx;
}
export function unlockAudio() { const c = ensureCtx(); if (c.state === 'suspended') c.resume(); }
export const getAnalyser = () => (ctx ? analyserNode : null);
export const audioTime = () => ctx?.currentTime ?? 0;

interface Voice {
  trackId: TrackId;
  src: AudioBufferSourceNode;
  loopSrc?: AudioBufferSourceNode;
  trim: GainNode; low: BiquadFilterNode; mid: BiquadFilterNode; high: BiquadFilterNode; hp: BiquadFilterNode; lp: BiquadFilterNode;
  fader: GainNode; send: GainNode; out: GainNode;
  startCtx: number; offset: number; rate: number;
}
let voices: Voice[] = [];
let echoBus: { delay: DelayNode; fb: GainNode; wet: GainNode } | null = null;

function getEcho() {
  const c = ensureCtx();
  if (!echoBus) {
    const delay = c.createDelay(4);
    const fb = c.createGain(); fb.gain.value = 0;
    const wet = c.createGain(); wet.gain.value = 0.8;
    const hp = c.createBiquadFilter(); hp.type = 'highpass'; hp.frequency.value = 350;
    delay.connect(fb); fb.connect(hp); hp.connect(delay); delay.connect(wet); wet.connect(master);
    echoBus = { delay, fb, wet };
  }
  return echoBus;
}

function makeVoice(buf: AudioBuffer, trackId: TrackId, gain: number, rate = 1): Voice {
  const c = ensureCtx();
  const src = c.createBufferSource();
  src.buffer = buf;
  src.playbackRate.value = rate;
  const trim = c.createGain(); trim.gain.value = gain;
  const low = c.createBiquadFilter(); low.type = 'lowshelf'; low.frequency.value = 180;
  const mid = c.createBiquadFilter(); mid.type = 'peaking'; mid.frequency.value = 1000; mid.Q.value = 0.7;
  const high = c.createBiquadFilter(); high.type = 'highshelf'; high.frequency.value = 4500;
  const hp = c.createBiquadFilter(); hp.type = 'highpass'; hp.frequency.value = 10; hp.Q.value = 0.9;
  const lp = c.createBiquadFilter(); lp.type = 'lowpass'; lp.frequency.value = 22000; lp.Q.value = 0.9;
  const fader = c.createGain();
  const send = c.createGain(); send.gain.value = 0;
  const out = c.createGain();
  src.connect(trim); trim.connect(low); low.connect(mid); mid.connect(high); high.connect(hp); hp.connect(lp); lp.connect(fader); fader.connect(out); out.connect(master);
  lp.connect(send); send.connect(getEcho().delay);
  const v: Voice = { trackId, src, trim, low, mid, high, hp, lp, fader, send, out, startCtx: 0, offset: 0, rate };
  voices.push(v);
  return v;
}

function killVoices() {
  for (const v of voices) {
    try { v.src.onended = null; v.src.stop(); } catch { /* not started */ }
    try { v.loopSrc?.stop(); } catch { /* */ }
    try { v.out.disconnect(); v.send.disconnect(); } catch { /* */ }
  }
  voices = [];
  if (echoBus && ctx) { echoBus.fb.gain.cancelScheduledValues(0); echoBus.fb.gain.value = 0; }
}

function gainFor(t: Track | undefined): number {
  if (!app.get().settings.autoGain || t?.analysis?.loudness == null || !isFinite(t.analysis.loudness)) return DB(-3);
  const db = Math.max(-9, Math.min(5, -12 - t.analysis.loudness));
  return DB(db - 1);
}

export function stopAll() {
  killVoices();
  if (player.get().mode === 'apple') amStop();
  if (ctx && ctx.state === 'suspended') ctx.resume();
  previewVoice = null;
  player.set(s => ({ ...s, mode: 'idle', playing: false, loading: false, plan: null, chainItems: null, chainAll: null, chainSetId: undefined }));
}

/* ---------------- preview ---------------- */
let previewVoice: Voice | null = null;
let previewDur = 30;

export async function playPreview(id: TrackId, at = 0, loose?: Pick<Track, 'id' | 'previewUrl'>) {
  pausedAt = null;
  const c = ensureCtx();
  if (c.state === 'suspended') await c.resume();
  if (player.get().mode === 'apple') await amStop();
  killVoices();
  player.set(s => ({ ...s, mode: 'preview', trackId: id, loading: true, playing: false, plan: null, chainItems: null, error: undefined }));
  const t = app.get().tracks[id] ?? (loose as Track | undefined);
  try {
    if (!t) throw new Error('Song not found');
    const buf = await loadBuffer(t);
    const st = player.get();
    if (st.trackId !== id || st.mode !== 'preview') return;
    killVoices();
    const v = makeVoice(buf, id, gainFor(t));
    const when = c.currentTime + 0.03;
    v.fader.gain.setValueAtTime(0, when); v.fader.gain.linearRampToValueAtTime(1, when + 0.04);
    const off = Math.max(0, Math.min(at, buf.duration - 0.1));
    v.src.start(when, off);
    v.startCtx = when; v.offset = off;
    previewVoice = v; previewDur = buf.duration;
    v.src.onended = () => { if (previewVoice === v) { previewVoice = null; player.set(s => ({ ...s, playing: false })); } };
    player.set(s => ({ ...s, loading: false, playing: true }));
  } catch (e: any) {
    player.set(s => ({ ...s, loading: false, playing: false, error: e?.message || String(e) }));
  }
}

export function previewPosition(): { pos: number; dur: number } {
  if (!previewVoice || !ctx) return { pos: pausedAt ?? 0, dur: previewDur };
  return { pos: Math.min(previewDur, previewVoice.offset + Math.max(0, ctx.currentTime - previewVoice.startCtx) * previewVoice.rate), dur: previewDur };
}

let pausedAt: number | null = null;
export async function togglePlay(id?: TrackId) {
  const s = player.get();
  if (id && (s.trackId !== id || s.mode === 'idle' || (s.mode === 'chain' && !s.plan))) return playPreview(id);
  if (s.mode === 'apple') { if (s.playing) { await amPause(); player.set(x => ({ ...x, playing: false })); } else { await amResume(); player.set(x => ({ ...x, playing: true })); } return; }
  if (s.mode === 'chain') {
    if (!ctx) return;
    const ended = !s.plan || ctx.currentTime >= s.plan.end - 0.05 || !voices.length;
    if (ended && !s.playing && s.chainItems) { if (ctx.state === 'suspended') await ctx.resume(); return playChain(s.chainItems, s.chainKind ?? 'set', { setId: s.chainSetId, all: s.chainAll ?? undefined }); }
    if (s.playing) { await ctx.suspend(); player.set(x => ({ ...x, playing: false })); }
    else { await ctx.resume(); player.set(x => ({ ...x, playing: true })); }
    return;
  }
  if (s.mode === 'idle' && s.trackId) return playPreview(s.trackId);
  if (s.mode === 'preview' && s.trackId) {
    if (s.playing) { pausedAt = previewPosition().pos; killVoices(); previewVoice = null; player.set(x => ({ ...x, playing: false })); }
    else { const at = pausedAt ?? 0; pausedAt = null; await playPreview(s.trackId, at >= previewDur - 0.2 ? 0 : at); }
  }
}

export function seekPreview(pos: number) {
  const s = player.get();
  if (s.mode === 'apple') { amSeek(pos); return; }
  if (s.mode === 'preview' && s.trackId) { if (s.playing) playPreview(s.trackId, pos); else pausedAt = pos; }
}

export function setVolume(v: number) {
  player.set(s => ({ ...s, volume: v }));
  if (ctx) master.gain.setTargetAtTime(v, ctx.currentTime, 0.02);
  amSetVolume(v);
}

/* ---------------- full length (Apple Music) ---------------- */
let fullToken = 0;
export async function playFull(id: TrackId, at = 0) {
  const t = app.get().tracks[id];
  if (!t?.appleId) return;
  const my = ++fullToken;
  killVoices();
  if (ctx && ctx.state === 'suspended') await ctx.resume();
  player.set(s => ({ ...s, mode: 'apple', trackId: id, loading: true, playing: false, plan: null, chainItems: null, error: undefined }));
  try {
    await amPlay(t.appleId, at);
    if (my !== fullToken || player.get().mode !== 'apple') { await amStop(); return; }
    amSetVolume(player.get().volume);
    player.set(s => ({ ...s, loading: false, playing: true }));
  } catch (e: any) {
    player.set(s => ({ ...s, mode: 'idle', loading: false, playing: false, error: e?.message || 'Apple Music could not play this song' }));
  }
}
amStore.subscribe(() => {
  const s = player.get();
  if (s.mode === 'apple') { const p = amStore.get().playing; if (p !== s.playing && !s.loading) player.set(x => ({ ...x, playing: p })); }
});

/* ---------------- chains: auditions and set megamixes ---------------- */
const firstGrid = (t: Track) => t.analysis?.downbeatOffset ?? t.analysis?.beatOffset ?? 0;

export function buildPlan(items: ChainItem[], tracks: Track[], bufs: AudioBuffer[], kind: 'audition' | 'set', t0: number): Plan {
  const n = items.length;
  const P: PlanTrack[] = [];
  const T: PlanTransition[] = [];
  let prevPlayBpm: number | null = null;
  let prevGrid = false;
  for (let i = 0; i < n; i++) {
    const t = tracks[i], buf = bufs[i];
    const bpm = trackBpm(t);
    const grid = !!t.analysis && !!bpm;
    let rate = 1, synced = false;
    if (i > 0 && prevPlayBpm && bpm && grid && prevGrid) {
      const rel = tempoRelation(prevPlayBpm, bpm)!;
      const r = 1 / rel.ratio;
      if (Math.abs(r - 1) <= 0.08) { rate = r; synced = true; }
    }
    const playBpm = (bpm ?? 120) * rate;
    const bar = (4 * 60) / playBpm;
    const start = i === 0 ? t0 : T[i - 1].tb;
    // the blend-in is counted in this song's own bars so its next phrase lands on its grid
    const inDur = i === 0 ? 0 : Math.ceil((T[i - 1].te - T[i - 1].tb) / bar - 1e-3) * bar;
    const last = i === n - 1;
    let solo = 4;
    const tech: Technique | 'mashup' = items[i].mashup ? 'mashup' : (items[i].technique ?? 'blend');
    let outBars = last ? 2 : kind === 'audition' ? Math.min(items[i].bars ?? 8, 16) : Math.min(items[i].bars ?? 4, 8);
    if (kind === 'set' && !last && outBars > 4) solo = 2;
    if (!last && (tech === 'cut' || tech === 'drop' || tech === 'spinback')) outBars = kind === 'audition' ? 2 : 1;
    if (!last && tech === 'echo') outBars = 2;
    // fit inside the clip: shrink solo, then the blend, then start earlier on the grid
    let offset = Math.max(0, grid ? firstGrid(t) : 0);
    const need = () => (inDur + (solo + outBars) * bar) * rate;
    while (offset + need() > buf.duration - 0.05 && solo > 1) solo--;
    while (offset + need() > buf.duration - 0.05 && outBars > 2) outBars = Math.max(2, Math.floor(outBars / 2));
    if (offset + need() > buf.duration - 0.05) {
      const barBuf = bpm ? (4 * 60) / bpm : 2;
      while (offset - barBuf >= 0 && offset + need() > buf.duration - 0.05) offset -= barBuf;
      if (offset + need() > buf.duration - 0.05) offset = Math.max(0, buf.duration - 0.05 - need());
    }
    const tb = start + inDur + solo * bar;
    const te = tb + outBars * bar;
    P.push({ trackId: t.id, start, end: te, offset, rate, synced, semis: 12 * Math.log2(rate), gain: gainFor(t), bpm, index: items[i].index });
    if (!last) T.push({ from: i, to: i + 1, tb, te, technique: tech, synced: false, bars: outBars, linkId: items[i].linkId });
    if (i > 0) T[i - 1].synced = synced;
    prevPlayBpm = bpm ? playBpm : null;
    prevGrid = grid;
  }
  return { t0, end: P[n - 1].end, tracks: P, transitions: T, kind };
}

function equalPower(up: boolean, steps = 32) {
  const a = new Float32Array(steps);
  for (let i = 0; i < steps; i++) { const x = i / (steps - 1); a[i] = up ? Math.sin(x * Math.PI / 2) : Math.cos(x * Math.PI / 2); }
  return a;
}

function schedule(plan: Plan, bufs: AudioBuffer[]) {
  const c = ensureCtx();
  const vs: Voice[] = plan.tracks.map((pt, i) => {
    const v = makeVoice(bufs[i], pt.trackId, pt.gain, pt.rate);
    v.fader.gain.setValueAtTime(i === 0 ? 1 : 0, 0);
    v.src.start(pt.start, pt.offset);
    v.src.stop(pt.end + 0.05);
    v.startCtx = pt.start; v.offset = pt.offset;
    return v;
  });
  plan.transitions.forEach(tr => {
    const a = vs[tr.from], b = vs[tr.to];
    const pa = plan.tracks[tr.from];
    const beat = 60 / ((pa.bpm ?? 120) * pa.rate);
    const { tb, te } = tr;
    const mid = (tb + te) / 2;
    const dur = te - tb;
    switch (tr.technique) {
      case 'cut':
      case 'drop': {
        const at = tr.technique === 'drop' ? tb - beat : tb;
        a.fader.gain.setValueAtTime(1, at - 0.01); a.fader.gain.linearRampToValueAtTime(0, at + 0.008);
        b.fader.gain.setValueAtTime(0, tb - 0.005); b.fader.gain.linearRampToValueAtTime(1, tb + 0.006);
        break;
      }
      case 'spinback': {
        a.src.playbackRate.setValueAtTime(pa.rate, tb - beat);
        a.src.playbackRate.exponentialRampToValueAtTime(0.03, tb);
        a.fader.gain.setValueAtTime(1, tb - 0.02); a.fader.gain.linearRampToValueAtTime(0, tb);
        b.fader.gain.setValueAtTime(0, tb - 0.005); b.fader.gain.linearRampToValueAtTime(1, tb + 0.006);
        break;
      }
      case 'echo': {
        const e = getEcho();
        e.delay.delayTime.setValueAtTime(Math.min(3.9, beat * 0.75), tb - beat * 2);
        a.send.gain.setValueAtTime(0, tb - beat * 1.02); a.send.gain.linearRampToValueAtTime(1, tb - beat);
        e.fb.gain.setValueAtTime(0.58, tb - beat); e.fb.gain.setValueAtTime(0.58, tb + beat * 2); e.fb.gain.linearRampToValueAtTime(0, te + beat * 4);
        a.fader.gain.setValueAtTime(1, tb - 0.015); a.fader.gain.linearRampToValueAtTime(0, tb + 0.005);
        a.send.gain.setValueAtTime(1, tb + 0.005); a.send.gain.linearRampToValueAtTime(0, tb + 0.03);
        b.fader.gain.setValueAtTime(0, tb - 0.005); b.fader.gain.linearRampToValueAtTime(1, tb + 0.006);
        break;
      }
      case 'filter': {
        a.hp.frequency.setValueAtTime(10, tb); a.hp.frequency.exponentialRampToValueAtTime(1800, te);
        a.fader.gain.setValueAtTime(1, mid); a.fader.gain.setValueCurveAtTime(equalPower(false), mid, te - mid);
        b.lp.frequency.setValueAtTime(320, tb); b.lp.frequency.exponentialRampToValueAtTime(22000, mid);
        b.fader.gain.setValueAtTime(0, tb); b.fader.gain.linearRampToValueAtTime(1, tb + beat * 2);
        break;
      }
      case 'loop': {
        // repeat A's last bar from tb while B comes in
        const bufA = bufs[tr.from];
        const posAtTb = pa.offset + (tb - pa.start) * pa.rate;
        const barBuf = beat * 4 * pa.rate;
        const ls = c.createBufferSource();
        ls.buffer = bufA; ls.playbackRate.value = pa.rate; ls.loop = true;
        ls.loopStart = Math.max(0, posAtTb - barBuf); ls.loopEnd = Math.max(ls.loopStart + 0.1, posAtTb);
        ls.connect(a.trim);
        a.src.stop(tb);
        ls.start(tb, ls.loopStart);
        ls.stop(te + 0.05);
        a.loopSrc = ls;
        a.fader.gain.setValueAtTime(1, mid); a.fader.gain.setValueCurveAtTime(equalPower(false), mid, te - mid);
        b.fader.gain.setValueAtTime(0, tb); b.fader.gain.setValueCurveAtTime(equalPower(true), tb, mid - tb);
        break;
      }
      case 'mashup': {
        b.fader.gain.setValueAtTime(0, tb); b.fader.gain.linearRampToValueAtTime(DB(-1.5), tb + beat * 2);
        a.fader.gain.setValueAtTime(1, te - beat * 4); a.fader.gain.linearRampToValueAtTime(0, te);
        b.fader.gain.setValueAtTime(DB(-1.5), te - beat * 4); b.fader.gain.linearRampToValueAtTime(1, te);
        break;
      }
      case 'acapella': {
        b.fader.gain.setValueAtTime(0, tb); b.fader.gain.setValueCurveAtTime(equalPower(true), tb, dur / 2);
        a.fader.gain.setValueAtTime(1, te - beat * 2); a.fader.gain.linearRampToValueAtTime(0, te);
        break;
      }
      default: { // blend with a bass swap at the midpoint
        b.low.gain.setValueAtTime(-26, 0);
        b.fader.gain.setValueAtTime(0, tb); b.fader.gain.setValueCurveAtTime(equalPower(true), tb, mid - tb);
        const sw = Math.min(beat, dur / 8);
        a.low.gain.setValueAtTime(0, mid - sw / 2); a.low.gain.linearRampToValueAtTime(-26, mid + sw / 2);
        b.low.gain.setValueAtTime(-26, mid - sw / 2); b.low.gain.linearRampToValueAtTime(0, mid + sw / 2);
        a.fader.gain.setValueAtTime(1, mid); a.fader.gain.setValueCurveAtTime(equalPower(false), mid, te - mid);
      }
    }
  });
  // fade out the last song
  const last = vs[vs.length - 1], lp = plan.tracks[plan.tracks.length - 1];
  const lastBar = (4 * 60) / ((lp.bpm ?? 120) * lp.rate);
  last.fader.gain.setValueAtTime(last.fader.gain.value || 1, Math.max(lp.start + 0.01, lp.end - lastBar * 2));
  last.fader.gain.linearRampToValueAtTime(0, lp.end);
  last.src.onended = () => { if (voices.includes(last)) { killVoices(); player.set(s => ({ ...s, playing: false })); } };
  return vs;
}

const MIX_MAX = 12;
export async function playChain(itemsIn: ChainItem[], kind: 'audition' | 'set', opts: { setId?: string; all?: ChainItem[] } = {}) {
  const c = ensureCtx();
  if (c.state === 'suspended') await c.resume();
  if (player.get().mode === 'apple') await amStop();
  killVoices();
  previewVoice = null;
  const all = opts.all ?? itemsIn;
  const st0 = app.get();
  const withPreview = itemsIn.filter(i => st0.tracks[i.trackId]?.previewUrl);
  // decoded previews are about 10 MB each; mix a window of the set at a time
  const items = kind === 'set' && withPreview.length > MIX_MAX ? withPreview.slice(0, MIX_MAX) : itemsIn;
  if (kind === 'set' && withPreview.length > MIX_MAX) toast(`Mixing ${MIX_MAX} songs at a time; skip ahead for the rest`);
  player.set(s => ({ ...s, mode: 'chain', trackId: items[0]?.trackId ?? null, loading: true, playing: false, plan: null, chainItems: itemsIn, chainAll: all, chainKind: kind, chainSetId: opts.setId, error: undefined }));
  const st = app.get();
  const usable = items.filter(i => st.tracks[i.trackId]?.previewUrl);
  const bufs = await Promise.all(usable.map(i => loadBuffer(st.tracks[i.trackId]!).catch(() => null)));
  const ok = usable.map((it, i) => ({ it, buf: bufs[i] })).filter(x => x.buf) as { it: ChainItem; buf: AudioBuffer }[];
  if (player.get().chainItems !== itemsIn) return;
  if (ok.length < (kind === 'audition' ? 2 : 1)) {
    player.set(s => ({ ...s, mode: 'idle', loading: false, error: 'No previews to play for these songs' }));
    return;
  }
  const t0 = c.currentTime + 0.12;
  const plan = buildPlan(ok.map(x => x.it), ok.map(x => app.get().tracks[x.it.trackId]!), ok.map(x => x.buf), kind, t0);
  schedule(plan, ok.map(x => x.buf));
  player.set(s => ({ ...s, loading: false, playing: true, plan }));
}

export function auditionPair(from: TrackId, to: TrackId, opts: { technique?: Technique; bars?: number; linkId?: string; mashup?: boolean } = {}) {
  return playChain([{ trackId: from, technique: opts.technique, bars: opts.bars, linkId: opts.linkId, mashup: opts.mashup }, { trackId: to }], 'audition');
}

/** Index of the song carrying the mix at time t (switches at each transition's midpoint). */
export function chainIndexAt(plan: Plan, t: number): number {
  let idx = 0;
  for (const tr of plan.transitions) if (t >= (tr.tb + tr.te) / 2) idx = tr.to;
  return idx;
}

/** 0 = all A, 1 = all B, for drawing the crossfader during a transition. */
export function chainFaderAt(plan: Plan, t: number): { tr: PlanTransition | null; x: number } {
  for (const tr of plan.transitions) {
    if (t >= tr.tb && t <= tr.te) return { tr, x: (t - tr.tb) / Math.max(0.01, tr.te - tr.tb) };
  }
  return { tr: null, x: 0 };
}

if (typeof window !== 'undefined') {
  const unlock = () => { unlockAudio(); window.removeEventListener('pointerdown', unlock); window.removeEventListener('keydown', unlock); };
  window.addEventListener('pointerdown', unlock);
  window.addEventListener('keydown', unlock);
}

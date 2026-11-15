import { useEffect, useRef } from 'react';
import type { Waveform as WF } from '../lib/audio/types.ts';
import { useWaveform } from '../lib/audio/analysis.ts';

/** Three-band colored waveform (lows warm, mids pale, highs cyan), rekordbox style. */
export function Waveform({ trackId, height = 56, progress, onSeek, markers, className, mirror = true, dim }: {
  trackId?: string; height?: number; progress?: () => number | null; onSeek?: (frac: number) => void;
  markers?: { at: number; color: string }[]; className?: string; mirror?: boolean; dim?: boolean;
}) {
  const wf = useWaveform(trackId);
  const ref = useRef<HTMLCanvasElement>(null);
  const wrap = useRef<HTMLDivElement>(null);

  useEffect(() => {
    const cv = ref.current, el = wrap.current;
    if (!cv || !el) return;
    let raf = 0, w = 0;
    const dpr = Math.min(2, devicePixelRatio || 1);
    const draw = () => {
      const width = el.clientWidth;
      if (width !== w) { w = width; cv.width = Math.max(1, width * dpr); cv.height = height * dpr; cv.style.width = width + 'px'; cv.style.height = height + 'px'; }
      const g = cv.getContext('2d')!;
      g.setTransform(dpr, 0, 0, dpr, 0, 0);
      g.clearRect(0, 0, width, height);
      const p = progress?.() ?? null;
      if (wf) paint(g, wf, width, height, p, mirror, !!dim);
      else paintEmpty(g, width, height);
      if (markers) for (const m of markers) { g.fillStyle = m.color; g.fillRect(Math.round(m.at * width) - 1, 0, 2, height); }
      if (p != null) { g.fillStyle = 'rgba(255,255,255,0.95)'; g.fillRect(Math.round(p * width), 0, 1.5, height); }
    };
    const loop = () => { draw(); raf = progress ? requestAnimationFrame(loop) : 0; };
    loop();
    const ro = new ResizeObserver(() => { if (!progress) draw(); });
    ro.observe(el);
    return () => { cancelAnimationFrame(raf); ro.disconnect(); };
  }, [wf, height, progress, markers, mirror, dim]);

  return (
    <div ref={wrap} className={`wave ${onSeek ? 'is-seekable' : ''} ${className ?? ''}`} style={{ height }}
      onPointerDown={onSeek ? e => { const r = e.currentTarget.getBoundingClientRect(); onSeek(Math.min(1, Math.max(0, (e.clientX - r.left) / r.width))); } : undefined}>
      <canvas ref={ref} />
    </div>
  );
}

function paint(g: CanvasRenderingContext2D, wf: WF, width: number, height: number, p: number | null, mirror: boolean, dim: boolean) {
  const n = wf.peak.length;
  const bar = 2, gap = 1;
  const cols = Math.floor(width / (bar + gap));
  const mid = mirror ? height / 2 : height;
  for (let c = 0; c < cols; c++) {
    const i0 = Math.floor((c / cols) * n), i1 = Math.max(i0 + 1, Math.floor(((c + 1) / cols) * n));
    let pk = 0, lo = 0, mi = 0, hi = 0;
    for (let i = i0; i < i1; i++) { pk = Math.max(pk, wf.peak[i]); lo += wf.low[i]; mi += wf.mid[i]; hi += wf.high[i]; }
    const k = i1 - i0; lo /= k; mi /= k; hi /= k;
    const sum = lo + mi + hi + 1e-6;
    // warm lows, pale mids, cyan highs
    const r = (255 * lo + 235 * mi + 70 * hi) / sum;
    const gg = (120 * lo + 230 * mi + 215 * hi) / sum;
    const b = (60 * lo + 240 * mi + 255 * hi) / sum;
    const x = c * (bar + gap);
    const played = p != null && x / width <= p;
    const a = dim ? 0.35 : p == null ? 0.92 : played ? 1 : 0.42;
    g.fillStyle = `rgba(${r | 0},${gg | 0},${b | 0},${a})`;
    const h = Math.max(1, Math.pow(pk, 0.8) * (mirror ? mid - 1 : height - 1));
    if (mirror) { g.fillRect(x, mid - h, bar, h); g.globalAlpha = 0.45; g.fillRect(x, mid, bar, h * 0.7); g.globalAlpha = 1; }
    else g.fillRect(x, height - h, bar, h);
  }
}

function paintEmpty(g: CanvasRenderingContext2D, width: number, height: number) {
  g.fillStyle = 'rgba(255,255,255,0.08)';
  for (let x = 0; x < width; x += 3) {
    const h = 2 + (Math.sin(x * 0.07) * 0.5 + 0.5) * (Math.sin(x * 0.013) * 0.5 + 0.5) * height * 0.3;
    g.fillRect(x, height / 2 - h / 2, 2, h);
  }
}

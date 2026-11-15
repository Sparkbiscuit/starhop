import { memo, useState, type CSSProperties } from 'react';
import { Flame } from 'lucide-react';
import type { MusicalKey } from '../lib/audio/types.ts';
import type { Track } from '../lib/model.ts';
import { trackBpm, trackKey, trackEnergy } from '../lib/model.ts';
import { formatKey, keyColor, keyRelation, tempoRelation, musicalLong, toCamelot, camelotString } from '../lib/camelot.ts';
import { artworkUrl } from '../lib/util.ts';
import { useApp } from '../lib/state.ts';
import { analysisStore } from '../lib/audio/analysis.ts';

const hash = (s: string) => { let h = 0; for (let i = 0; i < s.length; i++) h = (h * 31 + s.charCodeAt(i)) | 0; return Math.abs(h); };

export const Artwork = memo(function Artwork({ track, size, className, style }: { track?: Pick<Track, 'artwork' | 'title' | 'artist'> | null; size: number; className?: string; style?: CSSProperties }) {
  const [failed, setFailed] = useState(false);
  const url = artworkUrl(track?.artwork, size);
  const h = hash((track?.title ?? '') + (track?.artist ?? '')) % 360;
  return (
    <span className={`art ${className ?? ''}`} style={{ width: size, height: size, '--h': h, ...style } as CSSProperties}>
      {url && !failed
        ? <img src={url} alt="" loading="lazy" decoding="async" draggable={false} crossOrigin="anonymous" onError={() => setFailed(true)} />
        : <span className="art-fallback" style={{ fontSize: Math.max(10, size * 0.32) }}>{(track?.title ?? '?').replace(/[^\p{L}\p{N}]/gu, '').slice(0, 1).toUpperCase()}</span>}
    </span>
  );
});

export function KeyBadge({ k, size = 'md', pending, title }: { k?: MusicalKey | null; size?: 'sm' | 'md' | 'lg'; pending?: boolean; title?: string }) {
  const notation = useApp(s => s.settings.notation);
  if (!k) return <span className={`key key-${size} key-none${pending ? ' is-pending' : ''}`} title={pending ? 'Analyzing' : 'Key unknown'}>{pending ? '' : '—'}</span>;
  return (
    <span className={`key key-${size}`} style={{ '--k': keyColor(k) } as CSSProperties} title={title ?? `${musicalLong(k)} · ${camelotString(toCamelot(k))}`}>
      {formatKey(k, notation)}
    </span>
  );
}

export function Bpm({ bpm, className, unit }: { bpm?: number | null; className?: string; unit?: boolean }) {
  if (!bpm) return <span className={`bpm is-none ${className ?? ''}`}>—</span>;
  const s = Math.abs(bpm - Math.round(bpm)) < 0.05 ? String(Math.round(bpm)) : bpm.toFixed(1);
  return <span className={`bpm ${className ?? ''}`}>{s}{unit && <small> BPM</small>}</span>;
}

export function Energy({ value, compact }: { value?: number | null; compact?: boolean }) {
  const v = value ? Math.round(value) : 0;
  return (
    <span className={`energy${compact ? ' is-compact' : ''}`} title={value ? `Energy ${v} of 10` : 'Energy unknown'}>
      {Array.from({ length: 10 }, (_, i) => <i key={i} className={i < v ? 'on' : ''} style={{ '--i': i } as CSSProperties} />)}
    </span>
  );
}

export function Flames({ value, onChange, size = 15, readOnly }: { value: number; onChange?: (v: number) => void; size?: number; readOnly?: boolean }) {
  const [hover, setHover] = useState<number | null>(null);
  const shown = hover ?? value;
  if (readOnly) {
    if (!value) return null;
    return <span className="flames is-ro" title={`${value} of 5`}>{Array.from({ length: value }, (_, i) => <Flame key={i} size={size} />)}</span>;
  }
  return (
    <span className="flames" onMouseLeave={() => setHover(null)} role="radiogroup" aria-label="Rating">
      {Array.from({ length: 5 }, (_, i) => (
        <button key={i} type="button" className={i < shown ? 'on' : ''} aria-label={`${i + 1} of 5`} onMouseEnter={() => setHover(i + 1)} onClick={() => onChange?.(value === i + 1 ? 0 : i + 1)}>
          <Flame size={size} />
        </button>
      ))}
    </span>
  );
}

export function RelationChips({ a, b, compact, neutral }: { a?: Track; b?: Track; compact?: boolean; neutral?: boolean }) {
  const kr = keyRelation(trackKey(a), trackKey(b));
  const tr = tempoRelation(trackBpm(a), trackBpm(b));
  // a transition already proven on the decks isn't graded by the wheel
  const tone = (s: number) => (neutral ? 'neutral' : s >= 0.85 ? 'good' : s >= 0.5 ? 'ok' : 'bad');
  return (
    <span className={`rel${compact ? ' is-compact' : ''}`}>
      {kr.kind !== 'unknown' && <span className={`rel-chip tone-${tone(kr.score)}`} title={kr.detail}>{kr.label}</span>}
      {tr && <span className={`rel-chip tone-${tone(tr.score)}`} title={`Tempo ${tr.label}`}>{tr.label}</span>}
    </span>
  );
}

export function TrackMeta({ t, keySize = 'sm' }: { t: Track; keySize?: 'sm' | 'md' | 'lg' }) {
  const pending = analysisStore.use(s => s.running.includes(t.id) || s.queue.includes(t.id));
  return (
    <span className="tmeta">
      <KeyBadge k={trackKey(t)} size={keySize} pending={pending && !trackKey(t)} />
      <Bpm bpm={trackBpm(t)} />
    </span>
  );
}

export const energyOf = trackEnergy;

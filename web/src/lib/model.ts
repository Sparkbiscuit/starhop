import type { Analysis, MusicalKey } from './audio/types.ts';
import type { KeyNotation } from './camelot.ts';

export type TrackId = string;
export type AnalysisSummary = Omit<Analysis, 'waveform'>;

export interface TrackOrigin {
  kind: 'notes' | 'apple-playlist' | 'apple-library' | 'search' | 'rekordbox' | 'manual' | 'share' | 'backup';
  label?: string;
  raw?: string;
  /** 'check' = matched by search with some doubt; the inspector offers the alternatives. */
  confidence?: 'exact' | 'check';
  alternatives?: Candidate[];
}

export interface Track {
  id: TrackId;
  appleId?: string;
  title: string;
  artist: string;
  album?: string;
  artwork?: string; // template with {w} and {h}
  durationMs?: number;
  previewUrl?: string;
  url?: string;
  isrc?: string;
  genre?: string;
  releaseDate?: string;
  explicit?: boolean;
  analysis?: AnalysisSummary;
  analysisError?: string;
  override?: { bpm?: number; key?: MusicalKey; energy?: number };
  /** From an import that carried its own BPM and key (rekordbox). */
  imported?: { bpm?: number; key?: MusicalKey };
  rating?: number;
  tags: string[];
  notes?: string;
  cues?: { mixIn?: number; mixOut?: number };
  origin?: TrackOrigin;
  addedAt: number;
  updatedAt: number;
}

export type LinkKind = 'transition' | 'mashup';
export type Technique = 'blend' | 'cut' | 'echo' | 'filter' | 'loop' | 'drop' | 'acapella' | 'spinback';
export type LinkStatus = 'idea' | 'tested' | 'played';

export interface Link {
  id: string;
  from: TrackId;
  to: TrackId;
  kind: LinkKind;
  rating: number; // 0..5
  technique?: Technique;
  bars?: number;
  outAt?: number; // seconds into "from"
  inAt?: number; // seconds into "to"
  notes?: string;
  status: LinkStatus;
  highlighted?: boolean;
  createdAt: number;
  updatedAt: number;
}

export interface SetItem { id: string; trackId: TrackId; note?: string }
export interface DJSet {
  id: string;
  name: string;
  items: SetItem[];
  notes?: string;
  date?: string;
  targetMinutes?: number;
  createdAt: number;
  updatedAt: number;
}

export interface Idea { id: string; text: string; kind: 'artist' | 'note' | 'unresolved'; createdAt: number; source?: string }

export interface Settings {
  notation: KeyNotation;
  bpmMin: number;
  bpmMax: number;
  autoAnalyze: boolean;
  autoGain: boolean;
  developerToken?: string;
  storefront: string;
  lastFocus?: TrackId;
}

export interface Candidate {
  appleId: string;
  title: string;
  artist: string;
  album?: string;
  artwork?: string;
  durationMs?: number;
  previewUrl?: string;
  url?: string;
  isrc?: string;
  genre?: string;
  releaseDate?: string;
  explicit?: boolean;
}

export const TECHNIQUES: { id: Technique; label: string }[] = [
  { id: 'blend', label: 'Blend' },
  { id: 'cut', label: 'Cut' },
  { id: 'echo', label: 'Echo out' },
  { id: 'filter', label: 'Filter' },
  { id: 'loop', label: 'Loop' },
  { id: 'drop', label: 'Drop swap' },
  { id: 'acapella', label: 'Acapella' },
  { id: 'spinback', label: 'Spinback' },
];

export const STATUS_LABEL: Record<LinkStatus, string> = { idea: 'Idea', tested: 'Tested', played: 'Played out' };

export function trackBpm(t: Track | undefined): number | undefined {
  return t?.override?.bpm ?? t?.imported?.bpm ?? t?.analysis?.bpm;
}
export function trackKey(t: Track | undefined): MusicalKey | undefined {
  return t?.override?.key ?? t?.imported?.key ?? t?.analysis?.key;
}
export function trackEnergy(t: Track | undefined): number | undefined {
  return t?.override?.energy ?? t?.analysis?.energy;
}
export function candidateToTrack(c: Candidate, origin?: TrackOrigin): Track {
  const now = Date.now();
  return {
    id: 'am:' + c.appleId, appleId: c.appleId, title: c.title, artist: c.artist, album: c.album, artwork: c.artwork,
    durationMs: c.durationMs, previewUrl: c.previewUrl, url: c.url, isrc: c.isrc, genre: c.genre, releaseDate: c.releaseDate,
    explicit: c.explicit, tags: [], origin, addedAt: now, updatedAt: now,
  };
}

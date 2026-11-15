import { useEffect, useMemo, useState } from 'react';
import { app, useApp } from './state.ts';
import { buildGraph, type Graph } from './graph.ts';
import type { Link, Track, TrackId } from './model.ts';

let gCache: { links: Record<string, Link>; g: Graph } | null = null;
export function graphOf(links: Record<string, Link>): Graph {
  if (gCache && gCache.links === links) return gCache.g;
  const g = buildGraph(Object.values(links));
  gCache = { links, g };
  return g;
}
export function useGraph(): Graph {
  const links = useApp(s => s.links, Object.is);
  return useMemo(() => graphOf(links), [links]);
}
export const getGraph = () => graphOf(app.get().links);

export function useTrack(id: TrackId | null | undefined): Track | undefined {
  return useApp(s => (id ? s.tracks[id] : undefined), Object.is);
}
export function useTracks(): Record<TrackId, Track> {
  return useApp(s => s.tracks, Object.is);
}

export function useMedia(q: string) {
  const [m, setM] = useState(() => typeof matchMedia !== 'undefined' && matchMedia(q).matches);
  useEffect(() => {
    const mq = matchMedia(q);
    const h = () => setM(mq.matches);
    mq.addEventListener('change', h);
    return () => mq.removeEventListener('change', h);
  }, [q]);
  return m;
}

export function useDebounced<T>(v: T, ms: number): T {
  const [d, setD] = useState(v);
  useEffect(() => { const t = setTimeout(() => setD(v), ms); return () => clearTimeout(t); }, [v, ms]);
  return d;
}

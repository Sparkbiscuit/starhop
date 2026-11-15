import { useCallback, useRef, useSyncExternalStore } from 'react';
import { shallowEqual } from './util.ts';

export interface Store<T> {
  get(): T;
  set(next: T | ((s: T) => T)): void;
  subscribe(fn: () => void): () => void;
  use<R>(sel: (s: T) => R, eq?: (a: R, b: R) => boolean): R;
}

export function createStore<T>(initial: T): Store<T> {
  let state = initial;
  const listeners = new Set<() => void>();
  const get = () => state;
  const set = (next: T | ((s: T) => T)) => {
    const v = typeof next === 'function' ? (next as (s: T) => T)(state) : next;
    if (Object.is(v, state)) return;
    state = v;
    listeners.forEach(l => l());
  };
  const subscribe = (fn: () => void) => { listeners.add(fn); return () => { listeners.delete(fn); }; };
  function use<R>(sel: (s: T) => R, eq: (a: R, b: R) => boolean = shallowEqual): R {
    // Selectors are usually inline closures, so the cache is keyed on both the state and the selector;
    // eq keeps the returned value referentially stable when nothing it reads has changed.
    const cache = useRef<{ s: T; sel: (s: T) => R; r: R } | null>(null);
    const getSnap = useCallback(() => {
      const s = state;
      const c = cache.current;
      if (c && c.s === s && c.sel === sel) return c.r;
      const r = sel(s);
      if (c && eq(c.r, r)) { cache.current = { s, sel, r: c.r }; return c.r; }
      cache.current = { s, sel, r };
      return r;
    }, [sel, eq]);
    return useSyncExternalStore(subscribe, getSnap, getSnap);
  }
  return { get, set, subscribe, use };
}

import type { Candidate } from './model.ts';
import { itunesSearch, itunesLookup } from './itunes.ts';
import { amStore, catalogSearch, catalogSongs } from './musickit.ts';

/** Song search through Apple Music when connected, the public iTunes API otherwise. */
export async function searchSongs(term: string, limit = 25): Promise<Candidate[]> {
  const st = amStore.get().status;
  if (st === 'ready' || st === 'authorized') {
    try { return (await catalogSearch(term, 'songs', limit)).songs; } catch { /* fall back */ }
  }
  return itunesSearch(term, limit, amStore.get().storefront);
}

export async function lookupSongs(ids: string[]): Promise<Candidate[]> {
  const st = amStore.get().status;
  if (st === 'ready' || st === 'authorized') {
    try { return await catalogSongs(ids); } catch { /* fall back */ }
  }
  return itunesLookup(ids, amStore.get().storefront);
}

export const usingAppleMusic = () => { const st = amStore.get().status; return st === 'ready' || st === 'authorized'; };

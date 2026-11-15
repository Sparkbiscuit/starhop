import { describe, it, expect, beforeEach } from 'vitest';
import { app, emptyState, addCustomTrack, addLink, deleteLink, deleteTracks, undo, createSet, removeFromSet, updateLink, replaceTrack } from './state.ts';

beforeEach(() => { app.set(emptyState()); while (undo()); });

describe('undo', () => {
  it('restores a deleted link without losing work done afterwards', () => {
    const a = addCustomTrack({ title: 'A', artist: '' }), b = addCustomTrack({ title: 'B', artist: '' });
    const l = addLink(a, b, { rating: 4 });
    deleteLink(l);
    const c = addCustomTrack({ title: 'C', artist: '' });
    undo();
    expect(app.get().links[l]?.rating).toBe(4);
    expect(app.get().tracks[c]).toBeTruthy();
  });
  it('puts deleted songs back with their links and set slots', () => {
    const a = addCustomTrack({ title: 'A', artist: '' }), b = addCustomTrack({ title: 'B', artist: '' }), c = addCustomTrack({ title: 'C', artist: '' });
    addLink(a, b); addLink(b, c);
    const set = createSet('S', [a, b, c]);
    deleteTracks([b]);
    expect(app.get().sets[set].items.map(i => i.trackId)).toEqual([a, c]);
    const d = addCustomTrack({ title: 'D', artist: '' });
    undo();
    expect(app.get().sets[set].items.map(i => i.trackId)).toEqual([a, b, c]);
    expect(Object.keys(app.get().links).length).toBe(2);
    expect(app.get().tracks[d]).toBeTruthy();
  });
  it('restores a removed set slot in place', () => {
    const a = addCustomTrack({ title: 'A', artist: '' }), b = addCustomTrack({ title: 'B', artist: '' });
    const set = createSet('S', [a, b]);
    removeFromSet(set, app.get().sets[set].items[0].id);
    undo();
    expect(app.get().sets[set].items.map(i => i.trackId)).toEqual([a, b]);
  });
});

describe('importing again', () => {
  it('fills gaps but never overwrites what was set in the app', () => {
    const a = addCustomTrack({ title: 'A', artist: '' }), b = addCustomTrack({ title: 'B', artist: '' });
    const l = addLink(a, b, { rating: 3, status: 'tested', notes: 'In G♭' });
    updateLink(l, { rating: 5, status: 'played', notes: 'Loop the intro' });
    addLink(a, b, { rating: 3, status: 'tested', notes: 'In G♭' });
    const x = app.get().links[l];
    expect([x.rating, x.status, x.notes]).toEqual([5, 'played', 'Loop the intro']);
  });
});

describe('changing a match', () => {
  it('keeps links and set slots, and undo swaps back', () => {
    const a = addCustomTrack({ title: '3am', artist: '' }), b = addCustomTrack({ title: 'Messy', artist: '' });
    const l = addLink(a, b);
    const set = createSet('S', [a, b]);
    const n = replaceTrack(a, { appleId: '1819048276', title: '3am', artist: 'Łaszewo' });
    expect(app.get().links[l].from).toBe(n);
    expect(app.get().sets[set].items[0].trackId).toBe(n);
    undo();
    expect(app.get().links[l].from).toBe(a);
    expect(app.get().tracks[n]).toBeUndefined();
  });
});

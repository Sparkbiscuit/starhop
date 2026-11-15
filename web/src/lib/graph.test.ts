import { describe, it, expect } from 'vitest';
import { buildGraph, buildTree, hopsTo, bestPaths, longestChain, components } from './graph.ts';
import type { Link } from './model.ts';

let n = 0;
const L = (from: string, to: string, rating = 3, kind: Link['kind'] = 'transition'): Link => ({ id: 'L' + n++, from, to, kind, rating, status: 'tested', createdAt: n, updatedAt: n });
const links = [L('a', 'b', 5), L('b', 'c'), L('c', 'd'), L('a', 'x', 1), L('x', 'd'), L('d', 'e'), L('b', 'd', 0), L('m', 'n', 2, 'mashup'), L('e', 'a')];
const g = buildGraph(links);

describe('graph', () => {
  it('builds a look-ahead tree without cycles and counts hidden branches', () => {
    const t = buildTree(g, 'a', 'out', 2, [2, 1]);
    expect(t.children.map(c => c.trackId)).toEqual(['b', 'x']);
    expect(t.children[0].children.map(c => c.trackId)).toEqual(['c']);
    expect(t.children[0].hidden).toBe(1);
    const deep = buildTree(g, 'a', 'out', 6, [9]);
    const ids: string[] = [];
    const walk = (x: typeof deep, path: string[]) => { expect(path).not.toContain(x.trackId); x.children.forEach(c => walk(c, [...path, x.trackId])); ids.push(x.trackId); };
    walk(deep, []);
  });
  it('look-back follows links into a song', () => {
    const t = buildTree(g, 'd', 'in', 1, [9]);
    expect(t.children.map(c => c.trackId).sort()).toEqual(['b', 'c', 'x']);
  });
  it('treats mashups as both directions', () => {
    expect(g.out.get('n')![0].to).toBe('m');
  });
  it('counts hops to a target', () => {
    const h = hopsTo(g, 'd');
    expect(h.get('a')).toBe(2);
    expect(h.get('b')).toBe(1);
    expect(h.has('m')).toBe(false);
  });
  it('finds several best paths, preferring better transitions', () => {
    const ps = bestPaths(g, 'a', 'e', 4);
    expect(ps.length).toBe(3);
    expect(ps.map(p => p.nodes.join(''))).toContain('abcde');
    expect(ps[0].nodes.length).toBe(4);
    for (const p of ps) expect(new Set(p.nodes).size).toBe(p.nodes.length);
  });
  it('finds a long chain', () => {
    expect(longestChain(g, 'a').nodes.join('')).toBe('abcde');
  });
  it('splits components', () => {
    expect(components(g).map(c => c.length)).toEqual([6, 2]);
  });
});

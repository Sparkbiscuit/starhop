import type { Link, TrackId } from './model.ts';

export interface Edge { link: Link; from: TrackId; to: TrackId; reversed: boolean }
export interface Graph { out: Map<TrackId, Edge[]>; inn: Map<TrackId, Edge[]>; nodes: Set<TrackId> }

const edgeCost = (e: Edge) => 1 + (5 - (e.link.rating || 0)) * 0.08 + (e.link.status === 'idea' ? 0.05 : 0);

export function buildGraph(links: Iterable<Link>): Graph {
  const out = new Map<TrackId, Edge[]>();
  const inn = new Map<TrackId, Edge[]>();
  const nodes = new Set<TrackId>();
  const push = (m: Map<TrackId, Edge[]>, k: TrackId, e: Edge) => { const a = m.get(k); if (a) a.push(e); else m.set(k, [e]); };
  for (const link of links) {
    if (link.from === link.to) continue;
    nodes.add(link.from); nodes.add(link.to);
    const e: Edge = { link, from: link.from, to: link.to, reversed: false };
    push(out, link.from, e); push(inn, link.to, e);
    if (link.kind === 'mashup') {
      const r: Edge = { link, from: link.to, to: link.from, reversed: true };
      push(out, link.to, r); push(inn, link.from, r);
    }
  }
  const order = (a: Edge, b: Edge) => (b.link.rating - a.link.rating) || (Number(!!b.link.highlighted) - Number(!!a.link.highlighted)) || (a.link.createdAt - b.link.createdAt);
  out.forEach(v => v.sort(order));
  inn.forEach(v => v.sort(order));
  return { out, inn, nodes };
}

export interface TreeNode { key: string; trackId: TrackId; edge?: Edge; depth: number; children: TreeNode[]; hidden: number; hiddenIds: TrackId[] }

/**
 * Every simple path out of (or into) root, depth-limited. Each tree node is one place a song can sit in a path,
 * so a song can appear more than once. limits[d] caps how many children are shown at depth d; the rest are counted in hidden.
 */
export function buildTree(g: Graph, root: TrackId, dir: 'out' | 'in', depth: number, limits: number[], expanded: Set<string> = new Set()): TreeNode {
  const rec = (id: TrackId, edge: Edge | undefined, d: number, path: Set<TrackId>, key: string): TreeNode => {
    const node: TreeNode = { key, trackId: id, edge, depth: d, children: [], hidden: 0, hiddenIds: [] };
    if (d >= depth) {
      const more = (dir === 'out' ? g.out : g.inn).get(id)?.filter(e => !path.has(dirTarget(e, dir)) && (dir === 'out' || e.link.kind !== 'mashup')) ?? [];
      node.hidden = more.length;
      node.hiddenIds = more.map(e => dirTarget(e, dir));
      return node;
    }
    // a mashup is drawn once, on the way out
    const edges = ((dir === 'out' ? g.out : g.inn).get(id) ?? []).filter(e => !path.has(dirTarget(e, dir)) && (dir === 'out' || e.link.kind !== 'mashup'));
    const cap = expanded.has(key) ? Infinity : (limits[d] ?? limits[limits.length - 1] ?? 6);
    edges.forEach((e, i) => {
      const t = dirTarget(e, dir);
      if (i < cap) {
        const next = new Set(path); next.add(t);
        node.children.push(rec(t, e, d + 1, next, key + '/' + e.link.id + (e.reversed ? 'r' : '')));
      } else { node.hidden++; node.hiddenIds.push(t); }
    });
    return node;
  };
  return rec(root, undefined, 0, new Set([root]), dir);
}

const dirTarget = (e: Edge, dir: 'out' | 'in') => (dir === 'out' ? e.to : e.from);

/** Hops from every song that can reach target, following saved transitions forward. */
export function hopsTo(g: Graph, target: TrackId): Map<TrackId, number> {
  const dist = new Map<TrackId, number>([[target, 0]]);
  const q = [target];
  while (q.length) {
    const id = q.shift()!;
    for (const e of g.inn.get(id) ?? []) {
      if (!dist.has(e.from)) { dist.set(e.from, dist.get(id)! + 1); q.push(e.from); }
    }
  }
  return dist;
}

export interface Path { nodes: TrackId[]; edges: Edge[]; cost: number }

function dijkstra(g: Graph, from: TrackId, to: TrackId, bannedEdges: Set<string>, bannedNodes: Set<TrackId>): Path | null {
  const dist = new Map<TrackId, number>([[from, 0]]);
  const prev = new Map<TrackId, Edge>();
  const done = new Set<TrackId>();
  const open: TrackId[] = [from];
  while (open.length) {
    let bi = 0;
    for (let i = 1; i < open.length; i++) if (dist.get(open[i])! < dist.get(open[bi])!) bi = i;
    const u = open.splice(bi, 1)[0];
    if (done.has(u)) continue;
    done.add(u);
    if (u === to) break;
    for (const e of g.out.get(u) ?? []) {
      if (bannedNodes.has(e.to) || bannedEdges.has(e.from + '>' + e.to)) continue;
      const nd = dist.get(u)! + edgeCost(e);
      if (nd < (dist.get(e.to) ?? Infinity)) { dist.set(e.to, nd); prev.set(e.to, e); open.push(e.to); }
    }
  }
  if (!dist.has(to) || from === to) return null;
  const edges: Edge[] = [];
  let cur = to;
  while (cur !== from) { const e = prev.get(cur)!; edges.unshift(e); cur = e.from; }
  return { nodes: [from, ...edges.map(e => e.to)], edges, cost: dist.get(to)! };
}

/** Yen's k shortest simple paths. Cost prefers fewer hops, then higher-rated, tested transitions. */
export function bestPaths(g: Graph, from: TrackId, to: TrackId, k = 5): Path[] {
  const first = dijkstra(g, from, to, new Set(), new Set());
  if (!first) return [];
  const A: Path[] = [first];
  const B: Path[] = [];
  const sig = (p: Path) => p.nodes.join('>');
  for (let ki = 1; ki < k; ki++) {
    const last = A[ki - 1];
    for (let i = 0; i < last.nodes.length - 1; i++) {
      const spur = last.nodes[i];
      const rootNodes = last.nodes.slice(0, i + 1);
      const rootEdges = last.edges.slice(0, i);
      const bannedEdges = new Set<string>();
      for (const p of A) {
        if (p.nodes.length > i && p.nodes.slice(0, i + 1).join('>') === rootNodes.join('>')) bannedEdges.add(p.nodes[i] + '>' + p.nodes[i + 1]);
      }
      const bannedNodes = new Set(rootNodes.slice(0, -1));
      const spurPath = dijkstra(g, spur, to, bannedEdges, bannedNodes);
      if (!spurPath) continue;
      const total: Path = {
        nodes: [...rootNodes.slice(0, -1), ...spurPath.nodes],
        edges: [...rootEdges, ...spurPath.edges],
        cost: rootEdges.reduce((s, e) => s + edgeCost(e), 0) + spurPath.cost,
      };
      if (!A.some(p => sig(p) === sig(total)) && !B.some(p => sig(p) === sig(total))) B.push(total);
    }
    if (!B.length) break;
    B.sort((a, b) => a.cost - b.cost);
    A.push(B.shift()!);
  }
  return A;
}

/** The longest chain of saved transitions from start (ties go to higher ratings). Bounded search. */
export function longestChain(g: Graph, start: TrackId, budgetMs = 40, avoid: Set<TrackId> = new Set()): Path {
  const t0 = performance.now();
  let best: Path = { nodes: [start], edges: [], cost: 0 };
  let bestScore = 0;
  const path: TrackId[] = [start];
  const edges: Edge[] = [];
  const seen = new Set<TrackId>([start, ...avoid]);
  let score = 0;
  const dfs = (u: TrackId) => {
    if (performance.now() - t0 > budgetMs) return;
    const s = edges.length * 10 + score;
    if (s > bestScore) { bestScore = s; best = { nodes: [...path], edges: [...edges], cost: -s }; }
    for (const e of g.out.get(u) ?? []) {
      if (seen.has(e.to)) continue;
      seen.add(e.to); path.push(e.to); edges.push(e); score += e.link.rating;
      dfs(e.to);
      seen.delete(e.to); path.pop(); edges.pop(); score -= e.link.rating;
    }
  };
  dfs(start);
  return best;
}

/** Weakly connected groups of linked songs, biggest first. */
export function components(g: Graph): TrackId[][] {
  const seen = new Set<TrackId>();
  const out: TrackId[][] = [];
  for (const n of g.nodes) {
    if (seen.has(n)) continue;
    const comp: TrackId[] = [];
    const q = [n];
    seen.add(n);
    while (q.length) {
      const u = q.pop()!;
      comp.push(u);
      for (const e of [...(g.out.get(u) ?? []), ...(g.inn.get(u) ?? [])]) {
        for (const v of [e.from, e.to]) if (!seen.has(v)) { seen.add(v); q.push(v); }
      }
    }
    out.push(comp);
  }
  return out.sort((a, b) => b.length - a.length);
}

export function degree(g: Graph, id: TrackId) {
  return { out: g.out.get(id)?.length ?? 0, in: g.inn.get(id)?.length ?? 0 };
}

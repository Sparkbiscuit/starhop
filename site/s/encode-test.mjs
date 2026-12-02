// A test encoder for share links (docs/design/share-links.md, The link). It builds v1 payloads from the demo library,
// whose songs and artists are made up, and prints test URLs for the shared page with their lengths. Not used by the
// page itself.
//
//   node site/s/encode-test.mjs [--demo "Tools/storeshots/demo/Starhop Demo.segue.json"] [--base <page URL>] [--no-r]
//
// The demo file is made by Tools/storeshots/demo/make_demo.py. The base defaults to the live page,
// https://christoforakis.com/starhop/s; pass a local one (http://127.0.0.1:8000/starhop/s) to try them here.
// --no-r leaves "r" out, as an older link would, so the page's 0.5625 fallback can be tried.
//
// The format: "v1." then the JSON, deflated (raw DEFLATE, no zlib header) and base64url without padding.
//   { "k": "set" | "path", "n": name, "r": the map band's height over its width (3 decimals),
//     "s": [{ "t", "a", "k" (Camelot), "b" (BPM), "am" (Apple Music ID), "p": [x, y] }],
//     "l": [[from, to, technique | null]], "m": how many more past 100 }
// Never in it: notes, ratings, play counts, dates, file names, anything about the sender.
import fs from 'node:fs';
import path from 'node:path';
import zlib from 'node:zlib';
import { fileURLToPath } from 'node:url';

const here = path.dirname(fileURLToPath(import.meta.url));
const args = process.argv.slice(2);
const option = (name, fallback) => (args.includes(name) ? args[args.indexOf(name) + 1] : fallback);
const demoPath = option('--demo', path.resolve(here, '../../Tools/storeshots/demo/Starhop Demo.segue.json'));
const base = option('--base', 'https://christoforakis.com/starhop/s');
const withRatio = !args.includes('--no-r');

// Pitch class (C = 0) to Camelot, minor (A) and major (B).
const MINOR = { 8: 1, 3: 2, 10: 3, 5: 4, 0: 5, 7: 6, 2: 7, 9: 8, 4: 9, 11: 10, 6: 11, 1: 12 };
const MAJOR = { 11: 1, 6: 2, 1: 3, 8: 4, 3: 5, 10: 6, 5: 7, 0: 8, 7: 9, 2: 10, 9: 11, 4: 12 };
const camelot = (key) => key && (key.mode === 'minor' ? `${MINOR[key.tonic]}A` : `${MAJOR[key.tonic]}B`);

export function encode(payload) {
  const json = Buffer.from(JSON.stringify(payload), 'utf8');
  const packed = zlib.deflateRawSync(json, { level: 9 });
  return 'v1.' + packed.toString('base64url');
}

export function decode(fragment) {
  if (!fragment.startsWith('v1.')) throw new Error('not v1');
  return JSON.parse(zlib.inflateRawSync(Buffer.from(fragment.slice(3), 'base64url')).toString('utf8'));
}

// The places, as the card frames them (share-card.md, The map band): the stars from the demo library's own layout
// (site/starmap.json, the same map the store art shows), framed uniformly into a 360 pt band with 30 pt at the
// sides and 24 pt top and bottom, zoomed in no further than 1.2 times the map's usual zoom, then 0 to 1 across and
// down the band. The band is shorter for a set's twelve rows than for a five-song path's.
function places(ids, bandHeight) {
  const map = JSON.parse(fs.readFileSync(path.resolve(here, '../starmap.json'), 'utf8'));
  const byID = new Map(map.stars.map((star) => [star.id, star]));
  const unit = 360 / map.aspect; // points per layout unit at the usual zoom: the whole library 360 pt wide
  const points = ids.map((id) => {
    const star = byID.get(id);
    if (!star) throw new Error(`no place for ${id}`);
    return { x: star.position.x * map.aspect * unit, y: star.position.y * unit };
  });
  const xs = points.map((p) => p.x), ys = points.map((p) => p.y);
  const [minX, maxX, minY, maxY] = [Math.min(...xs), Math.max(...xs), Math.min(...ys), Math.max(...ys)];
  const fit = Math.min(300 / Math.max(maxX - minX, 1e-6), (bandHeight - 48) / Math.max(maxY - minY, 1e-6));
  const zoom = Math.min(fit, 1.2);
  const cx = (minX + maxX) / 2, cy = (minY + maxY) / 2;
  const round = (n) => Math.round(n * 1000) / 1000;
  return points.map((p) => [round(0.5 + ((p.x - cx) * zoom) / 360), round(0.5 + ((p.y - cy) * zoom) / bandHeight)]);
}

function build(kind, name, ids, library, bandHeight) {
  const tracks = new Map(library.tracks.map((track) => [track.id, track]));
  const p = places(ids, bandHeight);
  const songs = ids.map((id, i) => {
    const track = tracks.get(id);
    const song = { t: track.title, a: track.artist };
    const key = camelot(track.analysis?.key);
    if (key) song.k = key;
    if (track.analysis?.bpm) song.b = Math.round(track.analysis.bpm * 10) / 10;
    if (track.appleMusicId) song.am = track.appleMusicId;
    song.p = p[i];
    return song;
  });
  const technique = (from, to) => library.links.find((link) =>
    (link.from === from && link.to === to) || (link.from === to && link.to === from))?.technique ?? null;
  const links = ids.slice(1).map((id, i) => [i, i + 1, technique(ids[i], id)]);
  const payload = { k: kind, n: name };
  if (withRatio) payload.r = Math.round((bandHeight / 360) * 1000) / 1000;
  return Object.assign(payload, { s: songs, l: links });
}

if (process.argv[1] && path.resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  if (!fs.existsSync(demoPath)) {
    console.error(`No demo library at ${demoPath}. Make it with Tools/storeshots/demo/make_demo.py, or pass --demo.`);
    process.exit(1);
  }
  const library = JSON.parse(fs.readFileSync(demoPath, 'utf8'));
  const route = ['demo:velvet-static', 'demo:last-tram-home', 'demo:low-orbit', 'demo:glasshouse', 'demo:tidewater'];
  const kiln = library.sets.find((set) => set.name === 'Friday at Kiln');
  const tests = {
    path: build('path', 'Velvet Static to Tidewater', route, library, 206),
    set: build('set', kiln.name, kiln.items.map((item) => item.trackId), library, 167),
  };
  const results = [];
  for (const [name, payload] of Object.entries(tests)) {
    const fragment = encode(payload);
    if (JSON.stringify(decode(fragment)) !== JSON.stringify(payload)) throw new Error(`${name} didn't round-trip`);
    results.push({ name, songs: payload.s.length, url: `${base}#${fragment}` });
  }
  // A broken link: the set's, cut short, as a messaging app might truncate it.
  const whole = results[1].url;
  results.push({ name: 'broken', songs: 0, url: whole.slice(0, whole.length - 40) });
  for (const { name, songs, url } of results) {
    const fragment = url.slice(url.indexOf('#') + 1);
    console.log(`${name} (${songs} songs): URL ${url.length} characters, fragment ${fragment.length}`);
    console.log(url);
  }
}

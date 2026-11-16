// Seed enrichment (M0 step 5, internal builds only): runs the web analyzer on every song's 30-second
// preview in Node and writes the estimates into track.analysis, the way the web app stores them.
// usage: node tools/enrich-seed.ts [input.segue.json] [output.segue.json] [--force]
//   defaults: <repo>/DJ notes.segue.json -> <repo>/DJ notes.enriched.segue.json
//   --force   re-analyze songs that already carry an analysis from the current analyzer version
// Needs curl and ffmpeg/ffprobe (FFMPEG / FFPROBE env vars, else /opt/homebrew/bin, else PATH).
// Downloads and decodes like tools/analyzer-eval/fetch.ts, including its retry: a preview URL that fails
// is looked up again by Apple ID through the iTunes lookup API, since preview URLs rotate.
// Each preview lives in a scratch dir under tools/analyzer-eval/cache (gitignored) only while it's decoded;
// the PCM stays in memory and no audio is kept. The input file is never written.
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { fileURLToPath } from 'node:url';
import { analyze, ANALYZER_VERSION, camelot } from '../src/lib/audio/analyze.ts';
import { DEFAULT_SETTINGS, type Bundle } from '../src/lib/state.ts';
import type { AnalysisSummary, Track } from '../src/lib/model.ts';

const here = dirname(fileURLToPath(import.meta.url));
const repo = resolve(here, '..', '..');
const tool = (env: string | undefined, name: string) => env ?? (existsSync('/opt/homebrew/bin/' + name) ? '/opt/homebrew/bin/' + name : name);
const ffmpeg = tool(process.env.FFMPEG, 'ffmpeg');
const ffprobe = tool(process.env.FFPROBE, 'ffprobe');
const SAMPLE_RATE = 44100; // what the web app's decode context resamples to (buffers.ts)

const args = process.argv.slice(2);
const force = args.includes('--force');
const paths = args.filter((a) => !a.startsWith('--'));
const input = resolve(paths[0] ?? join(repo, 'DJ notes.segue.json'));
const output = resolve(paths[1] ?? join(repo, 'DJ notes.enriched.segue.json'));
if (input === output) throw new Error('refusing to overwrite the input: pick a different output path');

/* ---------- download, with the rotated-URL retry from analyzer-eval/fetch.ts ---------- */

/** HTTP status of a curl download into `out`, or 0 when curl itself failed (network, timeout). */
function download(url: string, out: string): number {
  try {
    const code = execFileSync('curl', ['-sL', '--max-time', '60', '-o', out, '-w', '%{http_code}', url], { encoding: 'utf8' });
    const status = Number(code.trim()) || 0;
    if (status === 200 && (!existsSync(out) || statSync(out).size === 0)) return 0;
    return status;
  } catch {
    return 0;
  }
}

const sleep = (ms: number) => new Promise((r) => setTimeout(r, ms));
let lastLookup = 0;
/** The iTunes API allows about 20 requests a minute, so lookups are spaced. */
async function lookupPreview(appleId: string, country: string): Promise<{ url?: string; error?: string }> {
  const wait = lastLookup + 3200 - Date.now();
  if (wait > 0) await sleep(wait);
  lastLookup = Date.now();
  try {
    const body = execFileSync('curl', ['-sf', '--max-time', '30', 'https://itunes.apple.com/lookup?id=' + encodeURIComponent(appleId) + '&country=' + encodeURIComponent(country)], { encoding: 'utf8' });
    const results: { trackId?: number; previewUrl?: string }[] = JSON.parse(body).results ?? [];
    const hit = results.find((r) => String(r.trackId) === appleId) ?? results[0];
    if (!hit) return { error: 'lookup found no song with this Apple ID' };
    if (!hit.previewUrl) return { error: 'lookup has no preview for this song' };
    return { url: hit.previewUrl };
  } catch (e) {
    return { error: 'lookup failed: ' + firstLine(e) };
  }
}

/* ---------- decode in memory ---------- */

function channelCount(file: string): number {
  try {
    const n = Number(execFileSync(ffprobe, ['-v', 'error', '-select_streams', 'a:0', '-show_entries', 'stream=channels', '-of', 'csv=p=0', file], { encoding: 'utf8' }).trim());
    // decodeAudioData keeps the file's channels and the analyzer takes at most two (analysis.ts)
    return n === 1 ? 1 : 2;
  } catch {
    return 2;
  }
}

function decode(file: string): { channels: Float32Array[]; sampleRate: number } {
  const n = channelCount(file);
  const raw = execFileSync(ffmpeg, ['-v', 'error', '-i', file, '-f', 'f32le', '-ac', String(n), '-ar', String(SAMPLE_RATE), 'pipe:1'], { maxBuffer: 256 * 1024 * 1024 });
  // copy so the Float32Array view is 4-byte aligned whatever offset Node gave the Buffer
  const inter = new Float32Array(raw.buffer.slice(raw.byteOffset, raw.byteOffset + (raw.byteLength - (raw.byteLength % 4))));
  const frames = Math.floor(inter.length / n);
  if (frames < SAMPLE_RATE) throw new Error('decoded clip is shorter than a second (' + frames + ' frames)');
  const channels = Array.from({ length: n }, () => new Float32Array(frames));
  for (let i = 0; i < frames; i++) for (let c = 0; c < n; c++) channels[c][i] = inter[i * n + c];
  return { channels, sampleRate: SAMPLE_RATE };
}

function firstLine(e: unknown): string {
  const err = e as { stderr?: Buffer | string; message?: string };
  const text = (err?.stderr ? String(err.stderr) : '') || err?.message || String(e);
  return text.trim().split('\n')[0].slice(0, 200);
}

/* ---------- run ---------- */

interface Row { title: string; genre: string; bpm: number; key: string; bpmConfidence: number; keyConfidence: number; retried: boolean; ms: number }

async function main() {
  const source = readFileSync(input, 'utf8');
  const bundle = JSON.parse(source) as Bundle;
  if (bundle.app !== 'segue' || bundle.version !== 1 || !Array.isArray(bundle.tracks)) {
    throw new Error('not a version 1 Segue bundle: app ' + String(bundle.app) + ', version ' + String(bundle.version));
  }

  const cache = join(here, 'analyzer-eval', 'cache');
  const scratch = join(cache, 'enrich-scratch-' + process.pid);
  mkdirSync(scratch, { recursive: true });

  const opts = { bpmMin: DEFAULT_SETTINGS.bpmMin, bpmMax: DEFAULT_SETTINGS.bpmMax };
  const results = new Map<string, AnalysisSummary>();
  const rows: Row[] = [];
  const skipped: string[] = [];
  const kept: string[] = [];
  const failed: { title: string; reason: string }[] = [];

  try {
    for (const [i, t] of bundle.tracks.entries()) {
      const label = t.title + ' (' + t.artist + ')';
      process.stderr.write('[' + (i + 1) + '/' + bundle.tracks.length + '] ' + label + '\n');
      if (!t.previewUrl) { skipped.push(label); continue; }
      if (!force && t.analysis?.version === ANALYZER_VERSION) { kept.push(label); continue; }

      const m4a = join(scratch, (t.appleId ?? 'track-' + i).replace(/[^\w.-]/g, '_') + '.m4a');
      try {
        let retried = false;
        let status = download(t.previewUrl, m4a);
        if (status !== 200) {
          const first = status;
          if (!t.appleId) { failed.push({ title: label, reason: 'preview download got HTTP ' + first + ' and the song has no Apple ID to look up' }); continue; }
          const country = t.url?.match(/music\.apple\.com\/([a-z]{2})\//)?.[1] ?? DEFAULT_SETTINGS.storefront;
          const fresh = await lookupPreview(t.appleId, country);
          if (!fresh.url) { failed.push({ title: label, reason: 'preview download got HTTP ' + first + '; ' + fresh.error }); continue; }
          retried = true;
          status = download(fresh.url, m4a);
          if (status !== 200) { failed.push({ title: label, reason: 'preview download got HTTP ' + first + ', and the looked-up URL got HTTP ' + status }); continue; }
        }

        let clip: { channels: Float32Array[]; sampleRate: number };
        try {
          clip = decode(m4a);
        } catch (e) {
          failed.push({ title: label, reason: 'decode failed: ' + firstLine(e) });
          continue;
        }

        const t0 = performance.now();
        const a = analyze(clip, opts);
        const ms = performance.now() - t0;
        // exactly what analysis.ts stores: everything but the waveform
        const { waveform: _waveform, ...summary } = a;
        results.set(t.id, summary);
        rows.push({ title: t.title, genre: t.genre ?? '', bpm: a.bpm, key: camelot(a.key), bpmConfidence: a.bpmConfidence, keyConfidence: a.keyConfidence, retried, ms });
      } catch (e) {
        failed.push({ title: label, reason: 'analysis failed: ' + firstLine(e) });
      } finally {
        rmSync(m4a, { force: true });
      }
    }
  } finally {
    rmSync(scratch, { recursive: true, force: true });
  }

  const tracks: Track[] = bundle.tracks.map((t) => {
    const summary = results.get(t.id);
    return summary ? { ...t, analysis: summary } : t;
  });
  const enriched: Bundle = { ...bundle, tracks };
  // same layout as the seed file (tools/make-seed.mjs): one-space indent, trailing newline
  writeFileSync(output, JSON.stringify(enriched, null, 1) + '\n');

  // check the written file: only track.analysis may differ from the input
  const back = JSON.parse(readFileSync(output, 'utf8')) as Bundle;
  const orig = JSON.parse(source) as Bundle;
  const strip = (t: Track) => { const { analysis: _a, ...rest } = t; return JSON.stringify(rest); };
  const sameRest = JSON.stringify({ ...back, tracks: [] }) === JSON.stringify({ ...orig, tracks: [] });
  const sameTracks = back.tracks.length === orig.tracks.length && back.tracks.every((t, i) => strip(t) === strip(orig.tracks[i]));
  const analysisOk = back.tracks.every((t) => {
    const want = results.get(t.id) ?? orig.tracks.find((o) => o.id === t.id)?.analysis;
    return JSON.stringify(t.analysis) === JSON.stringify(want) && !(t.analysis && 'waveform' in t.analysis);
  });
  if (!sameRest || !sameTracks || !analysisOk) throw new Error('verification failed: the output differs from the input beyond track.analysis');
  if (existsSync(scratch) || readdirSync(cache).some((f) => f.startsWith('enrich-scratch-'))) throw new Error('scratch audio was left behind in ' + cache);

  console.log('title | bpm | camelot key | confidence (bpm / key) | genre');
  for (const r of rows) {
    console.log([r.title, r.bpm.toFixed(1), r.key, r.bpmConfidence.toFixed(2) + ' / ' + r.keyConfidence.toFixed(2), r.genre + (r.retried ? ' [preview URL refreshed by lookup]' : '')].join(' | '));
  }
  console.log('');
  console.log('songs ' + bundle.tracks.length + ', analyzed ' + results.size + ', skipped (no preview) ' + skipped.length +
    ', kept (already analyzed, v' + ANALYZER_VERSION + ') ' + kept.length + ', failed ' + failed.length);
  for (const s of skipped) console.log('skipped: ' + s);
  for (const f of failed) console.log('failed: ' + f.title + ': ' + f.reason);
  const retried = rows.filter((r) => r.retried).length;
  if (retried) console.log(retried + ' preview URL(s) had rotated; the bundle keeps the stored previewUrl, so those songs\' previewUrl is stale');
  console.log('analyzer v' + ANALYZER_VERSION + ', bpm range ' + opts.bpmMin + '-' + opts.bpmMax + ', ' + Math.round(rows.reduce((s, r) => s + r.ms, 0)) + ' ms analyzing');
  console.log('wrote ' + output + ' (verified: only track.analysis differs from the input)');
}

await main();

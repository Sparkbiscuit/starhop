// Downloads and decodes the preview clips listed in ground-truth.json into cache/ (gitignored).
// usage: node tools/analyzer-eval/fetch.ts
// Needs curl and ffmpeg (FFMPEG env var, else /opt/homebrew/bin/ffmpeg, else ffmpeg on PATH).
import { execFileSync } from 'node:child_process';
import { existsSync, mkdirSync, readFileSync } from 'node:fs';
import { dirname, join } from 'node:path';
import { fileURLToPath } from 'node:url';

const here = dirname(fileURLToPath(import.meta.url));
const cache = join(here, 'cache');
mkdirSync(cache, { recursive: true });
const ffmpeg = process.env.FFMPEG ?? (existsSync('/opt/homebrew/bin/ffmpeg') ? '/opt/homebrew/bin/ffmpeg' : 'ffmpeg');
const tracks: { title: string; itunes: { trackId: number; previewUrl: string } }[] =
  JSON.parse(readFileSync(join(here, 'ground-truth.json'), 'utf8')).tracks;

function download(url: string, out: string): boolean {
  try {
    execFileSync('curl', ['-sfL', '--max-time', '60', '-o', out, url]);
    return true;
  } catch {
    return false;
  }
}

let fetched = 0, failed = 0;
for (const t of tracks) {
  const id = t.itunes.trackId;
  const m4a = join(cache, id + '.m4a'), f32 = join(cache, id + '.f32');
  if (existsSync(f32)) continue;
  let ok = download(t.itunes.previewUrl, m4a);
  if (!ok) {
    // preview URLs rotate; ask the lookup API for the current one
    try {
      const res = JSON.parse(execFileSync('curl', ['-sf', '--max-time', '30', 'https://itunes.apple.com/lookup?id=' + id + '&country=us'], { encoding: 'utf8' }));
      const url = res.results?.[0]?.previewUrl;
      if (url) ok = download(url, m4a);
    } catch { /* fall through */ }
  }
  if (!ok) { console.error('download failed: ' + t.title); failed++; continue; }
  try {
    execFileSync(ffmpeg, ['-v', 'error', '-y', '-i', m4a, '-f', 'f32le', '-ac', '2', '-ar', '44100', f32]);
    fetched++;
  } catch (e) {
    console.error('decode failed: ' + t.title + ' ' + String(e));
    failed++;
  }
}
console.log('fetched ' + fetched + ', failed ' + failed + ', total ' + tracks.length);

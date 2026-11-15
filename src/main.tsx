import { createRoot } from 'react-dom/client';
import '@fontsource-variable/geist';
import '@fontsource-variable/geist-mono';
import './styles/app.css';
import { App } from './App.tsx';
import { loadState, app, mergeBundle } from './lib/state.ts';
import { configureMusicKit } from './lib/musickit.ts';

declare global { interface Window { __SEGUE_CONFIG__?: { developerToken?: string } } }

async function boot() {
  const had = await loadState();
  try {
    const r = await fetch(import.meta.env.BASE_URL + 'config.json', { cache: 'no-cache' });
    if (r.ok) window.__SEGUE_CONFIG__ = await r.json();
  } catch { /* offline */ }
  if (import.meta.env.DEV && !had && location.search.includes('seed')) {
    const m = await import('./dev-seed.json');
    mergeBundle(m.default as any);
  }
  const token = app.get().settings.developerToken || window.__SEGUE_CONFIG__?.developerToken;
  if (token) configureMusicKit(token);
  if (import.meta.env.DEV) (window as any).__segue = { app, ui: (await import('./lib/ui.ts')).ui, nav: (await import('./lib/ui.ts')).navigate, select: (await import('./lib/ui.ts')).select, engine: await import('./lib/audio/engine.ts') };
  createRoot(document.getElementById('root')!).render(<App />);
  if (import.meta.env.PROD && 'serviceWorker' in navigator) navigator.serviceWorker.register(import.meta.env.BASE_URL + 'sw.js').catch(() => {});
}
boot();

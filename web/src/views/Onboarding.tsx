import { StickyNote, Music2, Search, FileUp } from 'lucide-react';
import { navigate, ui } from '../lib/ui.ts';
import { Logo } from '../components/Logo.tsx';

export function Onboarding() {
  return (
    <div className="onboard">
      <div className="onboard-hero">
        <Logo size={56} />
        <h1>Segue</h1>
        <p>Save the transitions you know. See every set they make.</p>
      </div>
      <div className="onboard-cards">
        <button onClick={() => navigate({ view: 'import' })}><StickyNote size={20} /><b>Paste your notes</b><span>“San Frandisco &gt; 3am &gt; Messy”</span></button>
        <button onClick={() => ui.set(s => ({ ...s, palette: true }))}><Search size={20} /><b>Search a song</b><span>Apple Music catalog</span></button>
        <button onClick={() => navigate({ view: 'settings' })}><Music2 size={20} /><b>Connect Apple Music</b><span>Playlists and full songs</span></button>
        <button onClick={() => navigate({ view: 'import' })}><FileUp size={20} /><b>Open a backup</b><span>or drop a .segue.json</span></button>
      </div>
    </div>
  );
}

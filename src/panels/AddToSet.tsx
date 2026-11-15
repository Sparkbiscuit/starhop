import { useState } from 'react';
import { ListPlus, Plus } from 'lucide-react';
import { useApp, addToSet, createSet } from '../lib/state.ts';
import { ui, useUI, toast, navigate } from '../lib/ui.ts';
import { Modal, Button } from '../components/ui.tsx';
import { Artwork } from '../components/music.tsx';

export function AddToSetModal() {
  const ids = useUI(s => s.addToSet);
  const sets = useApp(s => s.sets, Object.is);
  const tracks = useApp(s => s.tracks, Object.is);
  const [name, setName] = useState('');
  if (!ids) return null;
  const close = () => ui.set(s => ({ ...s, addToSet: null }));
  const list = Object.values(sets).sort((a, b) => b.updatedAt - a.updatedAt);
  const add = (id: string, label: string) => { addToSet(id, ids); close(); toast(`Added to ${label}`, { label: 'Open', run: () => navigate({ view: 'sets', id }) }); };
  return (
    <Modal open onClose={close} title={ids.length === 1 ? <>Add <b>{tracks[ids[0]]?.title}</b> to a set</> : `Add ${ids.length} songs to a set`} width={440}>
      <form className="newset" onSubmit={e => { e.preventDefault(); const n = name.trim() || 'New set'; const id = createSet(n, ids); close(); toast(`Created ${n}`, { label: 'Open', run: () => navigate({ view: 'sets', id }) }); }}>
        <input value={name} onChange={e => setName(e.target.value)} placeholder="New set name" autoFocus />
        <Button type="submit" variant="primary" icon={<Plus size={15} />}>Create</Button>
      </form>
      <div className="setpick">
        {list.map(st => {
          const firsts = st.items.slice(0, 4).map(i => tracks[i.trackId]);
          return (
            <button key={st.id} className="setpick-row" onClick={() => add(st.id, st.name)}>
              <span className="mosaic sm">{[0, 1, 2, 3].map(i => <Artwork key={i} track={firsts[i]} size={18} />)}</span>
              <span className="setpick-name">{st.name}</span>
              <span className="muted">{st.items.length}</span>
              <ListPlus size={15} />
            </button>
          );
        })}
      </div>
    </Modal>
  );
}

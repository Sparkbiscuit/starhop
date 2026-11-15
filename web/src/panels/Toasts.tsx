import { useUI, dismissToast } from '../lib/ui.ts';
import { X } from 'lucide-react';

export function Toasts() {
  const toasts = useUI(s => s.toasts, Object.is);
  return (
    <div className="toasts" aria-live="polite">
      {toasts.map(t => (
        <div key={t.id} className={`toast tone-${t.tone ?? 'default'}`}>
          <span>{t.text}</span>
          {t.action && <button className="toast-act" onClick={() => { t.action!.run(); dismissToast(t.id); }}>{t.action.label}</button>}
          <button className="toast-x" onClick={() => dismissToast(t.id)} aria-label="Dismiss"><X size={13} /></button>
        </div>
      ))}
    </div>
  );
}

import { useEffect, useLayoutEffect, useRef, useState, type ReactNode, type ButtonHTMLAttributes, type CSSProperties } from 'react';
import { createPortal } from 'react-dom';
import { X } from 'lucide-react';

type BtnProps = ButtonHTMLAttributes<HTMLButtonElement> & { variant?: 'primary' | 'default' | 'ghost' | 'danger' | 'subtle'; size?: 'sm' | 'md' | 'lg'; icon?: ReactNode; active?: boolean };
export function Button({ variant = 'default', size = 'md', icon, active, className, children, ...rest }: BtnProps) {
  return (
    <button type="button" className={`btn btn-${variant} btn-${size}${active ? ' is-active' : ''}${!children ? ' btn-icon' : ''} ${className ?? ''}`} {...rest}>
      {icon}{children != null && children !== false && <span className="btn-label">{children}</span>}
    </button>
  );
}

export function Segmented<T extends string | number>({ value, options, onChange, size = 'md', className }: { value: T; options: { value: T; label: ReactNode; title?: string }[]; onChange: (v: T) => void; size?: 'sm' | 'md'; className?: string }) {
  return (
    <div className={`seg seg-${size} ${className ?? ''}`} role="radiogroup">
      {options.map(o => (
        <button key={String(o.value)} type="button" role="radio" aria-checked={o.value === value} title={o.title} className={o.value === value ? 'is-on' : ''} onClick={() => onChange(o.value)}>{o.label}</button>
      ))}
    </div>
  );
}

export function Modal({ open, onClose, title, children, width = 560, className, footer }: { open: boolean; onClose: () => void; title?: ReactNode; children: ReactNode; width?: number; className?: string; footer?: ReactNode }) {
  useEffect(() => {
    if (!open) return;
    const k = (e: KeyboardEvent) => { if (e.key === 'Escape') { e.stopPropagation(); onClose(); } };
    window.addEventListener('keydown', k, true);
    return () => window.removeEventListener('keydown', k, true);
  }, [open, onClose]);
  if (!open) return null;
  return createPortal(
    <div className="modal-scrim" onMouseDown={e => { if (e.target === e.currentTarget) onClose(); }}>
      <div className={`modal ${className ?? ''}`} style={{ width } as CSSProperties} role="dialog" aria-modal="true">
        {title && <header className="modal-head"><h2>{title}</h2><Button variant="ghost" size="sm" icon={<X size={16} />} onClick={onClose} aria-label="Close" /></header>}
        <div className="modal-body">{children}</div>
        {footer && <footer className="modal-foot">{footer}</footer>}
      </div>
    </div>,
    document.body,
  );
}

export interface MenuItem { label: ReactNode; icon?: ReactNode; onSelect?: () => void; danger?: boolean; disabled?: boolean; hint?: string; divider?: boolean; checked?: boolean }
export function Menu({ trigger, items, align = 'end', width = 220 }: { trigger: (open: () => void, isOpen: boolean) => ReactNode; items: MenuItem[] | (() => MenuItem[]); align?: 'start' | 'end'; width?: number }) {
  const [open, setOpen] = useState(false);
  const anchor = useRef<HTMLSpanElement>(null);
  const [pos, setPos] = useState<{ x: number; y: number; up: boolean }>({ x: 0, y: 0, up: false });
  useLayoutEffect(() => {
    if (!open || !anchor.current) return;
    const r = anchor.current.getBoundingClientRect();
    const up = r.bottom + 320 > innerHeight && r.top > 320;
    setPos({ x: align === 'end' ? Math.max(8, r.right - width) : Math.min(r.left, innerWidth - width - 8), y: up ? innerHeight - r.top + 6 : r.bottom + 6, up });
  }, [open, align, width]);
  useEffect(() => {
    if (!open) return;
    const close = () => setOpen(false);
    const k = (e: KeyboardEvent) => { if (e.key === 'Escape') { e.stopPropagation(); close(); } };
    window.addEventListener('keydown', k, true);
    window.addEventListener('resize', close);
    return () => { window.removeEventListener('keydown', k, true); window.removeEventListener('resize', close); };
  }, [open]);
  const list = open ? (typeof items === 'function' ? items() : items) : [];
  return (
    <span ref={anchor} className="menu-anchor">
      {trigger(() => setOpen(o => !o), open)}
      {open && createPortal(
        <div className="menu-scrim" onMouseDown={() => setOpen(false)}>
          <div className="menu" style={{ left: pos.x, width, ...(pos.up ? { bottom: pos.y } : { top: pos.y }) }} onMouseDown={e => e.stopPropagation()} role="menu">
            {list.map((it, i) => it.divider ? <div key={i} className="menu-div" /> : (
              <button key={i} type="button" role="menuitem" disabled={it.disabled} className={`menu-item${it.danger ? ' is-danger' : ''}`} onClick={() => { setOpen(false); it.onSelect?.(); }}>
                <span className="menu-ic">{it.icon}</span><span className="menu-lb">{it.label}</span>{it.hint && <kbd>{it.hint}</kbd>}{it.checked && <span className="menu-check">✓</span>}
              </button>
            ))}
          </div>
        </div>,
        document.body,
      )}
    </span>
  );
}

export function Field({ label, children, hint }: { label: ReactNode; children: ReactNode; hint?: ReactNode }) {
  return <label className="field"><span className="field-label">{label}</span>{children}{hint && <span className="field-hint">{hint}</span>}</label>;
}

export function Empty({ icon, title, children, actions }: { icon?: ReactNode; title: ReactNode; children?: ReactNode; actions?: ReactNode }) {
  return (
    <div className="empty">
      {icon && <div className="empty-ic">{icon}</div>}
      <h3>{title}</h3>
      {children && <p>{children}</p>}
      {actions && <div className="empty-actions">{actions}</div>}
    </div>
  );
}

export function Kbd({ children }: { children: ReactNode }) { return <kbd className="kbd">{children}</kbd>; }

export function Spinner({ size = 14 }: { size?: number }) {
  return <span className="spinner" style={{ width: size, height: size }} aria-label="Loading" />;
}

/** Text that saves on blur or Enter. */
export function InlineEdit({ value, onSave, className, placeholder, multiline }: { value: string; onSave: (v: string) => void; className?: string; placeholder?: string; multiline?: boolean }) {
  const [v, setV] = useState(value);
  useEffect(() => setV(value), [value]);
  const commit = () => { if (v !== value) onSave(v.trim()); };
  if (multiline) return <textarea className={`inline-edit ${className ?? ''}`} value={v} placeholder={placeholder} rows={3} onChange={e => setV(e.target.value)} onBlur={commit} />;
  return <input className={`inline-edit ${className ?? ''}`} value={v} placeholder={placeholder} onChange={e => setV(e.target.value)} onBlur={commit} onKeyDown={e => { if (e.key === 'Enter') (e.target as HTMLInputElement).blur(); if (e.key === 'Escape') { setV(value); (e.target as HTMLInputElement).blur(); } }} />;
}

import { useEffect } from 'react';
import { AlertTriangle, X } from 'lucide-react';

export function ConfirmDialog({ title, message, confirmLabel = 'Delete', busy = false, onCancel, onConfirm }: {
  title: string; message: string; confirmLabel?: string; busy?: boolean; onCancel: () => void; onConfirm: () => void;
}) {
  useEffect(() => {
    const close = (event: KeyboardEvent) => { if (event.key === 'Escape') onCancel(); };
    window.addEventListener('keydown', close);
    return () => window.removeEventListener('keydown', close);
  }, [onCancel]);
  return <div className="modal-backdrop" role="presentation" onMouseDown={(event) => { if (event.target === event.currentTarget) onCancel(); }}>
    <section className="dialog panel" role="alertdialog" aria-modal="true" aria-labelledby="dialog-title">
      <button className="icon-button dialog-close" aria-label="Close dialog" onClick={onCancel}><X size={18} /></button>
      <span className="dialog-icon"><AlertTriangle size={21} /></span>
      <h2 id="dialog-title">{title}</h2><p>{message}</p>
      <div className="dialog-actions"><button className="button button-secondary" onClick={onCancel}>Cancel</button><button className="button button-danger" onClick={onConfirm} disabled={busy}>{busy ? 'Deleting…' : confirmLabel}</button></div>
    </section>
  </div>;
}

import { createContext, useCallback, useContext, useState, type ReactNode } from 'react';
import { CheckCircle2, CircleAlert, X } from 'lucide-react';

type ToastKind = 'success' | 'error';
interface ToastItem { id: number; message: string; kind: ToastKind }
const ToastContext = createContext<(message: string, kind?: ToastKind) => void>(() => undefined);

export function ToastProvider({ children }: { children: ReactNode }) {
  const [items, setItems] = useState<ToastItem[]>([]);
  const toast = useCallback((message: string, kind: ToastKind = 'success') => {
    const id = Date.now() + Math.random();
    setItems((previous) => [...previous, { id, message, kind }]);
    window.setTimeout(() => setItems((previous) => previous.filter((item) => item.id !== id)), 4500);
  }, []);
  return <ToastContext.Provider value={toast}>
    {children}
    <div className="toast-stack" aria-live="polite">{items.map((item) => <div className={`toast toast-${item.kind}`} key={item.id} role="status">
      {item.kind === 'success' ? <CheckCircle2 size={18} /> : <CircleAlert size={18} />}<span>{item.message}</span>
      <button className="icon-button" aria-label="Dismiss notification" onClick={() => setItems((all) => all.filter((entry) => entry.id !== item.id))}><X size={16} /></button>
    </div>)}</div>
  </ToastContext.Provider>;
}

export const useToast = () => useContext(ToastContext);

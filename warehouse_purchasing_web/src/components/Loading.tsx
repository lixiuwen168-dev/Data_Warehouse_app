export function PageLoading({ label = 'Loading…' }: { label?: string }) {
  return <div className="page-loading" role="status"><span className="spinner" />{label}</div>;
}

export function SkeletonCards({ count = 4 }: { count?: number }) {
  return <div className="kpi-grid">{Array.from({ length: count }, (_, index) => <div className="panel skeleton-card" key={index}><div className="skeleton-line short" /><div className="skeleton-line large" /><div className="skeleton-line" /></div>)}</div>;
}

export function EmptyState({ title, message }: { title: string; message: string }) {
  return <div className="empty-state"><div className="empty-mark">—</div><h3>{title}</h3><p>{message}</p></div>;
}

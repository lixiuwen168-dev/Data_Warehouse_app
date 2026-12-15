import { useMemo, type ReactNode } from 'react';
import { useQuery } from '@tanstack/react-query';
import { AlertTriangle, ArrowUpRight, Boxes, ClipboardList, DollarSign, PackageCheck } from 'lucide-react';
import { Bar, BarChart, CartesianGrid, Cell, ResponsiveContainer, Tooltip, XAxis, YAxis } from 'recharts';
import { listEntity } from '../api/client';
import { usePerm } from '../auth/AuthContext';
import { EmptyState, SkeletonCards } from '../components/Loading';
import { formatCell, type Row } from '../types/api';

async function fetchAll(entity: string) {
  const first = await listEntity(entity, { page: 0, size: 200 });
  const pages = Math.ceil(first.total / 200);
  if (pages <= 1) return first.rows;
  const rest = await Promise.all(Array.from({ length: pages - 1 }, (_, index) => listEntity(entity, { page: index + 1, size: 200 })));
  return [...first.rows, ...rest.flatMap((page) => page.rows)];
}

const statusColors: Record<string, string> = { Draft: '#94a3b8', 'Pending Approval': '#8b83f6', Approved: '#6366f1', Ordered: '#4f46e5', 'Partially Received': '#f5b83d', Received: '#22a67a', Cancelled: '#ef6464', Rejected: '#dd6a6a' };
const countValue = (value: unknown) => Number(value ?? 0) || 0;
const money = (value: number) => new Intl.NumberFormat(undefined, { style: 'currency', currency: 'USD', maximumFractionDigits: 0 }).format(value);

export function DashboardPage() {
  const canOrders = usePerm('purchase_orders', 'r');
  const canItems = usePerm('items', 'r');
  const canSupplierItems = usePerm('supplier_items', 'r');
  const ordersQuery = useQuery({ queryKey: ['dashboard', 'orders'], queryFn: () => fetchAll('purchase_orders'), enabled: canOrders });
  const itemsQuery = useQuery({ queryKey: ['dashboard', 'items'], queryFn: () => fetchAll('items'), enabled: canItems });
  const supplierItemsQuery = useQuery({ queryKey: ['dashboard', 'item-prices'], queryFn: () => fetchAll('supplier_items'), enabled: canSupplierItems && canItems });
  const orders = ordersQuery.data ?? [];
  const items = itemsQuery.data ?? [];

  const summary = useMemo(() => {
    const statusCounts = new Map<string, number>();
    orders.forEach((row) => { const status = String(row.status ?? 'Unknown'); statusCounts.set(status, (statusCounts.get(status) ?? 0) + 1); });
    const terminal = new Set(['Draft', 'Received', 'Cancelled', 'Rejected']);
    const open = orders.filter((row) => !terminal.has(String(row.status))).length;
    const awaiting = orders.filter((row) => row.status === 'Pending Approval').length;
    const itemPrices = new Map<number, number>();
    for (const line of supplierItemsQuery.data ?? []) {
      const itemId = Number(line.item_id); const price = countValue(line.price);
      if (!itemPrices.has(itemId) || price < itemPrices.get(itemId)!) itemPrices.set(itemId, price);
    }
    const stockValue = items.reduce((total, row) => total + countValue(row.stock_qty) * (itemPrices.get(Number(row.item_id)) ?? 0), 0);
    return {
      open, awaiting,
      lowStock: items.filter((row) => countValue(row.stock_qty) <= countValue(row.reorder_level)).length,
      stockValue,
      chart: [...statusCounts.entries()].map(([status, count]) => ({ status, count, fill: statusColors[status] || '#64748b' })),
    };
  }, [orders, items, supplierItemsQuery.data]);

  const capacities: (Row & { pct: number })[] = [...items].filter((row) => countValue(row.capacity) > 0)
    .map((row) => ({ ...row, pct: countValue(row.stock_qty) / countValue(row.capacity) * 100 }))
    .filter((row) => row.pct >= 80)
    .sort((a, b) => b.pct - a.pct).slice(0, 6);
  const isLoading = (canOrders && ordersQuery.isLoading) || (canItems && itemsQuery.isLoading) || (canSupplierItems && canItems && supplierItemsQuery.isLoading);
  const error = ordersQuery.error || itemsQuery.error || supplierItemsQuery.error;

  if (isLoading) return <><PageHeader title="Dashboard" eyebrow="WAREHOUSE OVERVIEW"/><SkeletonCards/></>;
  return <div className="page-stack">
    <PageHeader title="Dashboard" eyebrow="WAREHOUSE OVERVIEW" description="A current view of purchasing activity and warehouse inventory."/>
    {error && <div className="alert alert-error" role="alert"><AlertTriangle size={17}/>{(error as Error).message}</div>}
    <section className="kpi-grid" aria-label="Key performance indicators">
      <KpiCard title="Open orders" value={canOrders ? summary.open.toLocaleString() : '—'} icon={<ClipboardList size={19}/>} tone="indigo" note="Orders in progress"/>
      <KpiCard title="Awaiting approval" value={canOrders ? summary.awaiting.toLocaleString() : '—'} icon={<PackageCheck size={19}/>} tone="amber" note="Pending approval"/>
      <KpiCard title="Low-stock items" value={canItems ? summary.lowStock.toLocaleString() : '—'} icon={<AlertTriangle size={19}/>} tone="rose" note="At or below reorder level"/>
      <KpiCard title="Stock value" value={canItems && canSupplierItems ? money(summary.stockValue) : '—'} icon={<DollarSign size={19}/>} tone="green" note={canSupplierItems ? 'Estimated from supplier prices' : 'Price access unavailable'}/>
    </section>
    <section className="dashboard-grid">
      <article className="panel chart-panel"><div className="panel-heading"><div><h2>Orders by status</h2><p>Distribution across the orders you can read</p></div><span className="panel-icon"><ClipboardList size={17}/></span></div>
        {summary.chart.length ? <div className="chart-wrap"><ResponsiveContainer width="100%" height="100%"><BarChart data={summary.chart} margin={{ top: 10, right: 8, left: -18, bottom: 10 }}><CartesianGrid strokeDasharray="3 3" vertical={false} stroke="var(--line)"/><XAxis dataKey="status" tick={{ fontSize: 10, fill: 'var(--muted)' }} axisLine={false} tickLine={false} interval={0} angle={-12} textAnchor="end" height={58}/><YAxis allowDecimals={false} tick={{ fontSize: 10, fill: 'var(--muted)' }} axisLine={false} tickLine={false}/><Tooltip contentStyle={{ borderRadius: 12, borderColor: 'var(--line)', fontSize: 12 }}/><Bar dataKey="count" name="Orders" radius={[6, 6, 0, 0]}>{summary.chart.map((entry) => <Cell key={entry.status} fill={entry.fill}/>)}</Bar></BarChart></ResponsiveContainer></div> : <EmptyState title="No order data yet" message={canOrders ? 'Orders will appear here when they are created.' : 'You do not have access to purchase orders.'}/>}</article>
      <article className="panel capacity-panel"><div className="panel-heading"><div><h2>Items near capacity</h2><p>Stock at or above 80% of capacity</p></div><span className="panel-icon panel-icon-amber"><Boxes size={17}/></span></div>
        {!canItems ? <EmptyState title="Item access unavailable" message="Your role does not have permission to read items."/> : capacities.length === 0 ? <EmptyState title="Capacity looks good" message="No readable items are near their configured capacity."/> : <div className="capacity-list">{capacities.map((item) => {
          const percent = Math.round(item.pct); const tone = percent >= 100 ? 'capacity-danger' : 'capacity-warning';
          return <div className="capacity-row" key={String(item.item_id)}><div className="capacity-row-top"><span className="capacity-name">{formatCell(item.name)}</span><span className={`capacity-percent ${tone}`}>{percent}%</span></div><div className="capacity-meter"><span className={tone} style={{ width: `${Math.min(percent, 100)}%` }}/></div><div className="capacity-meta"><span>Stock {formatCell(item.stock_qty)}</span><span>Capacity {formatCell(item.capacity)}</span></div></div>;
        })}</div>}
      </article>
    </section>
    <div className="dashboard-footnote"><ArrowUpRight size={14}/> Summary values reflect records visible to your role.</div>
  </div>;
}

function PageHeader({ title, eyebrow, description }: { title: string; eyebrow: string; description?: string }) {
  return <header className="page-header"><div><span className="eyebrow">{eyebrow}</span><h1>{title}</h1>{description && <p>{description}</p>}</div></header>;
}

function KpiCard({ title, value, icon, tone, note }: { title: string; value: string; icon: ReactNode; tone: string; note: string }) {
  return <article className="panel kpi-card"><div className={`kpi-icon tone-${tone}`}>{icon}</div><span className="kpi-title">{title}</span><strong className="kpi-value">{value}</strong><span className="kpi-note">{note}</span></article>;
}

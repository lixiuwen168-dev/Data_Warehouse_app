import { useMemo, useState } from 'react';
import type { ReactNode } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useParams, Link } from 'react-router-dom';
import { ArrowLeft, CalendarDays, CircleCheck, PackageCheck, Plus, Truck } from 'lucide-react';
import { useAuth, usePerm } from '../auth/AuthContext';
import { getLookup, listEntity, saveEntity } from '../api/client';
import type { EntityMeta, Row } from '../types/api';
import { formatCell } from '../types/api';
import { EntityForm } from '../components/EntityForm';
import { EmptyState, PageLoading } from '../components/Loading';
import { useToast } from '../components/Toast';
import { ForbiddenPage } from './ForbiddenPage';

async function getAll(entity: string) {
  const first = await listEntity(entity, { page: 0, size: 200 });
  const remaining = Math.ceil(first.total / 200) - 1;
  if (remaining <= 0) return first.rows;
  const pages = await Promise.all(Array.from({ length: remaining }, (_, index) => listEntity(entity, { page: index + 1, size: 200 })));
  return [...first.rows, ...pages.flatMap((page) => page.rows)];
}

const steps = ['Draft', 'Pending Approval', 'Approved', 'Ordered', 'Partially Received', 'Received'];
const number = (value: unknown) => Number(value ?? 0) || 0;

export function PurchaseOrderPage() {
  const { id = '' } = useParams();
  const { metadata } = useAuth();
  const toast = useToast();
  const queryClient = useQueryClient();
  const canAddLine = usePerm('purchase_order_items', 'c');
  const canReadLines = usePerm('purchase_order_items', 'r');
  const canReceive = usePerm('goods_receipts', 'c');
  const canReadReceipts = usePerm('goods_receipts', 'r');
  const canSuppliers = usePerm('suppliers', 'r');
  const canEmployees = usePerm('employees', 'r');
  const canItems = usePerm('items', 'r');
  const [formType, setFormType] = useState<'purchase_order_items' | 'goods_receipts' | null>(null);
  const ordersQuery = useQuery({ queryKey: ['po-detail', id], queryFn: () => getAll('purchase_orders'), retry: false });
  const linesQuery = useQuery({ queryKey: ['po-lines', id], queryFn: () => getAll('purchase_order_items'), enabled: canReadLines, retry: false });
  const receiptsQuery = useQuery({ queryKey: ['po-receipts', id], queryFn: () => getAll('goods_receipts'), enabled: canReadReceipts, retry: false });
  const supplierQuery = useQuery({ queryKey: ['lookup', 'suppliers'], queryFn: () => getLookup('suppliers'), enabled: canSuppliers, retry: false });
  const employeeQuery = useQuery({ queryKey: ['lookup', 'employees'], queryFn: () => getLookup('employees'), enabled: canEmployees, retry: false });
  const itemQuery = useQuery({ queryKey: ['lookup', 'items'], queryFn: () => getLookup('items'), enabled: canItems, retry: false });

  const order = ordersQuery.data?.find((row) => String(row.po_id) === id);
  const lines = (linesQuery.data ?? []).filter((row) => String(row.po_id) === id);
  const receipts = (receiptsQuery.data ?? []).filter((row) => String(row.po_id) === id).sort((a, b) => String(b.receipt_date).localeCompare(String(a.receipt_date)));
  const received = useMemo(() => receipts.reduce<Record<string, number>>((map, row) => {
    const itemId = String(row.item_id); map[itemId] = (map[itemId] ?? 0) + number(row.received_qty); return map;
  }, {}), [receipts]);
  const mutation = useMutation({ mutationFn: (values: Row) => saveEntity(formType!, values), onSuccess: async () => {
    await Promise.all([
      queryClient.invalidateQueries({ queryKey: ['po-detail', id] }),
      queryClient.invalidateQueries({ queryKey: ['po-lines', id] }),
      queryClient.invalidateQueries({ queryKey: ['po-receipts', id] }),
      queryClient.invalidateQueries({ queryKey: ['dashboard'] }),
    ]);
    toast(formType === 'goods_receipts' ? 'Goods receipt recorded.' : 'Order line added.'); setFormType(null);
  }, onError: (error) => toast((error as Error).message, 'error') });

  const orderMeta = metadata?.entities.find((entity) => entity.name === 'purchase_orders');
  if (!orderMeta) return <ForbiddenPage/>;
  if (ordersQuery.isLoading) return <PageLoading label="Loading purchase order…"/>;
  if (ordersQuery.error) return <div className="page-stack"><div className="alert alert-error" role="alert">{(ordersQuery.error as Error).message}</div><Link className="button button-secondary back-link" to="/purchase_orders"><ArrowLeft size={16}/> Back to orders</Link></div>;
  if (!order) return <div className="page-stack"><EmptyState title="Purchase order not found" message="This order may have been removed or may not be visible to your role."/><Link className="button button-secondary back-link" to="/purchase_orders"><ArrowLeft size={16}/> Back to orders</Link></div>;

  const status = String(order.status ?? 'Draft');
  const statusIndex = steps.indexOf(status);
  const isClosedBranch = status === 'Rejected' || status === 'Cancelled';
  const supplier = supplierQuery.data?.find((entry) => String(entry.id) === String(order.supplier_id))?.label;
  const employee = employeeQuery.data?.find((entry) => String(entry.id) === String(order.employee_id))?.label;
  const totalOrdered = lines.reduce((sum, line) => sum + number(line.quantity), 0);
  const totalReceived = lines.reduce((sum, line) => sum + (received[String(line.item_id)] ?? 0), 0);
  const completion = totalOrdered > 0 ? Math.min(100, totalReceived / totalOrdered * 100) : 0;
  const canAdd = status === 'Draft' && canAddLine;
  const canReceiveNow = ['Ordered', 'Partially Received'].includes(status) && canReceive;
  const formMeta: EntityMeta | undefined = formType ? metadata?.entities.find((entity) => entity.name === formType) : undefined;

  return <div className="page-stack">
    <Link className="back-link" to="/purchase_orders"><ArrowLeft size={16}/> All purchase orders</Link>
    <header className="po-header panel"><div className="po-title"><span className="eyebrow">PURCHASE ORDER</span><h1>{formatCell(order.po_number ?? `PO-${id}`)}</h1><StatusPill value={status}/></div><div className="po-header-actions">{canAdd && <button className="button button-primary" onClick={() => setFormType('purchase_order_items')}><Plus size={16}/> Add line</button>}{canReceiveNow && <button className="button button-secondary" onClick={() => setFormType('goods_receipts')}><PackageCheck size={16}/> Receive goods</button>}</div>
      <div className="po-meta"><Meta label="Supplier" value={supplier || `Supplier #${formatCell(order.supplier_id)}`} icon={<Truck size={15}/>} error={supplierQuery.error}/><Meta label="Employee" value={employee || `Employee #${formatCell(order.employee_id)}`} icon={<CircleCheck size={15}/>} error={employeeQuery.error}/><Meta label="Order date" value={formatCell(order.order_date)} icon={<CalendarDays size={15}/>}/><Meta label="Expected delivery" value={formatCell(order.expected_date)} icon={<CalendarDays size={15}/>}/></div>
    </header>
    <section className="panel stepper-panel"><div className="panel-heading"><div><h2>Order progress</h2><p>{isClosedBranch ? `This order is ${status.toLowerCase()}.` : 'Status of this order from creation to receipt.'}</p></div><span className={`status-pill status-${status.toLowerCase().replaceAll(' ', '-')}`}>{status}</span></div>
      {isClosedBranch ? <div className={`closed-status closed-${status.toLowerCase()}`}>{status}</div> : <div className="status-stepper">{steps.map((step, index) => <div className={`status-step ${index <= statusIndex ? 'step-complete' : ''} ${index === statusIndex ? 'step-current' : ''}`} key={step}><span className="step-node">{index < statusIndex ? <CircleCheck size={15}/> : index + 1}</span><span className="step-label">{step}</span>{index < steps.length - 1 && <span className="step-connector"/>}</div>)}</div>}
    </section>
    <section className="panel po-lines-panel"><div className="panel-heading"><div><h2>Order lines</h2><p>{canReadLines ? `${lines.length} item${lines.length === 1 ? '' : 's'} on this order` : 'Line details are not available for your role.'}</p></div></div>
      {!canReadLines ? <EmptyState title="Line access unavailable" message="Your role cannot read order lines."/> : linesQuery.isLoading ? <PageLoading label="Loading order lines…"/> : linesQuery.error ? <div className="alert alert-error" role="alert">{(linesQuery.error as Error).message}</div> : !lines.length ? <EmptyState title="No order lines" message={status === 'Draft' && canAdd ? 'Add items to this draft order.' : 'There are no items on this order.'}/> : <>
        <div className="table-scroll"><table className="data-table"><thead><tr><th>Item</th><th>Ordered</th><th>Received</th><th>Remaining</th><th>Unit cost</th><th>Line total</th></tr></thead><tbody>{lines.map((line) => {
          const ordered = number(line.quantity); const qtyReceived = received[String(line.item_id)] ?? 0;
          const itemName = line.item_name ?? line.name ?? itemQuery.data?.find((entry) => String(entry.id) === String(line.item_id))?.label ?? `Item #${line.item_id}`;
          return <tr key={String(line.item_id)}><td><strong>{formatCell(itemName)}</strong><small className="table-subtext">Item #{formatCell(line.item_id)}</small></td><td>{ordered}</td><td>{qtyReceived}</td><td>{Math.max(0, ordered - qtyReceived)}</td><td>{line.unit_cost == null ? '—' : `$${number(line.unit_cost).toFixed(2)}`}</td><td>{line.unit_cost == null ? '—' : `$${(ordered * number(line.unit_cost)).toFixed(2)}`}</td></tr>;
        })}</tbody></table></div>
        <div className="po-progress"><div className="po-progress-head"><span>Receiving progress</span><strong>{totalReceived} of {totalOrdered} units · {Math.round(completion)}%</strong></div><div className="progress-track"><span style={{ width: `${completion}%` }}/></div></div>
      </>}
    </section>
    <section className="panel receipts-panel"><div className="panel-heading"><div><h2>Receipts timeline</h2><p>Goods receipt records for this order</p></div></div>
      {!canReadReceipts ? <EmptyState title="Receipt access unavailable" message="Your role cannot read receipt details."/> : receiptsQuery.isLoading ? <PageLoading label="Loading receipts…"/> : receiptsQuery.error ? <div className="alert alert-error" role="alert">{(receiptsQuery.error as Error).message}</div> : !receipts.length ? <EmptyState title="No receipts yet" message="Receipt history will appear when goods are received."/> : <div className="receipt-timeline">{receipts.map((receipt) => {
        const itemName = receipt.item_name ?? itemQuery.data?.find((entry) => String(entry.id) === String(receipt.item_id))?.label ?? `Item #${receipt.item_id}`;
        const receiver = receipt.employee_name ?? employeeQuery.data?.find((entry) => String(entry.id) === String(receipt.employee_id))?.label ?? `Employee #${receipt.employee_id}`;
        return <article className="receipt-event" key={String(receipt.receipt_id)}><span className="receipt-dot"><PackageCheck size={15}/></span><div className="receipt-event-main"><div className="receipt-event-title"><strong>{formatCell(itemName)}</strong><span className="receipt-quantity">+{formatCell(receipt.received_qty)} units</span></div><p>Received by {formatCell(receiver)}</p></div><time>{formatCell(receipt.receipt_date)}</time></article>;
      })}</div>}
    </section>
    {formType && formMeta && <EntityForm key={`${formType}-${id}`} meta={formMeta} initial={{ po_id: Number(id) }} onCancel={() => setFormType(null)} onSave={(values) => mutation.mutate(values)} saving={mutation.isPending}/>}
  </div>;
}

function Meta({ label, value, icon, error }: { label: string; value: string; icon: ReactNode; error?: unknown }) {
  return <div className="po-meta-item"><span className="po-meta-icon">{icon}</span><span><small>{label}</small><strong>{value}</strong>{Boolean(error) && <em>Lookup unavailable</em>}</span></div>;
}

function StatusPill({ value }: { value: string }) {
  return <span className={`status-pill status-${value.toLowerCase().replaceAll(' ', '-')}`}>{value}</span>;
}

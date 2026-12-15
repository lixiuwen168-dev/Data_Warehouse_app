import { useEffect, useMemo, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { ArrowDown, ArrowUp, ChevronLeft, ChevronRight, Download, Eye, Pencil, Plus, Search, Trash2 } from 'lucide-react';
import { useNavigate, useSearchParams } from 'react-router-dom';
import { deleteEntity, exportEntityCsv, listEntity, saveEntity } from '../api/client';
import { useAuth, usePerm } from '../auth/AuthContext';
import { ConfirmDialog } from '../components/ConfirmDialog';
import { EntityForm } from '../components/EntityForm';
import { EmptyState, PageLoading } from '../components/Loading';
import { useToast } from '../components/Toast';
import { ForbiddenPage } from './ForbiddenPage';
import { entityKey, entityLabel, formatCell, type Row } from '../types/api';

const PAGE_SIZES = [10, 25, 50];

export function EntityPage({ entity }: { entity: string }) {
  const { metadata } = useAuth();
  const queryClient = useQueryClient();
  const navigate = useNavigate();
  const [searchParams, setSearchParams] = useSearchParams();
  const toast = useToast();
  const meta = metadata?.entities.find((item) => item.name === entity);
  const canCreate = usePerm(entity, 'c');
  const canUpdate = usePerm(entity, 'u');
  const canDelete = usePerm(entity, 'd');
  const [searchText, setSearchText] = useState('');
  const [search, setSearch] = useState('');
  const [status, setStatus] = useState('');
  const [page, setPage] = useState(0);
  const [size, setSize] = useState(10);
  const [sort, setSort] = useState('');
  const [direction, setDirection] = useState<'asc' | 'desc'>('asc');
  const [editing, setEditing] = useState<Row | null | false>(false);
  const [deleting, setDeleting] = useState<Row | null>(null);
  const [exporting, setExporting] = useState(false);

  useEffect(() => {
    if (searchParams.get('new') === '1' && canCreate) {
      setEditing(null);
      const next = new URLSearchParams(searchParams);
      next.delete('new');
      setSearchParams(next, { replace: true });
    }
  }, [searchParams, setSearchParams, canCreate]);

  useEffect(() => { const timer = window.setTimeout(() => { setSearch(searchText); setPage(0); }, 250); return () => window.clearTimeout(timer); }, [searchText]);
  const statusField = meta?.fields.find((field) => field.c === 'status' && field.kind === 'enum');
  const queryKey = ['entity', entity, { page, size, search, status, sort, direction }];
  const rowsQuery = useQuery({ queryKey, queryFn: () => listEntity(entity, { page, size, search, status, sort, direction }), enabled: Boolean(meta), retry: false });
  const saveMutation = useMutation({ mutationFn: (values: Row) => saveEntity(entity, values, editing ? entityKey(meta!, editing) : undefined), onSuccess: async () => {
    await queryClient.invalidateQueries({ queryKey: ['entity', entity] });
    await queryClient.invalidateQueries({ queryKey: ['dashboard'] });
    toast(`${entityLabel(entity)} ${editing ? 'updated' : 'created'} successfully.`);
    setEditing(false);
  }, onError: (error) => toast((error as Error).message, 'error') });
  const deleteMutation = useMutation({ mutationFn: (row: Row) => deleteEntity(entity, entityKey(meta!, row)), onSuccess: async () => {
    await queryClient.invalidateQueries({ queryKey: ['entity', entity] });
    await queryClient.invalidateQueries({ queryKey: ['dashboard'] });
    toast(`${entityLabel(entity)} deleted successfully.`);
    setDeleting(null);
  }, onError: (error) => toast((error as Error).message, 'error') });

  const columns = useMemo(() => meta?.fields.filter((field) => field.kind !== 'password').slice(0, 7) ?? [], [meta]);
  const result = rowsQuery.data;
  const totalPages = result ? Math.max(1, Math.ceil(result.total / size)) : 1;

  if (!meta) return <ForbiddenPage />;
  if (rowsQuery.isLoading) return <div className="page-stack"><EntityHeader entity={entity}/><PageLoading label={`Loading ${entityLabel(entity).toLowerCase()}…`}/></div>;
  return <div className="page-stack">
    <EntityHeader entity={entity} total={result?.total}/>
    {rowsQuery.error && <div className="alert alert-error" role="alert">{(rowsQuery.error as Error).message}</div>}
    <section className="panel table-panel">
      <div className="table-toolbar"><div className="toolbar-filters"><label className="search-field"><Search size={16}/><input aria-label={`Search ${entityLabel(entity)}`} placeholder={`Search ${entityLabel(entity).toLowerCase()}…`} value={searchText} onChange={(event) => setSearchText(event.target.value)}/></label>
        {statusField?.options && <select aria-label="Filter by status" value={status} onChange={(event) => { setStatus(event.target.value); setPage(0); }}><option value="">All statuses</option>{statusField.options.map((option) => <option key={option}>{option}</option>)}</select>}
      </div><div className="toolbar-actions"><button className="button button-secondary" onClick={async () => { setExporting(true); try { await exportEntityCsv(entity, { search, status }); } catch (error) { toast((error as Error).message, 'error'); } finally { setExporting(false); } }} disabled={exporting}><Download size={15}/><span>{exporting ? 'Exporting…' : 'Export CSV'}</span></button>{canCreate && <button className="button button-primary" onClick={() => setEditing(null)}><Plus size={16}/> Create</button>}</div></div>
      {!result?.rows.length ? <EmptyState title={rowsQuery.error ? 'Could not load records' : search || status ? 'No matching records' : `No ${entityLabel(entity).toLowerCase()} yet`} message={rowsQuery.error ? 'Check your connection and try again.' : 'Records visible to your role will appear here.'}/> : <>
        <div className="table-scroll"><table className="data-table"><thead><tr>{columns.map((field) => <th key={field.c} aria-sort={sort === field.c ? direction === 'asc' ? 'ascending' : 'descending' : 'none'}><button className="sort-button" onClick={() => { if (sort === field.c) setDirection(direction === 'asc' ? 'desc' : 'asc'); else { setSort(field.c); setDirection('asc'); } setPage(0); }}>{field.label}{sort === field.c && (direction === 'asc' ? <ArrowUp size={13}/> : <ArrowDown size={13}/>)}</button></th>)}<th className="actions-heading">Actions</th></tr></thead>
          <tbody>{result.rows.map((row) => <tr key={entityKey(meta, row)} onDoubleClick={() => canUpdate && setEditing(row)}>{columns.map((field) => <td key={field.c}>{field.c === 'status' ? <StatusPill value={formatCell(row[field.c])}/> : entity === 'items' && field.c === 'stock_qty' ? <StockCell row={row}/> : <span className="cell-text">{formatCell(row[field.c])}</span>}</td>)}<td><div className="row-actions">{entity === 'purchase_orders' && <button className="table-action" title="View order" aria-label="View order" onClick={() => navigate(`/purchase_orders/${row.po_id}`)}><Eye size={16}/></button>}{canUpdate && <button className="table-action" title="Edit record" aria-label="Edit record" onClick={() => setEditing(row)}><Pencil size={15}/></button>}{canDelete && <button className="table-action table-action-danger" title="Delete record" aria-label="Delete record" onClick={() => setDeleting(row)}><Trash2 size={15}/></button>}</div></td></tr>)}</tbody>
        </table></div>
        <footer className="table-footer"><span>Showing {result.total === 0 ? 0 : page * size + 1}–{Math.min((page + 1) * size, result.total)} of {result.total}</span><div className="pagination"><label>Rows <select aria-label="Rows per page" value={size} onChange={(event) => { setSize(Number(event.target.value)); setPage(0); }}>{PAGE_SIZES.map((option) => <option key={option}>{option}</option>)}</select></label><button className="page-button" aria-label="Previous page" disabled={page <= 0} onClick={() => setPage((value) => value - 1)}><ChevronLeft size={16}/></button><span>Page {page + 1} of {totalPages}</span><button className="page-button" aria-label="Next page" disabled={page + 1 >= totalPages} onClick={() => setPage((value) => value + 1)}><ChevronRight size={16}/></button></div></footer>
      </>}
    </section>
    {editing !== false && <EntityForm key={`${entity}-${editing ? entityKey(meta, editing) : 'new'}`} meta={meta} row={editing || undefined} onCancel={() => setEditing(false)} onSave={(values) => saveMutation.mutate(values)} saving={saveMutation.isPending}/>}
    {deleting && <ConfirmDialog title={`Delete ${entityLabel(entity).toLowerCase()}?`} message="This action will be checked by the server and cannot be undone from this page." busy={deleteMutation.isPending} onCancel={() => setDeleting(null)} onConfirm={() => deleteMutation.mutate(deleting)}/>}
  </div>;
}

function EntityHeader({ entity, total }: { entity: string; total?: number }) {
  return <header className="page-header"><div><span className="eyebrow">DATA WORKSPACE</span><h1>{entityLabel(entity)}</h1><p>{total === undefined ? 'Browse records available to your account.' : `${total.toLocaleString()} record${total === 1 ? '' : 's'} available to your account.`}</p></div></header>;
}

function StatusPill({ value }: { value: string }) {
  const tone = value.toLowerCase().replaceAll(' ', '-');
  return <span className={`status-pill status-${tone}`}>{value}</span>;
}

function StockCell({ row }: { row: Row }) {
  const stock = Number(row.stock_qty ?? 0) || 0;
  const capacity = Number(row.capacity ?? 0) || 0;
  if (capacity <= 0) return <span className="cell-text">{stock}</span>;
  const percent = stock / capacity * 100;
  const tone = percent >= 100 ? 'capacity-danger' : percent > 80 ? 'capacity-warning' : 'capacity-healthy';
  return <span className="stock-cell"><span className="stock-cell-line"><strong>{stock}</strong><small>/ {capacity}</small></span><span className="capacity-meter"><span className={tone} style={{ width: `${Math.min(100, percent)}%` }}/></span></span>;
}

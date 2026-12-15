import { useEffect, useState } from 'react';
import { useMutation, useQuery, useQueryClient } from '@tanstack/react-query';
import { useAuth } from '../auth/AuthContext';
import { request } from '../api/client';
import { EmptyState, PageLoading } from '../components/Loading';
import { useToast } from '../components/Toast';

type PermissionRow = { entity: string; can_create: boolean; can_read: boolean; can_update: boolean; can_delete: boolean; own_only: boolean };
type Role = { role_id: number; name: string };
const columns: { key: keyof PermissionRow; label: string }[] = [
  { key: 'can_create', label: 'Create' }, { key: 'can_read', label: 'Read' },
  { key: 'can_update', label: 'Update' }, { key: 'can_delete', label: 'Delete' }, { key: 'own_only', label: 'Own only' },
];

export function PermissionsPage() {
  const { metadata } = useAuth();
  const toast = useToast();
  const queryClient = useQueryClient();
  const [roleId, setRoleId] = useState('');
  const rolesQuery = useQuery({ queryKey: ['entity', 'roles', { page: 0, size: 200 }], queryFn: async () => {
    const result = await request<{ rows: Role[] }>('/roles?page=0&size=200'); return result.rows;
  }, enabled: metadata?.perms.roles?.r === true || metadata?.perms.permissions?.r === true, retry: false });
  useEffect(() => { if (!roleId && rolesQuery.data?.length) setRoleId(String(rolesQuery.data[0].role_id)); }, [roleId, rolesQuery.data]);
  const permissionQuery = useQuery({ queryKey: ['role-permissions', roleId], queryFn: () => request<PermissionRow[]>(`/admin/roles/${roleId}/permissions`), enabled: Boolean(roleId), retry: false });
  const [draft, setDraft] = useState<PermissionRow[]>([]);
  useEffect(() => { if (permissionQuery.data) setDraft(permissionQuery.data.map((row) => ({ ...row }))); }, [permissionQuery.data]);
  const save = useMutation({ mutationFn: (rows: PermissionRow[]) => request<void>(`/admin/roles/${roleId}/permissions`, { method: 'PUT', body: JSON.stringify(rows) }), onSuccess: async () => {
    await queryClient.invalidateQueries({ queryKey: ['role-permissions', roleId] });
    await queryClient.invalidateQueries({ queryKey: ['meta'] });
    toast('Role permissions saved.');
  }, onError: (error) => toast((error as Error).message, 'error') });
  const entities = metadata?.entities ?? [];
  const setPermission = (entity: string, key: keyof PermissionRow, value: boolean) => setDraft((rows) => {
    const index = rows.findIndex((row) => row.entity === entity);
    if (index === -1) return [...rows, { entity, can_create: false, can_read: false, can_update: false, can_delete: false, own_only: false, [key]: value }];
    return rows.map((row) => row.entity === entity ? { ...row, [key]: value } : row);
  });
  const hasMatrixAccess = ['users', 'roles', 'permissions'].some((entity) => metadata?.perms[entity]?.r);

  return <div className="page-stack"><header className="page-header"><div><span className="eyebrow">ACCESS MANAGEMENT</span><h1>Permission matrix</h1><p>Review role access by entity. The API validates every permission update.</p></div></header>
    {rolesQuery.isLoading ? <PageLoading label="Loading roles…"/> : rolesQuery.error ? <div className="alert alert-error" role="alert">{(rolesQuery.error as Error).message}</div> : !rolesQuery.data?.length ? <EmptyState title="No readable roles" message="Your role cannot list the available system roles."/> : <section className="panel permissions-panel">
      <div className="permission-toolbar"><div className="form-field"><label htmlFor="permission-role">Role</label><select id="permission-role" value={roleId} onChange={(event) => setRoleId(event.target.value)}>{rolesQuery.data.map((role) => <option key={role.role_id} value={role.role_id}>{role.name}</option>)}</select></div><button className="button button-primary" disabled={!hasMatrixAccess || save.isPending || permissionQuery.isLoading} onClick={() => save.mutate(draft)}>{save.isPending ? 'Saving…' : 'Save permissions'}</button></div>
      {permissionQuery.isLoading ? <PageLoading label="Loading role permissions…"/> : permissionQuery.error ? <div className="alert alert-error" role="alert">{(permissionQuery.error as Error).message}</div> : <div className="table-scroll"><table className="data-table permission-table"><thead><tr><th>Entity</th>{columns.map((column) => <th key={column.key}>{column.label}</th>)}</tr></thead><tbody>{entities.map((entity) => {
        const row = draft.find((permission) => permission.entity === entity.name) ?? { entity: entity.name, can_create: false, can_read: false, can_update: false, can_delete: false, own_only: false };
        return <tr key={entity.name}><th scope="row">{entity.name.replaceAll('_', ' ')}</th>{columns.map((column) => <td key={column.key}><input type="checkbox" aria-label={`${column.label} ${entity.name}`} checked={Boolean(row[column.key])} disabled={!hasMatrixAccess} onChange={(event) => setPermission(entity.name, column.key, event.target.checked)}/></td>)}</tr>;
      })}</tbody></table></div>}
    </section>}
  </div>;
}

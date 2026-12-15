import type { EntityMeta, LoginResult, Metadata, PageResult, Row } from '../types/api';

export const TOKEN_KEY = 'warehouse.jwt';
export const SESSION_KEY = 'warehouse.session';

const configuredBase = import.meta.env.VITE_API_URL?.trim()
  || (import.meta.env.DEV ? '/api' : 'http://localhost:8080');
const normalizedBase = configuredBase.replace(/\/$/, '');
const API_BASE = normalizedBase === '/api' || normalizedBase.endsWith('/api') ? normalizedBase : `${normalizedBase}/api`;

export class ApiError extends Error {
  status: number;
  constructor(message: string, status: number) {
    super(message);
    this.name = 'ApiError';
    this.status = status;
  }
}

export async function request<T>(path: string, init: RequestInit = {}): Promise<T> {
  const token = sessionStorage.getItem(TOKEN_KEY);
  const headers = new Headers(init.headers);
  if (init.body && !headers.has('Content-Type')) headers.set('Content-Type', 'application/json');
  if (token) headers.set('Authorization', `Bearer ${token}`);
  let response: Response;
  try {
    response = await fetch(`${API_BASE}${path.startsWith('/') ? path : `/${path}`}`, { ...init, headers });
  } catch {
    const endpoint = API_BASE.startsWith('/api')
      ? import.meta.env.VITE_PROXY_API_TARGET || 'http://localhost:8083'
      : API_BASE;
    throw new ApiError(`Could not connect to the API at ${endpoint}. Check that the backend is running.`, 0);
  }
  const text = await response.text();
  let data: unknown;
  try { data = text ? JSON.parse(text) : null; } catch { data = text; }
  if (response.status === 401) {
    window.dispatchEvent(new CustomEvent('warehouse:unauthorized'));
    throw new ApiError((data as { error?: string } | null)?.error || 'Your session has expired. Please sign in again.', 401);
  }
  if (!response.ok) {
    throw new ApiError((data as { error?: string } | null)?.error || `Request failed (${response.status})`, response.status);
  }
  return data as T;
}

export const login = (username: string, password: string) => request<LoginResult>('/auth/login', {
  method: 'POST', body: JSON.stringify({ username, password }),
});

export const getMetadata = () => request<Metadata>('/meta');

export interface EntityParams {
  page?: number;
  size?: number;
  search?: string;
  status?: string;
  sort?: string;
  direction?: 'asc' | 'desc';
}

export function listEntity(entity: string, params: EntityParams = {}) {
  const query = new URLSearchParams();
  Object.entries(params).forEach(([key, value]) => {
    if (value !== undefined && value !== '') query.set(key, String(value));
  });
  return request<PageResult>(`/${encodeURIComponent(entity)}?${query.toString()}`);
}

export const getEntity = (entity: string, key: string) =>
  request<Row>(`/${encodeURIComponent(entity)}/${encodeURIComponent(key)}`);

export const saveEntity = (entity: string, row: Row, key?: string) => request<void>(
  `/${encodeURIComponent(entity)}${key ? `/${encodeURIComponent(key)}` : ''}`,
  { method: key ? 'PUT' : 'POST', body: JSON.stringify(row) },
);

export const deleteEntity = (entity: string, key: string) => request<void>(
  `/${encodeURIComponent(entity)}/${encodeURIComponent(key)}`, { method: 'DELETE' },
);

export const getLookup = (table: string) => request<{ id: number | string; label: string }[]>(`/lookup/${encodeURIComponent(table)}`);

export async function exportEntityCsv(entity: string, params: Omit<EntityParams, 'page' | 'size'> = {}) {
  const page = await listEntity(entity, { ...params, page: 0, size: 200 });
  const pages = Math.ceil(page.total / 200);
  const rest = pages > 1 ? await Promise.all(Array.from({ length: pages - 1 }, (_, index) => listEntity(entity, { ...params, page: index + 1, size: 200 }))) : [];
  const rows = [...page.rows, ...rest.flatMap((entry) => entry.rows)];
  const columns = [...new Set(rows.flatMap((row) => Object.keys(row)))];
  const quote = (value: unknown) => `"${String(value ?? '').replaceAll('"', '""')}"`;
  const csv = [columns.map(quote).join(','), ...rows.map((row) => columns.map((column) => quote(row[column])).join(','))].join('\r\n');
  const url = URL.createObjectURL(new Blob([csv], { type: 'text/csv;charset=utf-8' }));
  const anchor = document.createElement('a');
  anchor.href = url; anchor.download = `${entity}.csv`; anchor.click(); URL.revokeObjectURL(url);
}

export type { EntityMeta, Metadata, PageResult, Row };

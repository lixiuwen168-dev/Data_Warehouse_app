import { afterEach, beforeEach, describe, expect, it, vi } from 'vitest';
import type { ReactNode } from 'react';
import { cleanup, render, screen, waitFor } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { QueryClient, QueryClientProvider } from '@tanstack/react-query';
import { MemoryRouter, Route, Routes } from 'react-router-dom';
import { AuthProvider } from '../auth/AuthContext';
import { EntityRouteGuard, ProtectedRoute } from '../auth/ProtectedRoute';
import { LoginPage } from '../pages/LoginPage';
import { EntityPage } from '../pages/EntityPage';
import { EntityForm } from '../components/EntityForm';
import { ApiError, getMetadata, listEntity, login, request } from '../api/client';
import { DashboardPage } from '../pages/DashboardPage';
import type { Metadata } from '../types/api';

vi.mock('../api/client', async (importOriginal) => {
  const actual = await importOriginal<typeof import('../api/client')>();
  return { ...actual, getMetadata: vi.fn(), listEntity: vi.fn(), login: vi.fn(), request: vi.fn() };
});

const baseMetadata: Metadata = {
  entities: [{ name: 'items', pk: ['item_id'], ro: ['stock_qty'], fields: [
    { c: 'item_id', label: 'Item ID', kind: 'int', ref: null, req: true, options: null },
    { c: 'name', label: 'Name', kind: 'text', ref: null, req: true, options: null },
    { c: 'stock_qty', label: 'Stock', kind: 'int', ref: null, req: false, options: null },
  ] }],
  perms: { items: { c: false, r: true, u: false, d: false } },
};

function renderWithAuth(ui: ReactNode, metadata: Metadata = baseMetadata, initialEntries = ['/']) {
  const client = new QueryClient({ defaultOptions: { queries: { retry: false } } });
  vi.mocked(getMetadata).mockResolvedValue(metadata);
  return render(<QueryClientProvider client={client}><AuthProvider><MemoryRouter future={{ v7_startTransition: true, v7_relativeSplatPath: true }} initialEntries={initialEntries}>{ui}</MemoryRouter></AuthProvider></QueryClientProvider>);
}

beforeEach(() => { sessionStorage.clear(); vi.clearAllMocks(); vi.mocked(getMetadata).mockResolvedValue(baseMetadata); });
afterEach(() => cleanup());

describe('warehouse web app', () => {
  it('shows the server message when login fails', async () => {
    vi.mocked(login).mockRejectedValue(new ApiError('Invalid username or password', 401));
    const user = userEvent.setup();
    renderWithAuth(<Routes><Route path="/login" element={<LoginPage/>}/></Routes>, baseMetadata, ['/login']);
    await user.type(screen.getByLabelText('Username'), 'wrong-user');
    await user.type(screen.getByLabelText('Password'), 'wrong-password');
    await user.click(screen.getByRole('button', { name: 'Sign in' }));
    expect(await screen.findByRole('alert')).toHaveTextContent('Invalid username or password');
  });

  it('does not show Create to a viewer without create permission', async () => {
    sessionStorage.setItem('warehouse.jwt', 'viewer-token');
    vi.mocked(listEntity).mockResolvedValue({ rows: [{ item_id: 1, name: 'Stapler', stock_qty: 12 }], total: 1, page: 0, size: 10 });
    renderWithAuth(<Routes><Route path="/items" element={<EntityPage entity="items"/>}/></Routes>, baseMetadata, ['/items']);
    await screen.findByText('Stapler');
    expect(screen.queryByRole('button', { name: /create/i })).not.toBeInTheDocument();
  });

  it('hides dashboard quick actions when the viewer has no create permissions', async () => {
    sessionStorage.setItem('warehouse.jwt', 'viewer-token');
    vi.mocked(request).mockResolvedValue([]);
    renderWithAuth(<Routes><Route path="/" element={<DashboardPage/>}/></Routes>, baseMetadata, ['/']);
    await screen.findByRole('heading', { name: 'Dashboard' });
    expect(screen.queryByRole('link', { name: /new purchase order|record goods receipt|add item|add supplier/i })).not.toBeInTheDocument();
  });

  it('renders a 403 page for an entity route without read access', async () => {
    sessionStorage.setItem('warehouse.jwt', 'viewer-token');
    const metadata = { ...baseMetadata, perms: { items: { c: false, r: false, u: false, d: false } } };
    renderWithAuth(<Routes><Route element={<ProtectedRoute/>}><Route path="/items" element={<EntityRouteGuard entity="items"/>}><Route index element={<p>Private items</p>}/></Route></Route></Routes>, metadata, ['/items']);
    expect(await screen.findByRole('heading', { name: '403 Not allowed' })).toBeInTheDocument();
    expect(screen.queryByText('Private items')).not.toBeInTheDocument();
  });

  it('renders required fields in the metadata-generated form', async () => {
    const user = userEvent.setup();
    render(<QueryClientProvider client={new QueryClient({ defaultOptions: { queries: { retry: false } } })}><EntityForm meta={baseMetadata.entities[0]} onCancel={() => undefined} onSave={() => undefined}/></QueryClientProvider>);
    expect(screen.getByLabelText(/Name/)).toBeInTheDocument();
    await user.click(screen.getByRole('button', { name: 'Create record' }));
    await waitFor(() => expect(screen.getByText('Name is required')).toBeInTheDocument());
  });
});

import { lazy, Suspense } from 'react';
import { Route, Routes, useParams } from 'react-router-dom';
import { useAuth, usePerm } from '../auth/AuthContext';
import { EntityRouteGuard, ProtectedRoute } from '../auth/ProtectedRoute';
import { AppShell } from '../components/AppShell';
import { ForbiddenPage } from '../pages/ForbiddenPage';

const LandingPage = lazy(() => import('../pages/LandingPage').then((module) => ({ default: module.LandingPage })));
const LoginPage = lazy(() => import('../pages/LoginPage').then((module) => ({ default: module.LoginPage })));
const DashboardPage = lazy(() => import('../pages/DashboardPage').then((module) => ({ default: module.DashboardPage })));
const EntityPage = lazy(() => import('../pages/EntityPage').then((module) => ({ default: module.EntityPage })));
const PurchaseOrderPage = lazy(() => import('../pages/PurchaseOrderPage').then((module) => ({ default: module.PurchaseOrderPage })));
const PermissionsPage = lazy(() => import('../pages/PermissionsPage').then((module) => ({ default: module.PermissionsPage })));
const NotFoundPage = lazy(() => import('../pages/NotFoundPage').then((module) => ({ default: module.NotFoundPage })));

function PermissionRoute() {
  const { metadata } = useAuth();
  const canOpen = ['users', 'roles', 'permissions'].some((entity) => metadata?.perms?.[entity]?.r);
  return canOpen ? <PermissionsPage /> : <ForbiddenPage />;
}

function GenericEntityRoute() {
  const { metadata } = useAuth();
  const { entity = '' } = useParams();
  const knownEntity = metadata?.entities.find((item) => item.name === entity)?.name;
  const canRead = usePerm(entity, 'r');
  if (!knownEntity) return <NotFoundPage/>;
  if (!canRead) return <ForbiddenPage/>;
  return <EntityPage entity={knownEntity} />;
}

export default function App() {
  return <Suspense fallback={<div className="route-loader" role="status">Loading page…</div>}><Routes>
    <Route path="/" element={<LandingPage />} />
    <Route path="/login" element={<LoginPage />} />
    <Route element={<ProtectedRoute />}>
      <Route element={<AppShell />}>
        <Route path="/dashboard" element={<DashboardPage />} />
        <Route path="/admin/permissions" element={<PermissionRoute />} />
        <Route path="/purchase_orders/:id" element={<EntityRouteGuard entity="purchase_orders" />}>
          <Route index element={<PurchaseOrderPage />} />
        </Route>
        <Route path="/:entity" element={<GenericEntityRoute />} />
        <Route path="/403" element={<ForbiddenPage />} />
      </Route>
    </Route>
    <Route path="*" element={<NotFoundPage />} />
  </Routes></Suspense>;
}

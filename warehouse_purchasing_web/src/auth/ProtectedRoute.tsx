import { Navigate, Outlet, useLocation } from 'react-router-dom';
import { useAuth, usePerm } from './AuthContext';
import { ForbiddenPage } from '../pages/ForbiddenPage';

export function ProtectedRoute() {
  const { token, metadata, metadataError, reloadMetadata } = useAuth();
  const location = useLocation();
  if (!token) return <Navigate to="/login" replace state={{ from: location }} />;
  if (!metadata && metadataError) return <div className="route-loader"><div className="alert alert-error" role="alert">{metadataError.message}</div><button className="button button-secondary" onClick={() => reloadMetadata()}>Retry</button></div>;
  if (!metadata) return <div className="route-loader" role="status">Loading your permissions…</div>;
  return <Outlet />;
}

export function EntityRouteGuard({ entity }: { entity: string }) {
  const { metadata } = useAuth();
  const allowed = usePerm(entity, 'r');
  const knownEntity = metadata?.entities.some((item) => item.name === entity);
  if (!knownEntity || !allowed) return <ForbiddenPage />;
  return <Outlet />;
}

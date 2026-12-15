import { useEffect, useState } from 'react';
import { Link, NavLink, Outlet, useLocation, useNavigate } from 'react-router-dom';
import { useQueryClient } from '@tanstack/react-query';
import { Boxes, ChevronLeft, ChevronRight, ClipboardList, Home, KeyRound, LogOut, Menu, Moon, PackageCheck, ShieldCheck, Sun, Users, Warehouse } from 'lucide-react';
import { useAuth } from '../auth/AuthContext';
import { entityLabel } from '../types/api';

const icons: Record<string, typeof Boxes> = {
  items: Boxes, purchase_orders: ClipboardList, goods_receipts: PackageCheck,
  users: Users, roles: ShieldCheck, permissions: KeyRound, locations: Warehouse,
};

export function AppShell() {
  const { user, role, metadata, logout } = useAuth();
  const queryClient = useQueryClient();
  const navigate = useNavigate();
  const location = useLocation();
  const [collapsed, setCollapsed] = useState(false);
  const [drawerOpen, setDrawerOpen] = useState(false);
  const [dark, setDark] = useState(() => localStorage.getItem('warehouse.dark') === 'true');
  useEffect(() => { document.documentElement.classList.toggle('dark', dark); }, [dark]);
  const readable = metadata?.entities.filter((entity) => metadata.perms[entity.name]?.r) ?? [];
  const adminReadable = ['users', 'roles', 'permissions'].some((entity) => metadata?.perms[entity]?.r);

  function toggleDark() {
    setDark((current) => {
      const next = !current;
      localStorage.setItem('warehouse.dark', String(next));
      document.documentElement.classList.toggle('dark', next);
      return next;
    });
  }

  function signOut() { logout(); queryClient.clear(); navigate('/login', { replace: true }); }

  const nav = <>
    <Link className="sidebar-brand" to="/dashboard"><span className="brand-symbol brand-symbol-dark"><Warehouse size={20}/></span>{!collapsed && <span>Warehouse<small>PURCHASING</small></span>}</Link>
    <div className="sidebar-label">WORKSPACE</div>
    <NavLink className={({ isActive }) => `side-link ${isActive ? 'side-link-active' : ''}`} to="/dashboard" onClick={() => setDrawerOpen(false)}><Home size={17}/>{!collapsed && <span>Dashboard</span>}</NavLink>
    <div className="sidebar-label sidebar-label-modules">MODULES</div>
    <nav className="sidebar-menu" aria-label="Main navigation">{readable.map((entity) => {
      const Icon = icons[entity.name] || Boxes;
      const active = location.pathname.startsWith(`/${entity.name}`);
      return <NavLink key={entity.name} title={collapsed ? entityLabel(entity.name) : undefined} className={`side-link ${active ? 'side-link-active' : ''}`} to={`/${entity.name}`} onClick={() => setDrawerOpen(false)}><Icon size={17}/>{!collapsed && <span>{entityLabel(entity.name)}</span>}</NavLink>;
    })}</nav>
    {adminReadable && <><div className="sidebar-label sidebar-label-modules">ADMINISTRATION</div><NavLink title={collapsed ? 'Permission matrix' : undefined} className={({ isActive }) => `side-link ${isActive ? 'side-link-active' : ''}`} to="/admin/permissions" onClick={() => setDrawerOpen(false)}><KeyRound size={17}/>{!collapsed && <span>Permission matrix</span>}</NavLink></>}
    <div className="sidebar-bottom"><div className="sidebar-profile"><span className="avatar">{user.slice(0, 1).toUpperCase()}</span>{!collapsed && <span className="sidebar-identity"><strong>{user}</strong><small>{role}</small></span>}</div></div>
  </>;

  return <div className={`app-shell ${collapsed ? 'sidebar-collapsed' : ''}`}>
    {drawerOpen && <button className="drawer-backdrop" aria-label="Close navigation" onClick={() => setDrawerOpen(false)} />}
    <aside className={`app-sidebar ${drawerOpen ? 'drawer-open' : ''}`}>{nav}<button className="collapse-toggle" onClick={() => setCollapsed((value) => !value)} aria-label={collapsed ? 'Expand sidebar' : 'Collapse sidebar'}>{collapsed ? <ChevronRight size={16}/> : <ChevronLeft size={16}/>}</button></aside>
    <div className="app-main"><header className="app-topbar"><div className="topbar-leading"><button className="mobile-menu icon-button" aria-label="Open navigation" onClick={() => setDrawerOpen(true)}><Menu size={21}/></button><div className="breadcrumbs"><span>Workspace</span><b>/</b><strong>{location.pathname === '/dashboard' ? 'Dashboard' : location.pathname.startsWith('/admin') ? 'Permission matrix' : entityLabel(location.pathname.split('/')[1] || '')}</strong></div></div><div className="topbar-actions"><span className="topbar-user">{user}</span><span className="role-badge"><ShieldCheck size={14}/>{role}</span><button className="icon-button theme-button" onClick={toggleDark} aria-label={dark ? 'Switch to light mode' : 'Switch to dark mode'}>{dark ? <Sun size={18}/> : <Moon size={18}/>}</button><button className="button button-quiet signout-button" onClick={signOut}><LogOut size={16}/><span>Sign out</span></button></div></header><main className="content-area"><Outlet/></main></div>
  </div>;
}

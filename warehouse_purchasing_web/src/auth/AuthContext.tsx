import { createContext, useContext, useEffect, useMemo, useState, type ReactNode } from 'react';
import { useQuery, useQueryClient } from '@tanstack/react-query';
import { getMetadata, login, SESSION_KEY, TOKEN_KEY } from '../api/client';
import type { LoginResult, Metadata } from '../types/api';

interface AuthValue {
  token: string | null;
  user: string;
  role: string;
  metadata: Metadata | undefined;
  metadataError: Error | null;
  reloadMetadata: () => Promise<unknown>;
  login: (username: string, password: string) => Promise<void>;
  logout: () => void;
}

const AuthContext = createContext<AuthValue | null>(null);

export function AuthProvider({ children }: { children: ReactNode }) {
  const queryClient = useQueryClient();
  const [token, setToken] = useState(() => sessionStorage.getItem(TOKEN_KEY));
  const [identity, setIdentity] = useState(() => {
    try { return JSON.parse(sessionStorage.getItem(SESSION_KEY) || '{"user":"","role":""}') as Pick<LoginResult, 'user' | 'role'>; }
    catch { return { user: '', role: '' }; }
  });
  const metaQuery = useQuery({ queryKey: ['meta'], queryFn: getMetadata, enabled: Boolean(token), retry: false });

  const logout = () => {
    sessionStorage.removeItem(TOKEN_KEY);
    sessionStorage.removeItem(SESSION_KEY);
    setToken(null);
    setIdentity({ user: '', role: '' });
    queryClient.clear();
  };

  useEffect(() => {
    const handler = () => logout();
    window.addEventListener('warehouse:unauthorized', handler);
    return () => window.removeEventListener('warehouse:unauthorized', handler);
  }, []);

  useEffect(() => {
    if (metaQuery.error && (metaQuery.error as { status?: number }).status === 401) logout();
  }, [metaQuery.error]);

  const authenticate = async (username: string, password: string) => {
    const result = await login(username, password);
    sessionStorage.setItem(TOKEN_KEY, result.token);
    sessionStorage.setItem(SESSION_KEY, JSON.stringify({ user: result.user, role: result.role }));
    setIdentity({ user: result.user, role: result.role });
    setToken(result.token);
  };

  const value = useMemo<AuthValue>(() => ({ token, ...identity, metadata: metaQuery.data, metadataError: metaQuery.error as Error | null, reloadMetadata: metaQuery.refetch, login: authenticate, logout }), [token, identity, metaQuery.data, metaQuery.error, metaQuery.refetch]);
  return <AuthContext.Provider value={value}>{children}</AuthContext.Provider>;
}

export const useAuth = () => {
  const value = useContext(AuthContext);
  if (!value) throw new Error('useAuth must be used inside AuthProvider');
  return value;
};

export function usePerm(entity: string, action: 'c' | 'r' | 'u' | 'd') {
  const { metadata } = useAuth();
  return metadata?.perms?.[entity]?.[action] === true;
}

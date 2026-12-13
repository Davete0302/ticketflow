import { createContext, useContext, useEffect, useState } from 'react';
import type { ReactNode } from 'react';
import { api, onExpired, setToken } from './api';
import type { Session } from './models';
import { startRealtime } from './realtime';
interface Auth {
    session: Session | null;
    notice: string;
    can: (permission: string) => boolean;
    login: (identity: string, password: string) => Promise<void>;
    logout: () => Promise<void>;
    refresh: () => Promise<void>;
    update: (session: Session) => void;
}
const Context = createContext<Auth | null>(null);
export function AuthProvider({ children }: {
    children: ReactNode;
}) {
    const [session, setSession] = useState<Session | null>(null), [notice, setNotice] = useState('');
    useEffect(() => onExpired(() => { setSession(null); setNotice('Your session expired. Sign in again.'); }), []);
    async function refresh() { const state = await api<Session>('me'); setSession(state); }
    const liveScope = session ? JSON.stringify([session.user.id, session.user.must_change_password, [...session.permissions].sort(), [...session.team_ids].sort()]) : '';
    useEffect(() => {
        if (!session || session.user.must_change_password)
            return;
        return startRealtime(session.user.id, refresh);
    }, [liveScope]);
    useEffect(() => {
        if (!session)
            return;
        const timer = window.setInterval(() => {
            if (document.visibilityState === 'visible')
                void refresh().catch(() => { });
        }, 60000);
        return () => clearInterval(timer);
    }, [!!session]);
    async function login(identity: string, password: string) {
        setToken(null);
        setSession(null);
        const result = await api<Session & {
            token: string;
        }>('login', 'POST', { identity, password });
        setToken(result.token);
        setNotice('');
        setSession({ user: result.user, permissions: result.permissions, team_ids: result.team_ids });
    }
    async function logout() {
        try {
            await api('logout', 'POST');
            setNotice('You have been signed out.');
        }
        catch {
            setNotice('Signed out in this browser. Server revocation was not confirmed; the token expires on the server.');
        }
        finally {
            setToken(null);
            setSession(null);
        }
    }
    return <Context.Provider value={{ session, notice, can: permission => !!session?.permissions.includes(permission), login, logout, refresh, update: setSession }}>{children}</Context.Provider>;
}
export function useAuth() {
    const context = useContext(Context);
    if (!context)
        throw new Error('Auth provider missing');
    return context;
}

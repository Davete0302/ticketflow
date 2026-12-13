import Echo from 'laravel-echo';
import Pusher from 'pusher-js';
import { useSyncExternalStore } from 'react';
import { api } from './api';
export interface Change {
    event_id: string;
    resource: 'ticket' | 'administration' | 'catalog' | 'access' | 'reconnect' | 'notifications' | 'knowledge' | 'ai';
    id?: string;
    version?: number;
}
interface Config {
    enabled: boolean;
    key: string;
    host: string;
    port: number;
    scheme: string;
    channel: string;
}
const listeners = new Set<(event: Change) => void>(), statusListeners = new Set<() => void>();
let status = 'REST available', waiting = false;
function updateStatus(value: string) { status = value; statusListeners.forEach(fn => fn()); }
export function useLiveStatus() { return useSyncExternalStore(fn => { statusListeners.add(fn); return () => { statusListeners.delete(fn); }; }, () => `${status}${waiting ? ' · Updates available — refresh to keep your draft' : ''}`); }
export function subscribeRefresh(path: string, callback: () => void, invalidate?: () => void) {
    let timer: ReturnType<typeof setTimeout> | undefined;
    const listener = (event: Change) => {
        const relevant = (event.resource === 'ai' && (path.startsWith('ai/') || /tickets\/[^/]+\/ai\//.test(path))) || (event.resource === 'knowledge' && path.startsWith('knowledge/')) || (event.resource === 'notifications' && path.startsWith('notifications')) || event.resource === 'access' || event.resource === 'reconnect' || event.resource === 'catalog' || (event.resource === 'administration' && /^(users|administration|sla-policies|automation)/.test(path)) || (event.resource === 'ticket' && (/^(dashboard|reports|tickets\?)/.test(path) || path === 'tickets/options' || path.startsWith(`tickets/${event.id}`)));
        if (!relevant)
            return;
        if (event.resource !== 'access' && !path.startsWith('ai/') && !path.includes('/ai/') && (location.pathname === '/automation' || /^\/(tickets\/[0-9a-f-]{36}|knowledge\/(new|[0-9a-f-]{36}\/edit))/.test(location.pathname)) && document.querySelector('form[data-realtime-dirty]')) {
            waiting = true;
            statusListeners.forEach(fn => fn());
            return;
        }
        if (timer)
            clearTimeout(timer);
        if (event.resource === 'access') {
            invalidate?.();
            callback();
            return;
        }
        timer = setTimeout(callback, 250);
    };
    listeners.add(listener);
    return () => { if (timer)
        clearTimeout(timer); listeners.delete(listener); waiting = false; };
}
function publish(event: Change) { waiting = false; listeners.forEach(fn => fn(event)); statusListeners.forEach(fn => fn()); }
export function startRealtime(userId: string, refreshSession: () => Promise<void>): () => void {
    let stopped = false, echo: Echo<'reverb'> | undefined, pusher: Pusher | undefined, timer: ReturnType<typeof setTimeout> | undefined, retry: ReturnType<typeof setTimeout> | undefined, attempt = 0;
    const seen = new Set<string>(), pending = new Map<string, Change>();
    function received(event: Change) {
        if (stopped || !event || typeof event.event_id !== 'string' || seen.has(event.event_id) || !['ticket', 'administration', 'catalog', 'access', 'reconnect', 'notifications', 'knowledge', 'ai'].includes(event.resource))
            return;
        seen.add(event.event_id);
        if (seen.size > 300)
            seen.delete(seen.values().next().value!);
        pending.set(event.resource === 'ticket' ? `${event.resource}:${event.id}` : event.resource, event);
        if (timer)
            clearTimeout(timer);
        timer = setTimeout(() => {
            const events = [...pending.values()];
            pending.clear();
            if (events.some(event => event.resource === 'access')) {
                publish({ event_id: 'access', resource: 'access' });
                void refreshSession().catch(() => { });
            }
            else
                events.forEach(publish);
        }, 350);
    }
    async function connect() {
        if (stopped)
            return;
        updateStatus('Connecting live updates');
        try {
            const config = await api<Config>('realtime/config');
            if (stopped)
                return;
            if (!config.enabled) {
                updateStatus('Live updates disabled · REST available');
                return;
            }
            if (!config.key || !config.host || !Number.isInteger(config.port))
                throw new Error('Invalid realtime configuration');
            const secure = config.scheme === 'https';
            if (!secure && (!['127.0.0.1', 'localhost', '::1'].includes(config.host) || location.protocol === 'https:'))
                throw new Error('Secure WebSockets are required');
            pusher = new Pusher(config.key, { cluster: 'mt1', wsHost: config.host, wsPort: config.port, wssPort: config.port, forceTLS: secure, enabledTransports: ['ws', 'wss'], disableStats: true,
                channelAuthorization: { endpoint: '', transport: 'ajax', customHandler: (params, callback) => {
                        void api<{
                            auth: string;
                        }>('broadcasting/auth', 'POST', { socket_id: params.socketId, channel_name: params.channelName }).then(auth => {
                            if (!stopped)
                                callback(null, auth);
                        }).catch(() => {
                            if (!stopped)
                                callback(new Error('Private channel authorization failed'), null);
                        });
                    } } });
            echo = new Echo<'reverb'>({ broadcaster: 'reverb', client: pusher });
            echo.private(config.channel).listen('.workspace.changed', received).subscribed(() => {
                if (stopped)
                    return;
                attempt = 0;
                updateStatus('Live updates connected');
                received({ event_id: `reconnect-${Date.now()}`, resource: 'reconnect' });
                void refreshSession().catch(() => { });
            }).error(() => {
                if (stopped)
                    return;
                updateStatus('Live authorization unavailable · REST available');
                echo?.disconnect();
                pusher?.disconnect();
                void refreshSession().catch(() => { });
                retry = setTimeout(() => void connect(), Math.min(30000, 1000 * 2 ** Math.min(attempt++, 5)));
            });
            pusher.connection.bind('state_change', (change: {
                current: string;
            }) => {
                if (!stopped && change.current !== 'connected')
                    updateStatus('Live reconnecting · REST available');
            });
        }
        catch {
            if (!stopped) {
                updateStatus('Live unavailable · REST available');
                retry = setTimeout(() => void connect(), Math.min(30000, 1000 * 2 ** Math.min(attempt++, 5)));
            }
        }
    }
    function foreground() {
        if (!stopped) {
            received({ event_id: `foreground-${Date.now()}`, resource: 'reconnect' });
            void refreshSession().catch(() => { });
        }
    }
    function dirty(event: Event) {
        const target = event.target;
        if (target instanceof HTMLElement)
            target.closest('form')?.setAttribute('data-realtime-dirty', 'true');
    }
    window.addEventListener('focus', foreground);
    document.addEventListener('input', dirty, true);
    document.addEventListener('change', dirty, true);
    void connect();
    return () => {
        stopped = true;
        if (timer)
            clearTimeout(timer);
        if (retry)
            clearTimeout(retry);
        echo?.disconnect();
        pusher?.disconnect();
        pending.clear();
        seen.clear();
        window.removeEventListener('focus', foreground);
        document.removeEventListener('input', dirty, true);
        document.removeEventListener('change', dirty, true);
        waiting = false;
        updateStatus('REST available');
    };
}

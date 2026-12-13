const base = (import.meta.env.VITE_API_BASE_URL || '/api/v1').replace(/\/$/, '');
const origin = new URL(base, window.location.origin);
if (origin.username || origin.password || origin.search || origin.hash || (!['https:'].includes(origin.protocol) && !(origin.protocol === 'http:' && ['localhost', '127.0.0.1', '[::1]'].includes(origin.hostname))))
    throw new Error('Use an HTTPS API URL (HTTP localhost is permitted).');
let token: string | null = null;
let epoch = 0;
let expired = () => { };
export function setToken(value: string | null) { token = value; epoch++; }
export function onExpired(callback: () => void) { expired = callback; return () => { expired = () => { }; }; }
export class ApiError extends Error {
    constructor(message: string, public status = 0) { super(message); }
}
export const query = (values: Record<string, string | number | undefined>) => {
    const q = new URLSearchParams();
    Object.entries(values).forEach(([key, value]) => {
        if (value !== undefined && value !== '')
            q.set(key, String(value));
    });
    return q.toString();
};
async function perform<T>(path: string, method = 'GET', body?: unknown, blob = false): Promise<T> {
    const controller = new AbortController(), timer = window.setTimeout(() => controller.abort(), 30000), generation = epoch;
    try {
        const headers: Record<string, string> = { Accept: 'application/json' };
        if (token)
            headers.Authorization = `Bearer ${token}`;
        if (body !== undefined && !(body instanceof FormData))
            headers['Content-Type'] = 'application/json';
        const response = await fetch(`${base}/${path}`, { method, headers, body: body === undefined ? undefined : body instanceof FormData ? body : JSON.stringify(body), signal: controller.signal, credentials: 'omit', redirect: 'error', cache: 'no-store' });
        if (generation !== epoch)
            throw new ApiError('Session changed; reload this view.');
        if (!response.ok) {
            let details: {
                message?: string;
                errors?: Record<string, string[]>;
            } = {};
            try {
                details = await response.json();
            }
            catch { /* Safe generic error for non-JSON responses. */ }
            if (response.status === 401) {
                setToken(null);
                expired();
            }
            const message = response.status === 409 ? 'This ticket changed. Refresh before retrying; your changes were not saved.' : response.status === 401 ? 'Your session expired. Please sign in again.' : response.status === 403 ? 'You do not have permission for this action, or a password change is required.' : response.status === 503 ? 'This feature is disabled or its services are unavailable. Check AI/automation configuration.' : response.status === 429 ? 'Too many requests. Please wait before trying again.' : response.status === 422 ? Object.values(details.errors || {}).flat().join(' ') || details.message || 'Check your form values.' : response.status === 404 ? 'Resource unavailable or access denied.' : 'The server could not complete this request.';
            throw new ApiError(message, response.status);
        }
        const result = blob ? await response.blob() : response.status === 204 ? undefined : await response.json();
        if (generation !== epoch)
            throw new ApiError('Session changed; reload this view.');
        return result as T;
    }
    catch (error) {
        if (error instanceof ApiError)
            throw error;
        throw new ApiError(controller.signal.aborted ? 'Request timed out. Refresh before retrying a write.' : 'Unable to reach the server. Check your connection; writes are not retried automatically.');
    }
    finally {
        window.clearTimeout(timer);
    }
}
const reads = new Map<string, Promise<unknown>>();
export function invalidateReads() { reads.clear(); }
export function api<T>(path: string, method = 'GET', body?: unknown, blob = false): Promise<T> {
    if (method !== 'GET' || body !== undefined) {
        reads.clear();
        return perform<T>(path, method, body, blob).finally(() => reads.clear());
    }
    if (blob)
        return perform<T>(path, method, body, blob);
    const key = epoch + ':' + path;
    const running = reads.get(key);
    if (running)
        return running as Promise<T>;
    const result = perform<T>(path, method, body, blob).finally(() => { if (reads.get(key) === result)
        reads.delete(key); });
    reads.set(key, result);
    return result;
}
export async function download(path: string, name: string) { const file = await api<Blob>(path, 'GET', undefined, true), url = URL.createObjectURL(file), anchor = document.createElement('a'); anchor.href = url; anchor.download = name; anchor.click(); window.setTimeout(() => URL.revokeObjectURL(url), 1000); }

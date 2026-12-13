import { sanitize } from './diagnostics';
import { displayValue, hidden, number } from './format';
import { useEffect, useRef, useState } from 'react';
import type { ReactNode, FormEvent } from 'react';
import { api, invalidateReads } from './api';
import type { Group } from './models';
import { label } from './models';
import { subscribeRefresh } from './realtime';
export function useLoad<T>(path: string, revision = 0) {
    const [liveRevision, setLiveRevision] = useState(0), [data, setData] = useState<T>(), [error, setError] = useState(''), [loading, setLoading] = useState(true), [refreshing, setRefreshing] = useState(false);
    const accessEpoch = useRef(0);
    const current = useRef<{
        path: string;
        data?: T;
    }>({ path });
    useEffect(() => subscribeRefresh(path, () => setLiveRevision(v => v + 1), () => { accessEpoch.current++; invalidateReads(); current.current = { path }; setData(undefined); }), [path]);
    useEffect(() => {
        let alive = true;
        const generation = accessEpoch.current;
        const same = current.current.path === path;
        setLoading(!same || current.current.data === undefined);
        setRefreshing(true);
        setError('');
        if (!same) {
            current.current = { path };
            setData(undefined);
        }
        const promise = api<T>(path);
        promise.then(value => {
            if (alive && generation === accessEpoch.current) {
                current.current = { path, data: value };
                setData(value);
            }
        }).catch(e => {
            if (alive && generation === accessEpoch.current) {
                setError(e.message);
                if ([401, 403, 404].includes(e.status)) {
                    current.current = { path };
                    setData(undefined);
                }
            }
        }).finally(() => {
            if (alive && generation === accessEpoch.current) {
                setLoading(false);
                setRefreshing(false);
            }
        });
        return () => { alive = false; };
    }, [path, revision, liveRevision]);
    return { data, error, loading, refreshing };
}
export function ErrorBox({ message }: {
    message?: string;
}) { const [copied,setCopied]=useState(false); return message ? <section className="error" role="alert"><strong>Action Could Not Complete</strong><p>{sanitize(message)}</p><details><summary>Diagnostic Details</summary><pre>{sanitize(message)}</pre><button type="button" onClick={()=>{void navigator.clipboard.writeText(sanitize(message)).then(()=>setCopied(true),()=>setCopied(false));}}>{copied?'Copied':'Copy Diagnostics'}</button></details></section> : null; }
export function Loading() { return <div className="loading" role="status"><span className="spinner"/>Loading workspace…</div>; }
export function Badge({ value }: {
    value: string;
}) { return <span className={`badge ${value}`}>{label(value)}</span>; }
export function Head({ eyebrow = 'Service desk', title, description, children }: {
    eyebrow?: string;
    title: string;
    description?: string;
    children?: ReactNode;
}) { return <header className="page-head"><div><div className="eyebrow">{eyebrow}</div><h1>{title}</h1>{description && <p>{description}</p>}</div><div className="actions">{children}</div></header>; }
export function Panel({ title, children }: {
    title: string;
    children: ReactNode;
}) { return <section className="panel"><h2>{title}</h2>{children}</section>; }
export function Bars({ title, groups }: {
    title: string;
    groups: Group[];
}) { const max = Math.max(1, ...groups.map(g => g.count)); return <Panel title={title}>{!groups.length ? <p className="empty">No data in this view.</p> : groups.map((group, i) => <div className="bar-row" key={`${group.label}-${i}`}><div><span>{/^(open|in_progress|pending|resolved|closed|cancelled|low|medium|high|critical|internal_it|customer_support|unassigned)$/.test(group.label) ? label(group.label) : group.label}</span><strong>{number(group.count)}</strong></div><div className="bar-track"><div style={{ width: `${group.count / max * 100}%` }}/></div></div>)}</Panel>; }
export function Select({ label: caption, value, options, onChange, empty = 'All', required = false }: {
    label: string;
    value: string;
    options: {
        id: string;
        name: string;
    }[];
    onChange: (value: string) => void;
    empty?: string;
    required?: boolean;
}) { return <label>{caption}<select value={value} onChange={e => onChange(e.target.value)} required={required}><option value="">{empty}</option>{options.map(option => <option key={option.id} value={option.id}>{option.name}</option>)}</select></label>; }
export const choices = (values: string[]) => values.map(value => ({ id: value, name: label(value) }));
export function Submit({ busy, children = 'Save changes' }: {
    busy: boolean;
    children?: ReactNode;
}) { return <button className="primary" disabled={busy} type="submit">{busy ? 'Saving…' : children}</button>; }
export function useAction() {
    const lock = useRef(false);
    const [busy, setBusy] = useState(false), [error, setError] = useState(''), [message, setMessage] = useState('');
    async function run(action: () => Promise<void>) {
        if (lock.current)
            return;
        lock.current = true;
        setBusy(true);
        setError('');
        setMessage('');
        const submitted = document.activeElement?.closest('form');
        try {
            await action();
            submitted?.removeAttribute('data-realtime-dirty');
        }
        catch (error) {
            setError(error instanceof Error ? error.message : 'Operation failed.');
        }
        finally {
            lock.current = false;
            setBusy(false);
        }
    }
    return { busy, error, message, setMessage, run };
}
export function ActionForm({ action, children, className }: {
    action: () => void;
    children: ReactNode;
    className?: string;
}) { return <form className={className} onSubmit={(e: FormEvent) => { e.preventDefault(); action(); }}>{children}</form>; }
export function Disclosure({ title, description, children }: {
    title: string;
    description?: string;
    children: ReactNode;
}) { return <details className="disclosure"><summary><span>{title}</span>{description && <small>{description}</small>}</summary><div className="disclosure-body">{children}</div></details>; }
export function AssistantAnswer({ result, labels = {} }: {
    result: Record<string, unknown>;
    labels?: Record<string, string>;
}) { return <div className="assistant-answer">{Object.entries(result).filter(([key]) => !['citations', 'references'].includes(key)).map(([key, value]) => { const title = label(key); let text = value; if (key === 'category_id' && typeof value === 'string')
    text = labels[value] || 'Eligible category — details unavailable'; if (key === 'routing_id' && typeof value === 'string')
    text = value.split(':').map(id => id === 'none' ? 'No agent' : labels[id] || 'Eligible destination').join(' · '); const content = <>{key === 'priority' && typeof text === 'string' && ['critical','high','medium','low'].includes(text.toLowerCase()) ? <Badge value={text.toLowerCase()}/> : Array.isArray(text) ? text.length ? <ul>{text.map((v, i) => <li key={i}>{typeof v === 'object' && v !== null ? <DataSummary data={v}/> : String(v)}</li>)}</ul> : <p className="subtle">None recorded</p> : <div className="prose">{typeof text === 'object' && text !== null ? <DataSummary data={text}/> : displayValue(key, text)}</div>}</>; if (/evidence|explanation|sentiment|reason|rationale/i.test(key)) return <Disclosure key={key} title={title}>{content}</Disclosure>; return <section className={/priority|category|assignment|urgency|recommendation/.test(key)?"recommendation-card":undefined} key={key}><h4>{title}</h4>{key==="tags" && Array.isArray(text) ? <div className="tag-chips">{text.map((tag,i)=><span className="badge" key={i}>{String(tag)}</span>)}</div> : content}</section>; })}</div>; }

export function DataSummary({data}: {data: unknown}) {
 if(data == null) return <p className="subtle">Not Available</p>;
 if(Array.isArray(data)) return <div className="data-records">{data.length ? data.map((row,i)=><DataSummary key={i} data={row}/>) : <p>No records.</p>}</div>;
 if(typeof data !== 'object') return <p>{displayValue('', data)}</p>;
 return <dl className="data-summary">{Object.entries(data).filter(([key])=>!hidden(key)).map(([key,value])=><div key={key}><dt>{label(key)}</dt><dd>{typeof value === 'object' && value !== null ? <DataSummary data={value}/> : displayValue(key,value)}</dd></div>)}</dl>;
}

export function CategoryChip({name}:{name:string}) {
 let hash=0;for(let i=0;i<name.length;i++)hash=(Math.imul(hash,31)+name.charCodeAt(i))&0x7fffffff;
 const value=name.toLowerCase(),icon=/hardware/.test(value)?'▣':/network/.test(value)?'⌁':/account|access/.test(value)?'♙':/customer/.test(value)?'◉':/software|internal/.test(value)?'⌘':'▤';
 return <span className="category-chip" style={{'--category-hue':hash%360} as React.CSSProperties}><span aria-hidden="true">{icon}</span>{label(name)}</span>;
}

import { Kpi, Distribution, Trend, RecentTickets, ActivityTimeline, palette } from '../analytics';
import { number, duration } from '../format';
import { label } from '../format';
import { EnhancedReports } from './EnhancedReports';
import { useState } from 'react';
import { Link } from 'react-router-dom';
import { api, download, query } from '../api';
import { useAuth } from '../auth';
import type { Options, Report, Session, Ticket } from '../models';
import { date, priorities, statuses, types } from '../models';
import { ActionForm, choices, ErrorBox, Head, Loading, Panel, Select, Submit, useAction, useLoad } from '../ui';
export function Dashboard() {
 const [revision,setRevision]=useState(0), auth=useAuth();
 const main=useLoad<Report>('dashboard',revision), recent=useLoad<{tickets:Ticket[];total:number}>('tickets?sort=updated&page=0',revision);
 const [trendParams]=useState(()=>query({from:new Date(Date.now()-29*86400000).toISOString(),until:new Date().toISOString()}));
 const trend=useLoad<Report>('reports?'+trendParams,revision), d=main.data;
 const count=(key:string)=>d?.status.find(g=>g.label===key)?.count||0;
 return <><Head eyebrow="Analytics" title="Support Overview" description="Your authorized ticket workspace, at a glance."><button onClick={()=>setRevision(v=>v+1)}>↻ Refresh</button><Link className="button primary" to="/reports">Reports →</Link></Head><ErrorBox message={main.error||recent.error||trend.error}/>{main.loading&&<Loading/>}{d&&<>
 <div className="analytics-kpis">{[['Total Tickets',d.total,palette[0],'▦'],['Open Tickets',count('open'),palette[0],'◷'],['In Progress',count('in_progress'),palette[1],'↗'],['Pending',count('pending'),palette[2],'Ⅱ'],['Resolved',count('resolved'),palette[3],'✓'],['Unassigned',d.unassigned,palette[5],'♙']].map(([title,value,color,icon])=><Kpi key={title} title={String(title)} value={number(Number(value))} color={String(color)} icon={String(icon)}/>)}</div>
 <div className="attention-strip"><strong>{number(d.priority.find(g=>g.label==='critical')?.count||0)} Critical Tickets</strong><span>Review urgent requests and assignment gaps in your ticket workspace.</span><Link to="/tickets">Open Tickets →</Link>{(auth.can('tickets.create_internal')||auth.can('tickets.create_customer'))&&<Link to="/tickets/new">Create Ticket</Link>}</div>
 <div className="analytics-distributions"><Distribution title="Ticket Status" groups={d.status} donut/><Distribution title="Priority Distribution" groups={d.priority}/><Distribution title="Categories" groups={d.categories}/></div>
 <div className="analytics-grid">{trend.data&&<Trend created={trend.data.created} resolved={trend.data.resolved}/>}<Distribution title="Current Agent Workload" groups={d.workload}/></div>
 <div className="analytics-grid dashboard-recent"><RecentTickets tickets={recent.data?.tickets||[]}/><ActivityTimeline events={d.recent} tickets={recent.data?.tickets||[]}/></div>
 </>}</>;
}
const today = () => new Date(Date.now() + 8 * 3600000).toISOString().slice(0, 10);
export function Reports() {
 const [from,setFrom]=useState(()=>new Date(Date.now()+8*3600000-29*86400000).toISOString().slice(0,10)),[through,setThrough]=useState(today),[filters,setFilters]=useState<Record<string,string>>({}),[revision,setRevision]=useState(0),[tab,setTab]=useState('Overview'), action=useAction(),auth=useAuth(),options=useLoad<Options>('tickets/options');
 const params=query({from:from+'T00:00:00+08:00',until:through?new Date(new Date(through+'T00:00:00+08:00').getTime()+86400000).toISOString():'',...filters});
 const [applied,setApplied]=useState(params);
 const state=useLoad<Report>('reports?'+applied,revision),d=state.data;
 const enhancedParams=new URLSearchParams(applied);if(tab==='Overview')enhancedParams.delete('team_id');
 function filter(key:string,value:string){setFilters(v=>({...v,[key]:value}));}
 const staff=['administrator','support_agent'].includes(auth.session!.user.role_code);
 return <><Head eyebrow="Analytics" title="Reports" description="Ticket volume, SLA performance, trends, and agent workload."><button disabled={state.loading} onClick={()=>setRevision(v=>v+1)}>↻ Refresh</button><button className="primary" disabled={action.busy||!d} onClick={()=>void action.run(()=>download((tab==='Overview'?'reports/export?':'reports/enhanced/export?')+(tab==='Overview'?applied:enhancedParams.toString()),'ticketflow-'+(tab==='Overview'?'overview':'enhanced')+'.csv'))}>Export CSV</button></Head>
 <section className="report-toolbar"><ActionForm action={()=>{setApplied(params);setRevision(v=>v+1);}}><div className="filters"><label>From<input type="date" required value={from} onChange={e=>setFrom(e.target.value)}/></label><label>Through<input type="date" required min={from} value={through} onChange={e=>setThrough(e.target.value)}/></label><Select label="Grouping · Detailed Reports" value={filters.interval||'day'} required options={choices(['day','week','month'])} onChange={v=>filter('interval',v)}/><Submit busy={state.loading}>Apply Filters</Submit></div><details><summary>Advanced Filters</summary><div className="filters">{staff&&<Select label="Team · Detailed Reports" value={filters.team_id||''} options={options.data?.teams||[]} onChange={v=>filter('team_id',v)}/>}<Select label="Ticket Type" value={filters.type||''} options={choices(types)} onChange={v=>filter('type',v)}/><Select label="Category" value={filters.category_id||''} options={options.data?.categories||[]} onChange={v=>filter('category_id',v)}/><Select label="Status" value={filters.status||''} options={choices(statuses)} onChange={v=>filter('status',v)}/><Select label="Priority" value={filters.priority||''} options={choices(priorities)} onChange={v=>filter('priority',v)}/>{staff&&<Select label="Assigned Agent" value={filters.assignee_id||''} options={options.data?.staff||[]} onChange={v=>filter('assignee_id',v)}/>}</div></details></ActionForm></section>
 <div className="report-tabs" role="group" aria-label="Report Sections">{['Overview','SLA Performance','Ticket Trends','Agent Performance'].map(t=><button aria-pressed={tab===t} key={t} onClick={()=>setTab(t)}>{t}</button>)}</div>
 <ErrorBox message={state.error||action.error||options.error}/>{state.loading&&<Loading/>}
 {d&&tab==='Overview'&&<><div className="analytics-kpis"><Kpi title="Total Tickets" value={number(d.total)}/><Kpi title="Resolved Tickets" value={number(d.status.find(g=>g.label==='resolved')?.count||0)} color={palette[3]} note="Current status in creation cohort"/><Kpi title="Pending Tickets" value={number(d.status.find(g=>g.label==='pending')?.count||0)} color={palette[2]}/><Kpi title="Average Resolution Time" value={duration(d.average_hours===null?null:d.average_hours*3600)} color={palette[1]} note={number(d.resolution_samples)+' valid recorded cycles'}/></div><div className="analytics-distributions"><Distribution title="Ticket Status" groups={d.status} donut/><Distribution title="Priority" groups={d.priority}/><Distribution title="Categories" groups={d.categories}/></div></>}
 <EnhancedReports filters={enhancedParams.toString()} tab={tab} revision={revision}/>
 <details className="metric-definitions"><summary>Report Scope and Export Definitions</summary><p>Asia/Manila dates; maximum 366 days. Overview volumes and workload use creation dates. Resolution trends count distinct tickets within each resolution period; averages use valid recorded cycles, including earlier reopen cycles and Pending time. Overview does not infer SLA compliance. Team and grouping apply to detailed SLA, trend and agent reports. Export uses the selected report scope.</p></details>
 </>;
}
export function Profile() {
    const auth = useAuth(), user = auth.session!.user, [name, setName] = useState(user.name), [email, setEmail] = useState(user.email || ''), [current, setCurrent] = useState(''), [password, setPassword] = useState(''), [confirm, setConfirm] = useState(''), profile = useAction(), change = useAction();
    return <><Head title="Settings & Profile" description="Manage your account and sign-in security."/>{user.must_change_password && <div className="notice">Change your temporary password before continuing to your workspace.</div>}<div className="grid two">{!user.must_change_password && <Panel title="Your Profile"><ActionForm action={() => void profile.run(async () => { auth.update(await api<Session>('profile', 'PATCH', { name, email: email || null })); profile.setMessage('Profile updated.'); })}><label>Full Name<input required maxLength={100} value={name} onChange={e => setName(e.target.value)}/></label><label>Email<input type="email" value={email} onChange={e => setEmail(e.target.value)}/></label><p>{user.username} · {label(user.role_code)}</p><ErrorBox message={profile.error}/><p role="status">{profile.message}</p><Submit busy={profile.busy || !auth.can('profile.edit')}/></ActionForm></Panel>}<Panel title="Change Password"><ActionForm action={() => void change.run(async () => {
            if (password !== confirm)
                throw new Error('Passwords do not match.');
            try {
                auth.update(await api<Session>('password', 'POST', { current, password }));
                change.setMessage('Password changed. Other server sessions have been revoked.');
            }
            finally {
                setCurrent('');
                setPassword('');
                setConfirm('');
            }
        })}><label>Current Password<input type="password" required autoComplete="current-password" value={current} onChange={e => setCurrent(e.target.value)}/></label><label>New Password<input type="password" required minLength={12} autoComplete="new-password" value={password} onChange={e => setPassword(e.target.value)}/></label><label>Confirm New Password<input type="password" required minLength={12} autoComplete="new-password" value={confirm} onChange={e => setConfirm(e.target.value)}/></label><small>Use at least 12 characters and at most 72 UTF-8 bytes.</small><ErrorBox message={change.error}/><p role="status">{change.message}</p><Submit busy={change.busy}>Change Password</Submit></ActionForm></Panel></div><Panel title="Connection & Session"><p>Server workspace · Laravel REST API · MySQL stays on the server.</p><p>Tokens are kept only in this page’s memory. Reloading or closing the page requires sign-in. Your local Flutter/SQLite workspace is separate.</p><button onClick={() => void auth.logout()}>Sign Out</button></Panel></>;
}

import { activity } from '../format';
import { TicketBoard, transitions } from './TicketBoard';
import { label } from '../format';
import { AiTicketPanel, TicketAiProvider } from './Ai';
import { SlaPanel, SlaIndicator } from './SlaNotifications';
import { useEffect, useRef, useState } from 'react';
import { Link, useNavigate, useParams, useSearchParams } from 'react-router-dom';
import { api, download, query } from '../api';
import { useAuth } from '../auth';
import type { Detail, Options, Ticket } from '../models';
import { date, priorities, statuses, types } from '../models';
import { ActionForm, Disclosure, Badge, choices, ErrorBox, Head, Loading, Panel, Select, Submit, useAction, useLoad } from '../ui';
const terminal = (status: string) => ['resolved', 'closed', 'cancelled'].includes(status);
export function TicketList() {
    const [searchParams, setSearchParams] = useSearchParams(), [search, setSearch] = useState(searchParams.get('search') || ''), [revision, setRevision] = useState(0), auth = useAuth(), options = useLoad<Options>('tickets/options');
    const [layout,setLayout]=useState(()=>{try{return localStorage.getItem('ticketflow.ticket-view')||'board';}catch{return 'board';}});
    const [filterOpen,setFilterOpen]=useState(false);
    const [showTerminal,setShowTerminal]=useState(true);
    const page = Number(searchParams.get('page') || 0), view = searchParams.get('view') || 'all';
    const { data, error, loading } = useLoad<{
        tickets: Ticket[];
        total: number;
    }>(`tickets?${searchParams}`, revision);
    function change(key: string, value: string) {
        const params = new URLSearchParams(searchParams);
        if (value)
            params.set(key, value);
        else
            params.delete(key);
        if (key !== 'page')
            params.delete('page');
        setSearchParams(params);
    }
    return <div className="tickets-workspace"><Head title="Tickets" ><button onClick={() => setRevision(v => v + 1)}>↻ Refresh</button>{(auth.can('tickets.create_internal') || auth.can('tickets.create_customer') || auth.can('tickets.create_on_behalf')) && <Link className="button primary" to="/tickets/new">＋ Create Ticket</Link>}</Head><section className="ticket-toolbar ticket-toolbar-compact" aria-label="Ticket Controls"><select className="ticket-scope" aria-label="Ticket Scope" value={view} onChange={event=>change('view',event.target.value)}><option value="all">Authorized Tickets</option><option value="mine">My Tickets</option>{['administrator','support_agent'].includes(auth.session!.user.role_code)&&<option value="assigned">Assigned to Me</option>}</select><ActionForm className="search-row" action={()=>change('search',search)}><input type="search" aria-label="Search Reference or Title" placeholder="Search reference or title…" value={search} maxLength={200} onChange={event=>setSearch(event.target.value)}/><button>Search</button></ActionForm><button onClick={()=>setFilterOpen(true)}>Filter &amp; Sort ({['status','priority','type','category_id','assignee_id','sort'].filter(key=>searchParams.has(key)&&(key!=='sort'||searchParams.get(key)!=='updated')).length+(showTerminal?0:1)})</button><div className="view-toggle" role="group" aria-label="Ticket Layout">{['board','list'].map(value=><button key={value} aria-pressed={layout===value} onClick={()=>{setLayout(value);try{localStorage.setItem('ticketflow.ticket-view',value);}catch{/* Optional preference. */}}}>{value==='board'?'Board':'List'}</button>)}</div>{filterOpen&&<TicketFilters params={searchParams} showTerminal={showTerminal} categories={options.data?.categories||[]} close={()=>setFilterOpen(false)} apply={(params,show)=>{setSearchParams(params);setShowTerminal(show);setFilterOpen(false);}}/>}</section><ErrorBox message={error || options.error}/>{loading && <Loading />}{data && <section className="panel ticket-results-panel">{layout==='board'?<TicketBoard showTerminal={showTerminal} tickets={data.tickets} total={data.total} changed={()=>setRevision(v=>v+1)}/>:<div className="table-wrap"><table><thead><tr><th>Ticket</th><th>Status</th><th>Priority</th><th>Requester / Assignee</th><th>Updated</th></tr></thead><tbody>{data.tickets.map(ticket => <tr key={ticket.id}><td><Link className="ticket-title" to={`/tickets/${ticket.id}`}><small>{ticket.reference}</small>{ticket.title}</Link><small>{ticket.category_name}</small></td><td><Badge value={ticket.status}/><SlaIndicator sla={ticket.sla}/></td><td><Badge value={ticket.priority}/></td><td>{ticket.requester_name}<small>{ticket.assignee_name || 'No Assignment'}</small></td><td>{date(ticket.updated_at)}</td></tr>)}</tbody></table>{!data.tickets.length && <p className="empty">No tickets match this view.</p>}</div>}<nav className="ticket-pagination-fab" aria-label="Ticket Pages"><button title="Previous Page" aria-label="Previous Page" disabled={page<=0||loading} onClick={()=>change('page',String(page-1))}>‹</button><span>Page {page+1}</span><button title="Next Page" aria-label="Next Page" disabled={(page+1)*25>=data.total||loading} onClick={()=>change('page',String(page+1))}>›</button></nav></section>}</div>;
}
export function TicketEditor() {
    const { id } = useParams(), options = useLoad<Options>('tickets/options'), detail = useLoad<Detail>(id ? `tickets/${id}` : 'tickets?view=mine');
    if (options.error || detail.error)
        return <ErrorBox message={options.error || detail.error}/>;
    if (!options.data || (id && !('ticket' in (detail.data || {}))))
        return <Loading />;
    return <TicketForm key={id || 'new'} ticket={id ? detail.data!.ticket : undefined} staff={id ? detail.data!.staff : false} options={options.data}/>;
}
function TicketForm({ ticket, staff, options }: {
    ticket?: Ticket;
    staff: boolean;
    options: Options;
}) {
    const auth = useAuth(), navigate = useNavigate(), action = useAction(), [title, setTitle] = useState(ticket?.title || ''), [description, setDescription] = useState(ticket?.description || ''), [type, setType] = useState(ticket?.type || (auth.can('tickets.create_internal') ? 'internal_it' : 'customer_support')), [category, setCategory] = useState(ticket?.category_id || ''), [priority, setPriority] = useState(ticket?.priority || 'medium'), [requester, setRequester] = useState(''), [files, setFiles] = useState<FileList | null>(null);
    const categories = options.categories.filter(c => c.ticket_type === 'both' || c.ticket_type === type);
    if (ticket && (!staff || !auth.can('tickets.edit') || terminal(ticket.status)))
        return <ErrorBox message="This ticket cannot be edited with your current access/status."/>;
    return <><Head title={ticket ? `Edit ${ticket.reference}` : 'Create a ticket'} description="A clear description helps the right person get started."><Link className="button" to={ticket ? `/tickets/${ticket.id}` : '/tickets'}>Cancel</Link></Head><Panel title="Request Details"><ActionForm className="editor" action={() => void action.run(async () => {
            const body = { title, description, category_id: category, priority, ...(ticket ? { version: ticket.version } : { type, ...(requester ? { requester_id: requester } : {}) }) };
            if (ticket) {
                await api(`tickets/${ticket.id}`, 'PATCH', body);
                navigate(`/tickets/${ticket.id}`);
            }
            else {
                const result = await api<{
                    data: Ticket;
                }>('tickets', 'POST', body);
                let warning = '';
                if (files?.length) {
                    try {
                        await upload(result.data.id, result.data.version, files, false);
                    }
                    catch (error) {
                        warning = `Ticket created, but attachment upload failed: ${(error as Error).message}`;
                    }
                }
                navigate(`/tickets/${result.data.id}`, { state: { warning } });
            }
        })}><label>Title<input value={title} maxLength={200} required onChange={e => setTitle(e.target.value)}/></label><label>Description<textarea rows={7} required maxLength={20000} value={description} onChange={e => setDescription(e.target.value)} placeholder="What happened, and how is it affecting your work?"/></label><div className="grid two">{!ticket && <Select label="Ticket Type" required empty="Choose type" value={type} options={choices(types.filter(t => auth.can(t === 'internal_it' ? 'tickets.create_internal' : 'tickets.create_customer') || auth.can('tickets.create_on_behalf')))} onChange={v => { setType(v); setCategory(''); }}/>}<Select label="Category" required empty="Choose category" value={category} options={ticket && !categories.some(c => c.id === ticket.category_id) ? [...categories, { id: ticket.category_id, name: `${ticket.category_name} (current)` }] : categories} onChange={setCategory}/>{(!ticket || auth.can('tickets.change_priority')) && <Select label="Priority" required empty="Choose priority" value={priority} options={choices(priorities)} onChange={setPriority}/>}{!ticket && auth.can('tickets.create_on_behalf') && <Select label="Requester" value={requester} options={options.people} onChange={setRequester} empty="Myself"/>}</div>{!ticket && <label>Attachments (optional)<input type="file" multiple accept=".pdf,.txt,.png,.jpg,.jpeg" onChange={e => setFiles(e.target.files)}/><small>Up to five PDF, text, PNG or JPEG files; 10 MiB each.</small></label>}<ErrorBox message={action.error}/><div className="actions"><Submit busy={action.busy}>{ticket ? 'Save changes' : 'Create ticket'}</Submit></div></ActionForm></Panel></>;
}
async function upload(id: string, version: number, files: FileList, internal: boolean, comment?: string) {
    if (files.length > 5)
        throw new Error('Choose at most five files.');
    const form = new FormData();
    form.set('version', String(version));
    form.set('internal', internal ? '1' : '0');
    if (comment)
        form.set('comment_id', comment);
    for (const file of Array.from(files)) {
        if (file.size === 0 || file.size > 10 * 1024 * 1024)
            throw new Error('Files must be nonempty and at most 10 MiB each.');
        form.append('files[]', file);
    }
    await api(`tickets/${id}/attachments`, 'POST', form);
}
export function TicketDetail() { const { id } = useParams(), [revision, setRevision] = useState(0), result = useLoad<Detail>(`tickets/${id}`, revision), options = useLoad<Options>('tickets/options'); return <><ErrorBox message={result.error || options.error}/>{result.loading && <Loading />}{result.data && options.data && <TicketAiProvider id={result.data.ticket.id} version={result.data.ticket.version}><TicketConversation key={id} detail={result.data} options={options.data} refresh={() => setRevision(v => v + 1)}/></TicketAiProvider>}</>; }
function TicketConversation({ detail, options, refresh }: {
    detail: Detail;
    options: Options;
    refresh: () => void;
}) {
    const [workspaceTab,setWorkspaceTab]=useState('activity');
    const { ticket } = detail, auth = useAuth(), location = window.history.state?.usr as {
        warning?: string;
    } | undefined, action = useAction(), [body, setBody] = useState(''), [internal, setInternal] = useState(false), [files, setFiles] = useState<FileList | null>(null), [publicFiles, setPublicFiles] = useState<FileList | null>(null), [next, setNext] = useState(''), [reason, setReason] = useState(''), [assignee, setAssignee] = useState(ticket.assignee_id || ''), [team, setTeam] = useState(ticket.team_id || '');
    useEffect(() => {
        if (!document.querySelector('form[data-realtime-dirty]')) {
            setAssignee(ticket.assignee_id || '');
            setTeam(ticket.team_id || '');
        }
    }, [ticket.assignee_id, ticket.team_id]);
    const active = !terminal(ticket.status), replyAllowed = active && (detail.staff ? auth.can('tickets.respond') : ticket.requester_id === auth.session!.user.id && auth.can('tickets.reply_own'));
    return <><Head eyebrow={ticket.reference} title={ticket.title} description={`Created ${date(ticket.created_at)} · Version ${ticket.version}`}><button disabled={action.busy} onClick={refresh}>↻ Refresh</button>{active && detail.staff && auth.can('tickets.edit') && <Link className="button" to={`/tickets/${ticket.id}/edit`}>Edit Ticket</Link>}</Head><ErrorBox message={action.error}/>{location?.warning && <div className="notice">{location.warning}</div>}<div className="detail-layout"><div><Panel title="Request Description"><div className="actions"><Badge value={ticket.status}/><Badge value={ticket.priority}/><span className="subtle">{label(ticket.type)}</span></div><p className="prose">{ticket.description}</p></Panel><Panel title="Conversation">{!detail.comments.length && <p className="empty">No replies yet.</p>}{detail.comments.map(comment => <article className={`comment ${comment.visibility === 'internal' ? 'internal-note' : ''}`} key={comment.id}><div><strong>{comment.author_name}</strong> <small>{date(comment.created_at)}</small>{comment.visibility === 'internal' && <Badge value="internal"/>}</div><p className="prose">{comment.body}</p>{detail.attachments.filter(f => f.comment_id === comment.id).map(file => <button key={file.id} disabled={action.busy} onClick={() => void action.run(() => download(`attachments/${file.id}`, file.original_name))}>↓ {file.original_name}</button>)}</article>)}{(replyAllowed || (active && detail.staff && auth.can('tickets.internal_notes'))) && <ActionForm action={() => void action.run(async () => {
                const response = await api<{
                    comment_id: string;
                    ticket: Ticket;
                }>(`tickets/${ticket.id}/comments`, 'POST', { version: ticket.version, body, internal });
                setBody('');
                if (files?.length) {
                    try {
                        await upload(ticket.id, response.ticket.version, files, internal, response.comment_id);
                    }
                    catch (error) {
                        setFiles(null);
                        throw new Error(`Reply saved, but files failed: ${(error as Error).message} Refresh before adding files again.`);
                    }
                }
                refresh();
            })}><label>{internal ? 'Internal note' : 'Public reply'}<textarea required rows={4} maxLength={20000} value={body} onChange={e => setBody(e.target.value)}/></label>{detail.staff && auth.can('tickets.internal_notes') && <label className="check"><input type="checkbox" checked={internal} onChange={e => setInternal(e.target.checked)}/>Internal note · visible to authorized staff only</label>}{auth.can('ai.use') && detail.staff && !internal && <AiTicketPanel replyOnly id={ticket.id} version={ticket.version} staff={detail.staff} onDraft={text=>{setBody(text);setInternal(false);queueMicrotask(()=>document.querySelector('textarea')?.closest('form')?.setAttribute('data-realtime-dirty','true'));}}/>}<label>Attach Files<input type="file" multiple accept=".pdf,.txt,.png,.jpg,.jpeg" onChange={e => setFiles(e.target.files)}/></label><Submit busy={action.busy || (!internal && !replyAllowed)}>{internal ? 'Add Internal Note' : 'Send Reply'}</Submit></ActionForm>}</Panel><div className="workspace-tabs" role="group" aria-label="Ticket Workspace">{[['activity','Activity'],['attachments','Attachments']].map(([key,text])=><button key={key} aria-pressed={workspaceTab===key} onClick={()=>setWorkspaceTab(key)}>{text}</button>)}</div><div hidden={workspaceTab!=='activity'} role="tabpanel" aria-label="Activity">{detail.activity.length ? detail.activity.map((event, i) => <div className="activity-row" key={event.id || i}><span className="activity-dot"/><div><p>{activity(event.description)}</p><small>{event.actor_name || 'System'} · {date(event.occurred_at)}{event.visibility === 'internal' ? ' · Internal' : ''}</small></div></div>) : <p className="empty">No activity recorded.</p>}</div><div hidden={workspaceTab!=='attachments'} role="tabpanel" aria-label="Attachments"><Panel title="Attachments">{detail.attachments.length ? detail.attachments.map(file => <div className="file-row" key={file.id}><button disabled={action.busy} onClick={() => void action.run(() => download(`attachments/${file.id}`, file.original_name))}>↓ {file.original_name}</button><small>{(file.byte_size / 1024).toFixed(1)} KiB · {label(file.visibility)}</small></div>) : <p className="empty">No attachments.</p>}{replyAllowed && <ActionForm action={() => void action.run(async () => {
                if (!publicFiles?.length)
                    throw new Error('Choose files to upload.');
                await upload(ticket.id, ticket.version, publicFiles, false);
                setPublicFiles(null);
                refresh();
            })}><label>Add Public Files<input type="file" multiple accept=".pdf,.txt,.png,.jpg,.jpeg" onChange={e => setPublicFiles(e.target.files)}/></label><Submit busy={action.busy}>Upload Files</Submit></ActionForm>}</Panel></div></div><aside><details className="ticket-insights" open={window.matchMedia('(min-width:801px)').matches}><summary>AI Insights</summary>{auth.can('ai.use') && <section className="panel" aria-label="AI Insights"><AiTicketPanel onApplied={refresh} id={ticket.id} version={ticket.version} staff={detail.staff} catalog={Object.fromEntries([...options.categories, ...options.teams, ...options.staff].map(item => [item.id, item.name]))} onDraft={text => { setBody(text); setInternal(false); queueMicrotask(() => { const field = document.querySelector<HTMLTextAreaElement>('textarea'); field?.closest('form')?.setAttribute('data-realtime-dirty', 'true'); field?.focus(); }); }}/></section>}</details><SlaPanel ticketId={ticket.id} sla={ticket.sla}/><Panel title="Ticket Details"><dl><dt>Requester</dt><dd>{ticket.requester_name}</dd><dt>Category</dt><dd>{ticket.category_name}</dd><dt>Assigned agent</dt><dd>{ticket.assignee_name || 'No Assignment'}</dd><dt>Team</dt><dd>{ticket.team_name || 'None'}</dd><dt>Last updated</dt><dd>{date(ticket.updated_at)}</dd></dl></Panel>{detail.staff && active && auth.can('tickets.assign') && <Panel title="Assignment"><ActionForm action={() => void action.run(async () => { await api(`tickets/${ticket.id}/assignment`, 'POST', { version: ticket.version, assignee_id: assignee || null, team_id: team || null }); refresh(); })}><Select label="Team" value={team} options={options.teams} onChange={setTeam} empty="No team"/><Select label="Agent" value={assignee} options={options.staff} onChange={setAssignee} empty="Unassigned"/><small>The server checks team membership and assignment eligibility.</small><Submit busy={action.busy}>Update Assignment</Submit></ActionForm></Panel>}{((detail.staff && (auth.can('tickets.update_status') || auth.can('tickets.resolve'))) || (ticket.status === 'resolved' && ticket.requester_id === auth.session!.user.id && auth.can('tickets.reply_own'))) && <Panel title="Change Status"><ActionForm action={() => void action.run(async () => { await api(`tickets/${ticket.id}/transition`, 'POST', { version: ticket.version, status: next, reason, awaiting_requester: true }); setNext(''); setReason(''); refresh(); })}><Select label="New Status" required empty="Choose status" value={next} options={choices((transitions[ticket.status] || []).filter(s => s !== ticket.status && (s === 'resolved' ? detail.staff && auth.can('tickets.resolve') : s === 'open' && ticket.status === 'resolved' ? auth.can('tickets.reply_own') || auth.can('tickets.update_status') : detail.staff && auth.can('tickets.update_status'))))} onChange={setNext}/><label>Public Reason / Resolution Summary<textarea rows={3} maxLength={2000} value={reason} onChange={e => setReason(e.target.value)}/></label><small>Valid transitions, required reasons and the seven-day reopening window are enforced by the server.</small><Submit busy={action.busy}>Apply Transition</Submit></ActionForm></Panel>}</aside></div></>;
}

function TicketFilters({params,categories,close,apply,showTerminal}:{params:URLSearchParams;showTerminal:boolean;categories:{id:string;name:string}[];close:()=>void;apply:(params:URLSearchParams,showTerminal:boolean)=>void}) {
 const ref=useRef<HTMLDialogElement>(null),[draft,setDraft]=useState(()=>new URLSearchParams(params)),[draftTerminal,setDraftTerminal]=useState(showTerminal);
 useEffect(()=>{ref.current?.showModal();},[]);
 const change=(key:string,value:string)=>setDraft(previous=>{const next=new URLSearchParams(previous);value?next.set(key,value):next.delete(key);return next;});
 return <dialog className="filter-modal" ref={ref} onCancel={event=>{event.preventDefault();close();}} aria-labelledby="ticket-filter-title"><h2 id="ticket-filter-title">Filter &amp; Sort</h2><div className="filter-modal-grid"><Select label="Status" value={draft.get('status')||''} options={choices(statuses)} onChange={value=>change('status',value)}/><Select label="Priority" value={draft.get('priority')||''} options={choices(priorities)} onChange={value=>change('priority',value)}/><Select label="Type" value={draft.get('type')||''} options={choices(types)} onChange={value=>change('type',value)}/><Select label="Category" value={draft.get('category_id')||''} options={categories} onChange={value=>change('category_id',value)}/><Select label="Sort" value={draft.get('sort')||'updated'} options={choices(['updated','created','priority'])} empty="Updated" onChange={value=>change('sort',value||'updated')}/></div><label className="check"><input type="checkbox" checked={draftTerminal} onChange={event=>setDraftTerminal(event.target.checked)}/>Include Closed and Cancelled columns</label><div className="actions modal-actions"><button onClick={()=>{setDraftTerminal(true);setDraft(previous=>{const next=new URLSearchParams(previous);['status','priority','type','category_id','assignee_id','sort','page'].forEach(key=>next.delete(key));return next;});}}>Reset</button><button onClick={close}>Cancel</button><button className="primary" onClick={()=>{const next=new URLSearchParams(draft);next.delete('page');apply(next,draftTerminal);}}>Apply</button></div></dialog>;
}

import { Link } from 'react-router-dom';
import { AutomationConfiguration as Configuration, AutomationReadiness } from '../AutomationConfiguration';
import { label, date } from '../format';
import { useState } from 'react';
import { api } from '../api';
import { useAuth } from '../auth';
import { Badge, Disclosure, ErrorBox, Head, Loading, Panel, useAction, useLoad } from '../ui';
type Settings = {
    enabled: boolean;
    version: number;
    ready: boolean;
    workflows: {
        routing: boolean;
        critical: boolean;
        sla: boolean;
        daily: boolean;
    };
    daily_time: string;
    web_url: string;
    rules: unknown[];
    destinations: unknown[];
};
type Event = {
    id: string;
    workflow: string;
    type: string;
    status: string;
    attempts: number;
    last_result: string | null;
    created_at: string;
};
type Execution = {
    id: string;
    workflow: string;
    execution_id: string;
    event_id: string | null;
    status: string;
    attempt: number;
    created_at: string;
};
type Workflow = { number:string; key:string; name:string; kind:string; trigger:string; action:string; requirements:string; setup?:string[]; example?:string; configuration:string; activation:string; history:{id:string;status:string;created_at:string}[] };
type Data = {
    catalog?: Workflow[];
    settings: Settings;
    health: {
        signing_configured: boolean;
        live_connection: string;
        last_delivery: string | null;
    };
    counts: Record<string, number>;
    events: Event[];
    executions: Execution[];
    actions: {
        id: string;
        event_id: string;
        status: string;
        created_at: string;
    }[];
    total: number;
};
export function Automation() {
    const auth = useAuth();
    if (auth.session?.user.role_code !== 'administrator' || !auth.can('settings.manage'))
        return <ErrorBox message="Administrator settings permission is required."/>;
    return <AutomationAdmin />;
}
function AutomationAdmin() {
 const [page,setPage]=useState(0),[revision,setRevision]=useState(0),[tab,setTab]=useState(()=>new URLSearchParams(window.location.search).get('tab')==='setup'?'Setup Guide':'Overview'),result=useLoad<Data>('automation?page='+page,revision),action=useAction();
 return <><Head title="Automation" description="Workflow Automation and AI Automation, setup and execution outcomes."><button onClick={()=>setRevision(v=>v+1)}>Refresh</button><button className="primary" onClick={()=>setTab('Setup Guide')}>Configure Automation</button></Head>
 <div className="automation-tabs" role="tablist" aria-label="Automation">{['Overview','Workflows','Setup Guide','Execution History'].map(name=><button key={name} role="tab" aria-selected={tab===name} aria-controls={'automation-'+name.replaceAll(' ','-')} id={'automation-tab-'+name.replaceAll(' ','-')} onClick={()=>setTab(name)}>{name}</button>)}</div>
 <ErrorBox message={result.error}/>{result.loading&&<Loading/>}{result.data&&<>
 <section role="tabpanel" id="automation-Overview" aria-labelledby="automation-tab-Overview" hidden={tab!=='Overview'}><AutomationReadiness settings={result.data.settings} health={result.data.health} onSetup={()=>setTab('Setup Guide')}/><Panel title="Integration Status"><div className="integration-status-grid">{[['Automation',result.data.settings.enabled?'Enabled':'Disabled'],['Signed Delivery',label(result.data.health.live_connection)],['Signing Key',result.data.health.signing_configured?'Configured':'Missing'],['Last Delivery',result.data.health.last_delivery?date(result.data.health.last_delivery):'Not Available']].map(([title,value])=><div className="integration-status-card" key={title}><small>{title}</small><strong>{value}</strong></div>)}</div><div className="actions">{Object.entries(result.data.settings.workflows).map(([key,value])=><span key={key}>{label(key)} <Badge value={value?'enabled':'disabled'}/></span>)}</div><small>Workflow switches reflect TicketFlow configuration; remote activation is not inferred.</small><p>Pending: {result.data.counts.pending||0} · Delivering: {result.data.counts.delivering||0} · Failed: {result.data.counts.failed||0}</p><button onClick={() => setRevision(v => v + 1)}>Refresh</button></Panel><p className="subtle">Workflow Automation handles routing and configured notifications. AI Automation provides analysis and drafts for human review. Connection and remote activation remain unverified until checked.</p></section>
 <section role="tabpanel" id="automation-Workflows" aria-labelledby="automation-tab-Workflows" hidden={tab!=='Workflows'}><WorkflowCatalog rows={result.data.catalog||[]} onSetup={()=>setTab('Setup Guide')}/></section>
 <section role="tabpanel" id="automation-Setup-Guide" aria-labelledby="automation-tab-Setup-Guide" hidden={tab!=='Setup Guide'}><AutomationGuide/><Configuration health={result.data.health} settings={result.data.settings} saved={() => setRevision(v => v + 1)}/><TelegramSetup settings={result.data.settings} refreshed={()=>setRevision(v=>v+1)}/></section>
 <section role="tabpanel" id="automation-Execution-History" aria-labelledby="automation-tab-Execution-History" hidden={tab!=='Execution History'}><Panel title="Outbox Events"><ErrorBox message={action.error}/><div className="table-wrap"><table><thead><tr><th>Event</th><th>Workflow</th><th>Status</th><th>Attempts</th><th>Result</th><th /></tr></thead><tbody>{!result.data.events.length&&<tr><td colSpan={6}><p className="empty">No automation events yet. Eligible ticket events appear here after automation is enabled.</p></td></tr>}{result.data.events.map(e => <tr key={e.id}><td>{label(e.type)}</td><td>{label(e.workflow)}</td><td><Badge value={e.status}/></td><td>{e.attempts}</td><td>{label(e.last_result)}</td><td>{e.status === 'failed' && e.attempts < 10 && ['temporary_network_failure', 'attempt_limit'].includes(e.last_result || '') && <button disabled={action.busy} onClick={() => void action.run(async () => { await api(`automation/events/${e.id}/retry`, 'POST', {}); setRevision(v => v + 1); })}>Retry Eligible Delivery</button>}</td></tr>)}</tbody></table></div><div className="actions"><button disabled={!page} onClick={() => setPage(v => v - 1)}>Previous</button><span>Page {page + 1}</span><button disabled={(page + 1) * 25 >= result.data.total && result.data.executions.length < 25 && result.data.actions.length < 25} onClick={() => setPage(v => v + 1)}>Next</button></div></Panel><Disclosure title="Execution History"><div className="table-wrap"><table><thead><tr><th>Workflow</th><th>Outcome</th><th>Attempt</th><th>Time</th></tr></thead><tbody>{result.data.executions.map(e => <tr key={e.id}><td>{label(e.workflow)}</td><td>{label(e.status)}</td><td>{e.attempt}</td><td>{date(e.created_at)}</td></tr>)}</tbody></table></div>{!result.data.executions.length && <p>No recorded executions.</p>}<h3>Durable Mutation / Telegram Claims</h3>{result.data.actions.map(a => <p key={a.id}>{label(a.status)} · {date(a.created_at)}</p>)}<small>Dispatching or ambiguous Telegram claims are never sent again automatically. Verify delivery externally before taking manual action.</small></Disclosure></section>
 </>}</>;
}


function AutomationGuide(){return <Disclosure title="Setup, Workflows & Troubleshooting"><p>AI setup: import workflows 06–10 into the dedicated n8n instance on port 5689, assign workflow 05 as their error workflow, configure existing signing credentials and Docker-reachable Laravel/Ollama URLs, then activate the AI production webhooks. Reuse installed Ollama and qwen2.5:7b. Enable local AI and required features in AI Configuration and run the scheduler. Verify a synthetic summary through callback and persistence. Telegram is not required.</p><div className="automation-guide">{[["Workflow Automation vs. AI Automation","External automation uses n8n for routing, critical-ticket alerts, SLA escalation and daily summaries. Local AI uses separate workflows 06–10 with Ollama for ticket analysis and drafts. Enable AI in AI Configuration independently of Telegram."],["Requirements & Setup","Use the dedicated TicketFlow n8n instance at http://127.0.0.1:5689. Preserve the shared instance on 5678. Start Docker Desktop, then run: docker compose --project-directory automation up -d. Configure matching signing credentials securely in the ignored Laravel and automation environment files; never paste keys into workflow nodes. Run the Laravel scheduler with: .\\scripts\\php.ps1 php backend/artisan schedule:work."],["Import & Enable Workflows","Import workflow 05 (error handler), then 01–04, and select 05 as their error workflow in n8n Settings. Configure production webhook URLs, signing and network access. Activate only the workflows you need. In TicketFlow configuration, enable the matching workflow switch and confirm readiness before enabling external automation globally. Telegram workflows require a bot credential in n8n plus an enabled, approved destination in TicketFlow. Leave Telegram disabled until credentials and destinations are ready."],["01 · Ticket Routing","Assigns eligible tickets using administrator-defined routing rules. Configure compatible categories, teams and support agents in Routing Rules, activate workflow 01 in n8n, then enable Routing. Laravel validates the assignment; existing permissions still apply."],["02 · Critical Ticket Alerts","Sends critical-ticket notifications to approved Telegram destinations. Configure the Telegram credential in n8n and select Critical for the approved destination. Activate workflow 02, then enable Critical alerts."],["03 · SLA Escalation","Delivers SLA approaching/breach notifications. Enable reviewed SLA policies and escalation thresholds, run the scheduler, configure an approved SLA destination and activate workflow 03 before enabling SLA automation. Business calendars and pauses remain controlled by Laravel."],["04 · Daily Summary","Sends a scheduled ticket summary to approved Telegram destinations. Set the daily time (Asia/Manila), configure a Daily destination, activate workflow 04 and enable Daily. The scheduler checks the configured schedule."],["05 · Error Handler","Records workflow failures and execution context. Activate the error workflow and select it in the Settings of every imported workflow. Review Execution History and Outbox Events for actual outcomes."],["Connection Testing","Endpoint checks do not prove signed workflow delivery. In PowerShell, run: Invoke-RestMethod http://127.0.0.1:5689/healthz. Verify Laravel /api/v1/health from inside the dedicated n8n container using the configured Docker-reachable API URL. Refresh Integration Status to inspect signing configuration and last delivery. For a full test, use a synthetic ticket with Routing only; confirm its signed dispatch, workflow execution and callback in history. Do not test Telegram until messaging is explicitly intended."],["Troubleshooting","No events: check global enablement, readiness, matching workflow switches and the scheduler. Connection failures: verify Docker networking; container localhost is not Windows localhost. Use the configured Docker-reachable Laravel listener, never expose the API broadly. Authorization failures: compare signing key IDs and timestamps without printing secrets. Missing executions: activate production webhooks, not webhook-test URLs, and configure error references. Review failed events before using eligible Retry; ambiguous deliveries must not be resent blindly. For AI failures, use AI Configuration and verify local Ollama/model availability separately."]].map(([title,body])=><section key={title}><h3>{title}</h3><p>{body}</p></section>)}</div></Disclosure>;}

function WorkflowCatalog({rows,onSetup}:{rows:Workflow[];onSetup:()=>void}) {
 const [kind,setKind]=useState('external');
 return <Panel title="Implemented Workflows"><div className="workspace-tabs" role="group" aria-label="Workflow Category">{['external','ai'].map(value=><button key={value} aria-pressed={kind===value} onClick={()=>setKind(value)}>{value==='external'?'↔ Workflow Automation':'✧ AI Automation'}</button>)}</div><p className="subtle">TicketFlow configuration is shown below. Verify production activation in the dedicated n8n instance.</p><div className="workflow-catalog">{rows.filter(row=>row.kind===kind).map(row=><article className="workflow-card" key={row.number}><header><span className="workflow-number">{row.number}</span><span aria-hidden="true">{row.kind==='ai'?'✧':'↔'}</span><h3>{row.name}</h3></header><p>{row.action}</p><span className={'badge '+(row.configuration.startsWith('Enabled')?'active':row.configuration.startsWith('Disabled')?'inactive':'pending')}>{row.configuration}</span><dl><dt>Trigger</dt><dd>{row.trigger}</dd></dl>{row.kind==='ai'?<Link className="button" to="/ai-settings">Configure AI</Link>:<button onClick={onSetup}>Configure Workflow</button>}<Disclosure title="Setup & Requirements"><p>{row.requirements}</p><ol className="setup-steps">{row.setup?.map((step,index)=><li key={index}>{step}</li>)}</ol>{row.example&&<aside className="help-example"><strong>Example</strong><p>{row.example}</p></aside>}<small>If blocked, check signing, production activation, scheduler, scope and the recorded execution error.</small></Disclosure><Disclosure title="Recent Execution History">{row.history.length?row.history.map(run=><div className="workflow-run" key={run.id}><Badge value={run.status}/><small>{date(run.created_at)}</small></div>):<p className="empty">No recent recorded executions. This does not confirm remote activation.</p>}</Disclosure></article>)}</div></Panel>;
}
function TelegramSetup({settings,refreshed}:{settings:Settings;refreshed:()=>void}) {
 const [destination,setDestination]=useState(''),[confirm,setConfirm]=useState(false),action=useAction();
 const eligible=(settings.destinations as {id:string;chat_id:string;enabled:boolean;approved:boolean}[]).filter(d=>d.enabled&&d.approved),selected=eligible.find(d=>d.id===destination);
 return <Panel title="Telegram Setup & Connection Test"><ol className="setup-steps"><li>In Telegram, open the verified <strong>@BotFather</strong>, send <code>/newbot</code>, choose a name and unique bot username. Store the token only in an n8n Telegram credential; never enter it in TicketFlow.</li><li>Open the bot and press Start. For a group, add the bot and allow it to send messages. Capture the numeric chat ID from an n8n Telegram Trigger on your own chat/group (send a message or mention the bot); remove that temporary trigger before production if it conflicts with an existing webhook.</li><li>In TicketFlow Workflow Configuration, add a destination with that chat ID, scope and workflow selections. Mark it enabled and approved only after checking the recipient.</li><li>Import the required workflows into n8n on port 5689, select your Telegram credential in every Telegram node, configure workflow 05 as the error handler, and activate the production workflows. Import and activate <code>11-telegram-connection-test.json</code> for the test below.</li><li>Choose an approved destination, review the confirmation, then send one synthetic test. A successful Telegram response confirms that message only, not every automation rule.</li></ol><div className="filters"><label>Approved Destination<select value={destination} disabled={action.busy} onChange={e=>{setDestination(e.target.value);setConfirm(false);}}><option value="">Choose Destination</option>{eligible.map(d=><option key={d.id} value={d.id}>{d.id} · {d.chat_id}</option>)}</select></label><button disabled={!selected||action.busy} onClick={()=>setConfirm(true)}>Test Telegram Message</button></div>{!eligible.length&&<p className="empty">Add an enabled, approved destination before testing. No credentials or messages are generated automatically.</p>}{confirm&&selected&&<section className="telegram-confirm" role="alertdialog" aria-modal="false" aria-label="Confirm Telegram Test"><h3>Send a real Telegram test message?</h3><p>One fixed synthetic message will be sent to <strong>{selected.id} · {selected.chat_id}</strong>. No ticket data is included. Check the recipient before confirming.</p><div className="actions"><button disabled={action.busy} onClick={()=>setConfirm(false)}>Cancel</button><button className="primary" disabled={action.busy} onClick={()=>void action.run(async()=>{setConfirm(false);const result=await api<{message:string}>('automation/telegram-test','POST',{destination_id:destination,confirmed:true,request_id:crypto.randomUUID()});action.setMessage(result.message);refreshed();})}>{action.busy?'Sending…':'Confirm & Send One Test'}</button></div></section>}<ErrorBox message={action.error}/>{action.message&&<p role="status">{action.message}</p>}<small>If delivery is uncertain, inspect the destination chat and execution history before requesting another test. No automatic send retries are used.</small></Panel>;
}

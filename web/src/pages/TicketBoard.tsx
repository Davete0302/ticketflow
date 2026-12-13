import { ticketAge } from '../format';
import { CategoryChip } from '../ui';
import { useRef, useState } from 'react';
import { Link } from 'react-router-dom';
import { api } from '../api';
import { useAuth } from '../auth';
import type { Detail, Ticket } from '../models';
import { date, label, statuses } from '../models';
import { Badge, ErrorBox } from '../ui';
import { SlaIndicator } from './SlaNotifications';
export const transitions: Record<string,string[]> = {open:['in_progress','pending','resolved','cancelled'],in_progress:['pending','resolved','cancelled'],pending:['open','in_progress','resolved','cancelled'],resolved:['closed','open'],closed:['open'],cancelled:['open']};
export function TicketBoard({tickets,total,changed,showTerminal=true}:{tickets:Ticket[];total:number;changed:()=>void;showTerminal?:boolean}) {
 const auth=useAuth(),lock=useRef(false),[busy,setBusy]=useState(false),[error,setError]=useState('');
 const possible=(t:Ticket)=>(transitions[t.status]||[]).filter(next=> next==='open'&&['resolved','closed','cancelled'].includes(t.status) ? (t.status==='resolved' && !!t.resolved_at && Date.now()-Date.parse(t.resolved_at)<=7*86400000 && (t.requester_id===auth.session?.user.id?auth.can('tickets.reply_own'):auth.can('tickets.update_status'))) || (['closed','cancelled'].includes(t.status)&&auth.session?.user.role_code==='administrator'&&auth.can('tickets.update_status')) : next==='resolved'?auth.can('tickets.resolve'):auth.can('tickets.update_status'));
 async function move(t:Ticket,next:string) {
 if(lock.current||!possible(t).includes(next))return;
 lock.current=true;setBusy(true);setError('');
 try {
 const detail=await api<Detail>('tickets/'+t.id);
 if(detail.ticket.version!==t.version)throw new Error('This ticket changed. Refresh the board before trying again.');
 if(!detail.staff && !(t.status==='resolved'&&next==='open'&&t.requester_id===auth.session?.user.id))throw new Error('You do not have permission to change this ticket.');
 const required=['pending','resolved','cancelled'].includes(next)||next==='open'&&['resolved','closed','cancelled'].includes(t.status);
 const reason=window.prompt(required?'Enter a public reason or resolution summary (required).':'Add an optional public reason.', '');
 if(reason===null)return;
 if(required&&!reason.trim())throw new Error('A reason is required. No changes were saved.');
 if(reason.length>2000)throw new Error('Keep the reason within 2,000 characters.');
 if(!window.confirm('Move '+t.reference+' to '+label(next)+'?'))return;
 await api('tickets/'+t.id+'/transition','POST',{version:t.version,status:next,reason,awaiting_requester:true});changed();
 }catch(e){setError(e instanceof Error?e.message:'The status could not be changed. Refresh and try again.');}finally{lock.current=false;setBusy(false);}
 }
 return <>{busy&&<div className="board-saving" role="status">Saving status…</div>}<ErrorBox message={error}/><div className="ticket-board" tabIndex={0} role="region" aria-label="Ticket Board — scroll horizontally for all statuses">{statuses.filter(s=>showTerminal||!['closed','cancelled'].includes(s)).map(status=><section className={'board-column status-'+status} key={status} onDragOver={e=>{if(!busy)e.preventDefault();}} onDrop={e=>{e.preventDefault();const t=tickets.find(t=>t.id===e.dataTransfer.getData('text/plain'));if(t)void move(t,status);}}><header><h2>{label(status)}</h2><span>{tickets.filter(t=>t.status===status).length} loaded</span></header><div className="board-cards">{tickets.filter(t=>t.status===status).map(t=><article className={"board-card priority-"+t.priority} key={t.id} draggable={!busy&&possible(t).length>0} onDragStart={e=>e.dataTransfer.setData('text/plain',t.id)}><div className="actions"><small>{t.reference}</small><Badge value={t.priority}/></div><Link to={'/tickets/'+t.id}>{t.title}</Link><CategoryChip name={t.category_name}/><small>{label(t.type)} · Age {ticketAge(t.created_at)}</small><small>{t.assignee_name||t.team_name||'No Assignment'}</small><SlaIndicator sla={t.sla}/><small>Updated {date(t.updated_at)}</small>{possible(t).length>0&&<label>Change Status<select aria-label={'Change status for '+t.reference} value="" disabled={busy} onChange={e=>void move(t,e.target.value)}><option value="">Choose Status</option>{possible(t).map(s=><option key={s} value={s}>{label(s)}</option>)}</select></label>}</article>)}{!tickets.some(t=>t.status===status)&&<p className="empty">No loaded tickets.</p>}</div></section>)}</div></>;
}

const labels: Record<string,string> = {"day":"Daily","week":"Weekly","month":"Monthly","open":"Open","in_progress":"In Progress","pending_review":"Pending Review","awaiting_requester":"Awaiting Requester","internal_it":"Internal IT","customer_support":"Customer Support","support_agent":"Support Agent","critical":"Critical","first_response":"First Response","sla_breached":"SLA Breached","unassigned":"No Assignment","not_applicable":"Not Applicable","knowledge_base":"Knowledge Base","ai_enabled":"AI Enabled","not_configured":"Not Configured","category_id":"Category","summary":"Summary","routing":"Assignment","reply":"Suggested Reply"};
export const unavailable = 'Not Available';
const acronyms: Record<string,string> = {ai:'AI',sla:'SLA',it:'IT',api:'API',n8n:'n8n',ollama:'Ollama',mysql:'MySQL',usd:'USD'};
export const label = (value: unknown): string => value == null || value === '' ? unavailable : labels[String(value)] || String(value).split(/[_.\s]+/).map(w => acronyms[w.toLowerCase()] || (w.charAt(0).toUpperCase() + w.slice(1))).join(' ');
export const number = (value: number | null | undefined, digits = 0) => value == null || !Number.isFinite(value) ? unavailable : new Intl.NumberFormat('en-US', {maximumFractionDigits: digits, minimumFractionDigits: digits}).format(value);
export const percent = (v: number | null) => v == null ? unavailable : number(v, 1) + '%';
export const duration = (seconds: number | null) => { if(seconds == null || !Number.isFinite(seconds)) return unavailable; const m=Math.floor(Math.abs(seconds)/60), sign=seconds<0?'−':''; return sign+(m<60 ? m+'m' : Math.floor(m/60)+'h '+m%60+'m'); };
export const date = (value: string | null | undefined) => { if(!value) return unavailable; const d=new Date(value); if(Number.isNaN(d.getTime())) return unavailable; const day=new Intl.DateTimeFormat('en-GB',{day:'numeric',month:'short',year:'numeric'}).format(d); const time=new Intl.DateTimeFormat('en-US',{hour:'2-digit',minute:'2-digit',hour12:true}).format(d); return day+', '+time; };
export const hidden = (key: string) => key === 'id' || ['token','access_token','authorization','request_id'].includes(key) || key.endsWith('_id') || /password|secret|signature|payload|settings/.test(key);
export function displayValue(key: string, value: unknown): string {
 if(value == null || value === '') return unavailable;
 if(typeof value === 'boolean') return value ? 'Yes' : 'No';
 if(key.endsWith('_at')) return date(String(value));
 if(typeof value === 'number') {
 if(key.includes('percent')) return percent(value);
 if(key.endsWith('_hours')) return duration(value*3600);
 if(key.endsWith('_seconds')) return duration(value);
 if(key.endsWith('_ms')) return number(value)+' ms';
 if(key.includes('cost') || key.includes('budget')) return 'USD '+number(value,4);
 return number(value,Number.isInteger(value)?0:2);
 }
 if(['ticket_type','sentiment','status','review_status','priority','role','role_code','type','operation','visibility','workflow','last_result','live_connection'].includes(key)) return label(value);
 return String(value);
}

export const activity = (text: string) => text.replace(/^(open|in_progress|pending|resolved|closed|cancelled) → (open|in_progress|pending|resolved|closed|cancelled)(?=:|$)/,(_,from,to)=>label(from)+' → '+label(to));

export const ticketAge=(created:string)=>{const m=Math.max(0,Math.floor((Date.now()-new Date(created).getTime())/60000));if(!Number.isFinite(m))return unavailable;const h=Math.floor(m/60);return h>=24?Math.floor(h/24)+'d '+h%24+'h':h>0?h+'h '+m%60+'m':m+'m';};

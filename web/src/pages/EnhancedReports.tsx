import { percent, duration } from '../format';
import { Kpi, Distribution, Trend, palette } from '../analytics';
import { number } from '../format';
import { ErrorBox, Loading, Panel, useLoad } from '../ui';
interface Metric {
    required_cycles: number;
    completed: number;
    compliant_completed: number;
    breached_completed: number;
    ongoing: number;
    stopped_incomplete: number;
    breached_obligations: number;
    average_business_hours: number | null;
    compliance_percent: number | null;
}
interface Group {
    label: string;
    count: number;
}
interface Agent {
    id: string | null;
    name: string;
    currently_assigned_tickets: number;
    current_unresolved_workload: number;
    assigned_tickets_with_sla_breaches: number;
    recorded_resolution_events: number;
    tickets_resolved_by_recorded_actor: number;
    average_business_resolution_hours_for_current_assignment: number | null;
    resolution_samples_for_current_assignment: number;
}
export interface EnhancedReport {
    definitions: Record<string, string>;
    cohort_tickets: number;
    tickets_with_tracked_cycles: number;
    tickets_without_tracked_cycles: number;
    tracked_cycles: number;
    untracked_cycles: number;
    response: Metric;
    resolution: Metric;
    breached_tickets: number;
    overdue_open_tickets: number;
    untracked_open_tickets: number;
    pending_tickets: number;
    reopened_tickets: number;
    current_backlog: number;
    aging: Group[];
    created: Group[];
    resolved: {
        label: string;
        resolved_cycles: number;
        resolved_tickets: number;
    }[];
    types: Group[];
    agents: Agent[];
    backlog_history_reason: string;
    resolver_average_reason: string;
}
export function EnhancedReports({filters,tab,revision=0}:{filters:string;tab:string;revision?:number}) {
 const state=useLoad<EnhancedReport>('reports/enhanced?'+filters,revision),d=state.data;
 return <><ErrorBox message={state.error}/>{state.loading&&<Loading/>}{d&&<>
 {tab==='Overview'&&<div className="analytics-kpis"><Kpi title="Overdue Tickets" value={number(d.overdue_open_tickets)} color={palette[5]} icon="!"/><Kpi title="SLA Coverage" value={d.cohort_tickets?percent(d.tickets_with_tracked_cycles/d.cohort_tickets*100):'Not Available'} color={palette[1]} note="Tickets with tracked cycles / creation cohort"/></div>}
 {tab==='SLA Performance'&&(d.tracked_cycles===0?<Panel title="No Tracked SLA Cycles"><p>This scope has no tracked SLA cycles. Compliance is not available.</p><small>{number(d.untracked_cycles)} untracked cycles</small></Panel>:<><div className="analytics-kpis"><Kpi title="Tracked Cycles" value={number(d.tracked_cycles)} color={palette[0]}/><Kpi title="Untracked Cycles" value={number(d.untracked_cycles)} color={palette[4]}/></div><div className="analytics-grid">{(['response','resolution'] as const).map(key=>{const m=d[key];return <Panel key={key} title={key==='response'?'First Response Compliance':'Resolution Compliance'}><div className="compliance-value" style={{color:m.compliance_percent===null?undefined:m.compliance_percent>=90?palette[3]:palette[2]}}>{percent(m.compliance_percent)}</div><dl className="metric-facts"><div><dt>Completed Obligations</dt><dd>{number(m.completed)}</dd></div><div><dt>Breached Obligations</dt><dd>{number(m.breached_obligations)}</dd></div><div><dt>Ongoing</dt><dd>{number(m.ongoing)}</dd></div><div><dt>Stopped Incomplete</dt><dd>{number(m.stopped_incomplete)}</dd></div><div><dt>Average Business Time</dt><dd>{duration(m.average_business_hours===null?null:m.average_business_hours*3600)}</dd></div></dl></Panel>;})}</div></>)}
 {tab==='Ticket Trends'&&<><Trend created={d.created} resolved={d.resolved.map(g=>({label:g.label,count:g.resolved_tickets}))}/><div className="analytics-grid"><Distribution title="Ticket Aging · Calendar Days" groups={d.aging}/><Distribution title="Ticket Types" groups={d.types}/></div></>}
 {tab==='Agent Performance'&&<Panel title="Agent Workload and Resolution Activity"><div className="table-wrap"><table><thead><tr>{['Agent','Assigned','Unresolved','SLA Breaches','Resolution Events','Tickets Resolved as Actor','Avg. Business Time · Current Ownership'].map(t=><th key={t}>{t}</th>)}</tr></thead><tbody>{d.agents.map(a=><tr key={a.id||'none'}><td>{a.name}</td><td>{number(a.currently_assigned_tickets)}</td><td>{number(a.current_unresolved_workload)}</td><td>{number(a.assigned_tickets_with_sla_breaches)}</td><td>{number(a.recorded_resolution_events)}</td><td>{number(a.tickets_resolved_by_recorded_actor)}</td><td>{duration(a.average_business_resolution_hours_for_current_assignment===null?null:a.average_business_resolution_hours_for_current_assignment*3600)}<small>{number(a.resolution_samples_for_current_assignment)} samples</small></td></tr>)}</tbody></table>{!d.agents.length&&<p className="empty">No staff-scoped agent data for these filters.</p>}</div></Panel>}
 <details className="metric-definitions"><summary>About These Metrics</summary>{Object.entries(d.definitions).map(([key,value])=><p key={key}>{value}</p>)}<p>{d.backlog_history_reason}</p><p>{d.resolver_average_reason}</p><p>Current assignment describes ownership, not historical blame. Resolution events and distinct ticket counts use recorded actors. Averages shown here apply to current ownership, not per-resolver performance.</p></details>
 </>}</>;
}

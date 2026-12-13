export type Role = 'administrator' | 'support_agent' | 'employee' | 'customer';
export interface User {
    team_names?: string[];
    id: string;
    name: string;
    username: string;
    email: string | null;
    role_code: Role;
    active: boolean;
    must_change_password: boolean;
}
export interface Session {
    user: User;
    permissions: string[];
    team_ids: string[];
}
export interface Person {
    id: string;
    name: string;
    role: string;
}
export interface Category {
    id: string;
    name: string;
    ticket_type: string;
    active: boolean | number;
    default_team_id: string | null;
}
export interface Team {
    id: string;
    name: string;
    active: boolean | number;
    members: string[];
}
export interface Options {
    categories: Category[];
    people: Person[];
    staff: Person[];
    teams: Pick<Team, 'id' | 'name'>[];
    members: Record<string, string[]>;
}
export interface Ticket {
    sla?: SlaStatus;
    id: string;
    reference: string;
    title: string;
    description: string;
    type: string;
    category_id: string;
    priority: string;
    status: string;
    requester_id: string;
    creator_id: string;
    assignee_id: string | null;
    team_id: string | null;
    version: number;
    created_at: string;
    updated_at: string;
    resolved_at: string | null;
    category_name: string;
    requester_name: string;
    creator_name: string;
    assignee_name: string | null;
    team_name: string | null;
}
export interface Comment {
    id: string;
    author_name: string;
    body: string;
    visibility: string;
    created_at: string;
}
export interface Attachment {
    id: string;
    original_name: string;
    visibility: string;
    mime_type: string;
    byte_size: number;
    comment_id: string | null;
}
export interface Activity {
    id?: string;
    ticket_id?: string;
    description: string;
    actor_name: string | null;
    visibility?: string;
    occurred_at: string;
}
export interface Detail {
    ticket: Ticket;
    comments: Comment[];
    activity: Activity[];
    attachments: Attachment[];
    staff: boolean;
    pending_resume_status: string | null;
}
export interface Group {
    label: string;
    count: number;
}
export interface Report {
    total: number;
    unassigned: number;
    status: Group[];
    priority: Group[];
    categories: Group[];
    created: Group[];
    resolved: Group[];
    workload: Group[];
    average_hours: number | null;
    resolution_samples: number;
    recent: Activity[];
}
export interface AdminData {
    categories: Category[];
    teams: Team[];
    staff: Person[];
}
export const statuses = ['open', 'in_progress', 'pending', 'resolved', 'closed', 'cancelled'];
export const priorities = ['low', 'medium', 'high', 'critical'];
export const types = ['internal_it', 'customer_support'];
export const roles: Role[] = ['administrator', 'support_agent', 'employee', 'customer'];
export { label, date } from './format';
export interface SlaMetric {
    required: boolean;
    due_at: string | null;
    completed_at: string | null;
    completed: boolean;
    stopped: boolean;
    paused: boolean;
    target_minutes: number;
    elapsed_business_seconds: number;
    remaining_business_seconds: number;
    overdue_business_seconds: number;
    breached: boolean;
    breached_at: string | null;
}
export interface SlaStatus {
    tracked: boolean;
    cycle?: number;
    reason?: string;
    policy_name?: string;
    policy_revision?: number;
    timezone?: string;
    response?: SlaMetric;
    resolution?: SlaMetric;
}

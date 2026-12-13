import { SectionNavigation, administrationPaths, integrationPaths } from './SectionNavigation';
import { WorkspaceSidebar } from './Sidebar';
import { Help } from './pages/Help';
import { AiKnowledge, AiSettings } from './pages/Ai';
import { Automation } from './pages/Automation';
import { KnowledgeList, KnowledgeDetail, KnowledgeEditor, KnowledgeCategories } from './pages/Knowledge';
import { Notifications, NotificationBell, SlaPolicies } from './pages/SlaNotifications';
import { BrowserRouter, Navigate, NavLink, Outlet, Route, Routes, Link, useLocation } from 'react-router-dom';
import { useState } from 'react';
import { AuthProvider, useAuth } from './auth';
import { ErrorBox, Submit, ActionForm } from './ui';
import { Dashboard, Reports, Profile } from './pages/Workspace';
import { TicketList, TicketEditor, TicketDetail } from './pages/Tickets';
import { Administration } from './pages/Administration';
import { label } from './models';
function Login() {
    const auth = useAuth(), [identity, setIdentity] = useState(''), [password, setPassword] = useState(''), [busy, setBusy] = useState(false), [error, setError] = useState('');
    return <div className="login-page"><div className="login-story"><Link className="brand" to="/"><img className="brand-icon" src="/branding/ticketflow-mark.svg" alt="" width="36" height="36" />TicketFlow</Link><div><div className="eyebrow">A clearer way to support</div><h1>Good support.<br />Less friction.</h1><p>One focused workspace for your team, your requests, and every step toward resolution.</p></div><small>Connected service desk · Laravel API</small></div><main className="login-form"><div className="login-brand"><img src="/branding/ticketflow-mark.svg" alt="" width="44" height="44" /><strong>TicketFlow</strong></div><div className="eyebrow">Welcome back</div><h1>Sign In To Your Workspace</h1><p>Your access follows your account’s role and permissions.</p><ErrorBox message={error}/>{auth.notice && <p role="status">{auth.notice}</p>}<ActionForm action={() => {
            if (busy)
                return;
            setBusy(true);
            setError('');
            void auth.login(identity, password).catch(error => setError(error.message)).finally(() => { setPassword(''); setBusy(false); });
        }}><label>Username Or Email<input autoComplete="username" required maxLength={255} value={identity} onChange={e => setIdentity(e.target.value)}/></label><label>Password<input type="password" autoComplete="current-password" required value={password} onChange={e => setPassword(e.target.value)}/></label><Submit busy={busy}>Sign in →</Submit></ActionForm><small>For your security, reloading this page requires sign-in. No token is saved in browser storage.</small></main></div>;
}
function Guard() {
    const { session } = useAuth(), location = useLocation();
    if (!session)
        return <Login />;
    if (session.user.must_change_password && location.pathname !== '/settings')
        return <Navigate to="/settings" replace/>;
    return <Shell />;
}
function Shell() { const shellLocation=useLocation(); const section=administrationPaths.includes(shellLocation.pathname)?'administration':integrationPaths.includes(shellLocation.pathname)?'integrations':'workspace'; const auth = useAuth(), [open, setOpen] = useState(false), user = auth.session!.user; return <div className="app-shell"><WorkspaceSidebar open={open} onClose={()=>setOpen(false)}/><div className="main-shell"><header className="topbar"><button className="mobile-menu" aria-label="Open Navigation" aria-expanded={open} aria-controls="workspace-navigation" onClick={() => setOpen(!open)}>☰</button><span className="topbar-caption">TicketFlow <span>/</span> Service desk</span><div className="actions">{!user.must_change_password && <NotificationBell />}</div></header><main className="content" data-section={section} key={JSON.stringify([user.id, user.role_code, auth.session!.permissions, auth.session!.team_ids, user.must_change_password])}><SectionNavigation/><Outlet /></main><footer className="footer">TicketFlow <span>Connected to your organization’s service desk</span></footer></div></div>; }
export default function App() { return <BrowserRouter><AuthProvider><Routes><Route element={<Guard />}><Route index element={<Dashboard />}/><Route path="knowledge" element={<KnowledgeList />}/><Route path="knowledge/new" element={<KnowledgeEditor />}/><Route path="knowledge/categories" element={<KnowledgeCategories />}/><Route path="knowledge/:id" element={<KnowledgeDetail />}/><Route path="knowledge/:id/edit" element={<KnowledgeEditor />}/><Route path="tickets" element={<TicketList />}/><Route path="tickets/new" element={<TicketEditor />}/><Route path="tickets/:id" element={<TicketDetail />}/><Route path="tickets/:id/edit" element={<TicketEditor />}/><Route path="reports" element={<Reports />}/><Route path="notifications" element={<Notifications />}/><Route path="sla-policies" element={<SlaPolicies />}/><Route path="ai-assistant" element={<AiKnowledge />}/><Route path="ai-settings" element={<AiSettings />}/><Route path="automation" element={<Automation />}/><Route path="administration" element={<Administration />}/><Route path="help" element={<Help />}/><Route path="settings" element={<Profile />}/><Route path="*" element={<section><h1>Page Not Found</h1><NavLink to="/">Return to overview</NavLink></section>}/></Route></Routes></AuthProvider></BrowserRouter>; }

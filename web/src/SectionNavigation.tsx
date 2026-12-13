import { useEffect } from 'react';
import { Link, useLocation } from 'react-router-dom';
import { useAuth } from './auth';
export const administrationPaths=['/administration','/sla-policies'];
export const integrationPaths=['/automation','/automation-settings','/ai-settings'];
export function storedSection(key:string,fallback:string){try{return localStorage.getItem(key)||fallback;}catch{return fallback;}}
export function adminDestination(users:boolean,settings:boolean){const remembered=storedSection('ticketflow.administration','users');const section=(remembered==='users'&&users)||(settings&&['teams','categories','sla'].includes(remembered))?remembered:users?'users':'teams';return section==='sla'?'/sla-policies':'/administration?section='+section;}
export function SectionNavigation(){
 const auth=useAuth(),location=useLocation(),admin=auth.session?.user.role_code==='administrator';
 const isAdmin=administrationPaths.includes(location.pathname),isIntegration=integrationPaths.includes(location.pathname);
 const available=[...(admin&&auth.can('users.manage')?[['users','Users','/administration?section=users']]:[]),...(admin&&auth.can('settings.manage')?[['teams','Teams','/administration?section=teams'],['categories','Categories','/administration?section=categories'],['sla','SLA Policies','/sla-policies']]:[])];
 const requested=location.pathname==='/sla-policies'?'sla':new URLSearchParams(location.search).get('section')||storedSection('ticketflow.administration',available[0]?.[0]||'users');
 const selected=isAdmin?(available.some(row=>row[0]===requested)?requested:available[0]?.[0]):location.pathname==='/ai-settings'?'ai':'automation';
 useEffect(()=>{try{if(isAdmin&&selected)localStorage.setItem('ticketflow.administration',selected);else if(isIntegration)localStorage.setItem('ticketflow.integrations',selected);}catch{/* Optional preferences. */}},[isAdmin,isIntegration,selected]);
 if(!isAdmin&&!isIntegration)return null;
 const rows=isAdmin?available:admin&&auth.can('settings.manage')?[['automation','Automation','/automation'],['ai','AI Configuration','/ai-settings']]:[];
 if(!rows.length)return null;
 return <section className="section-navigation"><div className="section-heading"><h1>{isAdmin?'Administration':'Integrations'}</h1><p>{isAdmin?'People, teams and service desk policies.':'Workflow Automation and AI configuration.'}</p></div><nav className="section-tabs" aria-label={isAdmin?'Administration':'Integrations'}>{rows.map(([key,title,path])=><Link key={key} to={path} aria-current={selected===key?'page':undefined}>{title}</Link>)}</nav></section>;
}

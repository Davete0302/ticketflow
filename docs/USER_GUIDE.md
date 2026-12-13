# User guide

Current source behavior, reviewed **13 December 2026**. Both applications include **Help & User Guide**, a searchable role/category help center with 26 numbered tutorials, examples, expandable FAQs and permission-aware screen shortcuts. Viewing another role's tutorial does not grant that role's access.

## Navigation and shared controls

Dashboard, Tickets, Knowledge Base and Notifications are direct destinations where mode/grants allow them. Reports remains available to authorized global, staff or own-ticket scopes. **Administration** is one entry with Users, Teams, Categories and server SLA Policies tabs. **Integrations** is one entry with Automation and AI Configuration tabs. Existing deep routes remain supported, and allowed sidebar/Administration selections are remembered. Help/account controls are pinned at the bottom; the collapsed sidebar is an icon rail with tooltips. Narrow screens use deliberate wrapping/cards rather than clipped desktop controls.

Tickets has one compact desktop toolbar: requester scope, reference/title search, **Filter & Sort**, Board/List. The modal stages changes: Apply commits, Reset clears its draft, Cancel preserves the active view. Closed/Cancelled column visibility is in that modal; all columns are included by default. Pagination is a small floating bottom-center pill with previous/page/next, not a full-width count/footer row. Board counters describe the loaded page, not all report/database results.

## Customers: access and support requests

1. Obtain the actual organization HTTPS web URL and an administrator-created **Customer** account. There is no public signup or public reset-email flow.
2. Use the approved network/VPN if the deployment is private. `localhost`/`127.0.0.1` on your computer/phone does not point at the organization's server. The development project does not publish itself automatically.
3. Sign in; change a temporary password when prompted. A supplied Flutter client can use Server Mode with the administrator's correct reachable API origin; installation/distribution is an operator responsibility.
4. Open Tickets → Create Ticket. Use the permitted Customer Support type, compatible category and available priority.
5. Describe expected/actual results, start time, impact and troubleshooting. Example: “Order history is blank since 09:15 in Chrome; signing out did not help.” Do not include passwords or unnecessary personal data.
6. Submit and retain the reference. Use permitted Conversation/Attachments upload controls, observing actual type/size errors. Redact screenshots before upload.
7. Follow My Tickets/notifications and public conversation. Explicitly send replies while active; staff-only notes are not visible.
8. Try the agent's fix. Acknowledge success in a public reply if the ticket is still active. If already resolved and working, leave it resolved. **There is no separate customer Confirm Resolution/Accept button; Close is a staff transition.**
9. If not fixed, use eligible Resolved→Open reopening within seven days and provide a reason. Otherwise ask support; Closed/Cancelled reopening is more restricted and terminal tickets do not offer the normal active composer.

## Employees: internal IT reporting

Sign in as Employee, create an **Internal IT** request for your own issue, choose a compatible category and describe affected equipment/software and business impact. Attach permitted evidence and follow My Tickets. Example: “Finance laptop cannot join Wi-Fi since 08:30; other devices work; restart/reconnect did not help.” Employee requester access does not grant staff notes, assignment controls or all departmental tickets.

## Support agents: triage and resolution

1. Review Assigned to Me/authorized active-team tickets; search/filter and use pagination as needed.
2. Read description, requester, category, priority, age, assignment and SLA before taking action.
3. Assign to an eligible active team/member when permitted. Kanban drag/status actions still enforce valid transitions, reasons and ticket versions.
4. Use public replies for requester communication; explicitly select internal-note mode for staff-only information. Confirm visibility before sending.
5. Move through supported states. Typical path: Open → In Progress → Pending → In Progress → Resolved → Closed. Pending, resolution, cancellation and reopen actions can require a reason. Waiting for the requester is distinguished from other Pending reasons for SLA.
6. Review response/resolution obligations separately. Business calendars, completed/stopped/not-required states and pauses affect interpretation. Untracked tickets have no inferred deadline.
7. Use AI Insights in the desktop sidebar/mobile collapsed section. Expand secondary evidence/history as needed. Approve only correct recommendation fields; assignment has its own confirmation. Use Draft fills the composer; edit and explicitly Send.
8. Handle a version-conflict warning by reviewing the latest ticket before retrying. Background updates are designed to preserve drafts; a live reconnect does not mean REST is unavailable.

## Administrators

- **Users:** searchable/filterable paginated responsive table/cards with identity, role/status, team membership and account actions. Create accounts privately; role assignment is a separate grant. Temporary/reset passwords require change at next sign-in; reset revokes tokens. Do not replace an account/database to recover a password.
- **Teams:** active status, member count/previews and a dedicated searchable Manage Members dialog. Select actual eligible support accounts; membership and stored grants jointly determine access. Retired references remain visible/preserved as appropriate.
- **Categories:** full-width desktop table, readable type/status, colored category chip/icon, actual default-team dropdown and edit actions. Do not type relationship IDs.
- **SLA Policies:** severity ordering Critical→High→Medium→Low→All, solid priority chips, response/resolution targets, scope, actual active/inactive counts and calendar/threshold editors. Review future-cycle effects before enabling; existing applied targets/calendar remain frozen.
- **Reports:** Overview, SLA, Ticket Trends and Agent views with supported scope filters/exports. Page-local board totals and full scoped report counts can differ. Respect labels on detailed grouping controls.
- **Integrations:** Automation has Overview, Workflows, Setup Guide and Execution History. AI Configuration controls the separate model/features/limits/usage path. Connection checks, configuration readiness and actual operation results are different evidence.

## Knowledge Base

Search readable articles by symptom/product and category; staff can filter permitted states. Authorized agents/administrators create/edit articles, choose available category/visibility, publish, unpublish or archive, inspect revisions and manage categories where allowed. Readers give helpful/not-helpful feedback where offered. Draft/internal visibility and AI retrieval are permission-controlled. Revision inspection is not an advertised automatic revision restore.

## Notifications, dashboard and reports

In Server Mode, use the notification bell or Notifications page. **All / Unread** filters separate outstanding items; unread cards use a tinted surface, bold title and dot, while read items remain neutral. Follow the ticket link/reference to the permitted resource and use the available read/Mark All As Read actions. Notification links still enforce current permissions; they do not grant access to retired or otherwise unauthorized records. Local Mode has no server notification feed.

Dashboard summarizes the current authorized scope, with recent tickets/activity and priority/category distributions. Reports provides scoped Overview, SLA, Ticket Trends and Agent views and available CSV exports. Select the actual range/type/team/agent controls offered for that report. Four priority levels remain visible even when zero, with counts/percentages; category colors are stable. Board column counts describe only loaded tickets and can differ from full report totals. Server business-hours SLA compliance must not be confused with simple elapsed-resolution measures in local reports.

## AI and automation

AI can analyze/classify, summarize, draft styled replies, answer Knowledge Base questions and recommend eligible routing; Similar/related-ticket functionality remains permission/feature-dependent. It can be wrong or lack sufficient evidence. Automatic local analysis covers eligible new tickets, not bulk historical processing or automatic approval. Review stale-source warnings before applying anything.

Workflow Automation handles rule routing, approved critical/SLA Telegram alerts and daily summaries. Local AI uses separate n8n/Ollama workflows and does not require Telegram. Every supplied workflow has in-app purpose/trigger/action/requirements/setup/examples; remote activation is not inferred from a switch. Use [installation](INSTALLATION.md#7-dedicated-n8n-and-workflows) and [configuration](CONFIGURATION.md) for exact setup.

Telegram setup needs a bot, private n8n credential, correct numeric Chat ID, approved destination/scope, intended workflow activation and explicit enablement. A local-only Telegram Trigger cannot receive a Telegram webhook without a controlled reachable HTTPS route; see the installation guide's local polling alternative. Test Telegram Message requires imported/activated workflow 11 and explicit recipient confirmation. It is a real one-message send, not a harmless page-load health probe.

## Limitations and recovery

No automatic Local/Server sync, email-to-ticket ingestion, public registration/reset email, arbitrary custom-role designer, public hosting wizard or customer acceptance button is supplied by the current paths. Remote client access requires a real deployment. Server backup is an operator task; local restore uses validated packages only when enabled/safe. Account reset and backup procedures are in [Operations](OPERATIONS.md). Latest native/browser layout changes remain unverified as a complete release.

# Implemented features, modes and permissions

Source baseline: **13 December 2026**. “Implemented” means a code path exists. Configuration, service availability, authorization and verification are separate; consult [VERIFICATION](VERIFICATION.md).

## Mode matrix

| Capability | Flutter Local SQLite | Flutter Server / React |
|---|---|---|
| Fixed-role accounts, login, temporary-password changes | Local accounts/session | Laravel accounts + Sanctum |
| Tickets, compatible categories, assignment, comments, internal notes, attachments, activity | Local services/files | Shared MySQL/private server files |
| Dashboard, scoped reports, available CSV exports | Local data | Authorized server scope |
| Board/List, scope/search/filter modal, column scrolling, floating pagination | Implemented | Implemented |
| Users/Teams/Categories administration | Local permissions | Server permissions |
| Configurable SLA policies/calendars/escalation | Not the server policy engine; local lifecycle/pause foundation exists | Implemented |
| Knowledge Base lifecycle, revisions, feedback | Server-only | Implemented |
| In-app notifications and Reverb | No server live channel | Implemented |
| n8n Workflow Automation, Telegram | Not available | Optional, explicit setup/enablement |
| Ollama AI, recommendations, Knowledge Base Q&A | Not available | Optional, independent of Telegram |
| Backup/restore UI | Guarded local package/generation workflow | Server backups are operator-managed |
| Public signup / reset-by-email / automatic public hosting | Not implemented | Not implemented |
| Automatic Local/Server synchronization | Not implemented | Not implemented |

## Roles and actual grants

Role defaults are in `backend/app/Services/Access.php`; existing database grants can differ. Server role defaults:

- **Administrator:** all implemented permissions listed below; administrative actions still require active account and the relevant grant.
- **Support Agent:** authorized assigned/active-team ticket view; own/internal creation, own replies, staff responses, assignment/status/resolve, edit/priority/category/internal notes, on-behalf creation, profile edit, KB read/write and AI use.
- **Employee:** own Internal IT requests, own-ticket view/replies, profile edit, KB read and AI use.
- **Customer:** own Customer Support requests, own-ticket view/replies, profile edit, KB read and AI use.

| Permission codes | Protected behavior |
|---|---|
| `users.manage`, `roles.assign` | Account administration and fixed-role assignment respectively |
| `settings.manage` | Administrative configuration; some team changes also require user management |
| `tickets.view_all`, `tickets.view_authorized`, `tickets.view_own` | Global, staff-authorized and requester scopes; Reports also respects authorized scope |
| `tickets.create_internal`, `tickets.create_customer`, `tickets.create_on_behalf` | Compatible request creation; on-behalf is a separate staff grant |
| `tickets.assign`, `tickets.respond`, `tickets.internal_notes` | Assignment, staff public responses and staff-only notes |
| `tickets.update_status`, `tickets.resolve`, `tickets.reply_own` | Valid transitions/resolution; own replies and eligible requester reopen |
| `tickets.edit`, `tickets.change_priority`, `tickets.change_category` | Protected metadata changes |
| `profile.edit` | Supported self-profile operations |
| `kb.read`, `kb.write`, `kb.manage` | Readable articles, authoring and management capabilities |
| `ai.use` | Authorized AI requests and results, also subject to enablement/limits |

There is no general custom-role designer, ordinary user deletion, default administrator password or separate customer acceptance workflow. The last active administrator is protected. Temporary/reset credentials and account deactivation affect sessions/tokens according to the owning authentication service.

## Ticket and administration features

Supported types are `internal_it` and `customer_support`; category labels display human-readable types. Priorities are Critical, High, Medium and Low. Statuses are Open, In Progress, Pending, Resolved, Closed and Cancelled. Normal transitions include Open→In Progress/Pending/Resolved/Cancelled, In Progress→Pending/Resolved/Cancelled, Pending→Open/In Progress/Resolved/Cancelled, Resolved→Closed/Open and restricted Closed/Cancelled→Open. Required reasons, permissions, version checks and the seven-day Resolved reopen window are server-enforced.

Administration uses a shared shell: searchable/filterable paginated account lists with avatars/role/status/team information; team counts/previews and searchable Manage Members; full-width category tables with actual relationship dropdowns; priority-severity-sorted SLA tables and calendar/threshold editors. Calendar changes retain already-applied cycle snapshots. Current active/inactive counts replace static starter-policy assumptions.

Knowledge Base supports search/category/status filters, article detail navigation, creation/editing, publishing/unpublishing/archiving, categories, revision inspection and feedback. Visibility and retrieved sources remain permission-controlled. Viewing revisions is not a general automatic restore operation.

Reports offer Overview, SLA, Ticket Trends and Agent views and supported exports. Counts/percentages are calculated from the selected scope; detailed grouping applies only where labeled. Priority distributions include all four levels, even zero counts, with counts/percentages and the same semantic priority colors. Category hues are stable per identity. Local elapsed-resolution measures are not automatically equivalent to server business-hours SLA compliance.

## Automation catalog

| Export | Trigger and action | Configuration / approval |
|---|---|---|
| 01 Ticket Routing | Eligible ticket event → ordered rule-based eligible assignment | Active compatible rules/team/agent; existing assignment safeguards |
| 02 Critical Telegram | Matching critical event → recipient alert | Bot credential + enabled approved Critical destination |
| 03 SLA Telegram | Evaluated approaching/breach event → escalation alert | SLA rules, scheduler, bot + approved SLA destination |
| 04 Daily Summary | Activated n8n schedule polls configured daily time → summary delivery | Asia/Manila time, approved Daily recipient, scheduler/services |
| 05 Error Handler | Assigned n8n workflow fails → recorded outcome/context | Assign the imported error workflow in n8n Settings |
| 06 AI Analysis | Manual request or eligible automatic local analysis → comprehensive advisory output | Classify/local AI enablement; explicit field approval |
| 07 AI Summary | Authorized request → summary | Summary enabled; persisted result is advisory |
| 08 AI Reply | Staff request/style → generated draft | Reply enabled; Use Draft does not Send |
| 09 AI Knowledge Base | Authorized question → answer from readable published sources | Ask enabled; insufficient-evidence warnings/citations |
| 10 AI Routing | Authorized request → eligible assignment recommendation | Routing feature; explicit assignment approval |
| 11 Telegram Test | Confirmed administrator action → one fixed synthetic message | Activated test export, n8n bot credential, approved destination, durable one-time claim |

Workflow switches show TicketFlow configuration, not proven remote activation. Connection Check reaches n8n health only; it does not certify HMAC, model inference, callbacks or delivery. Telegram Test is an explicit real send, never an automatic page-load check; uncertain outcomes must be reviewed before another test. The new test/export was not live-exercised during the UI work.

AI is asynchronous, uses bounded authorized context and validates structured output. Comprehensive automatic analysis applies to eligible **new** tickets only when local Ollama, AI/Classify and automatic analysis are enabled and an authorized actor is available. It is not bulk historical analysis or automatic approval. Optional cloud code is explicitly gated and is not a fallback; paid processing is not required for this stack and is not verified.

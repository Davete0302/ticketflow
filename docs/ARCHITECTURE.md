# Architecture and project structure

Source baseline: **13 December 2026**. This describes implementation, not a certification of a running deployment. See [verification](VERIFICATION.md) and [installation](INSTALLATION.md).

## Runtime boundaries

```mermaid
flowchart LR
  F[Flutter Windows / Android] --> M{Explicit workspace mode}
  M --> L[Local services + SQLite + private files]
  M --> A[Laravel REST API]
  W[React web] --> A
  A --> DB[(MySQL)]
  A --> P[Private server attachments]
  A --> R[Private Laravel Reverb invalidations]
  R --> F
  R --> W
  S[Laravel scheduler] --> Q[Durable automation outbox / AI requests]
  Q --> N[Dedicated n8n :5689 + external runner]
  N -->|signed context / claim / completion| A
  N --> O[Local Ollama + qwen2.5:7b]
  N -->|explicitly enabled, approved destinations| T[Telegram]
```

Clients never connect directly to MySQL or receive database/model/integration secrets. Laravel owns authorization, context retrieval, business validation and mutations. n8n orchestrates approved operations; it is not an unrestricted database writer. React and Flutter call the same server services in Server Mode. Flutter's Local services use SQLite independently; there is no transparent fallback, offline server write queue or automatic cross-mode synchronization.

## Components and source locations

```text
ticketing-system/
  README.md
  docs/                         current guides + compatibility links for phase reports
  scripts/
    php.ps1                     project PHP/Composer launcher; process-only PATH/INI settings
    php84.ps1                   compatibility alias; directory name is not PHP version
    configure-reverb-local.ps1  development helper; inspect empty credential placeholders first
    install-ticketflow-audit-guards.php  scoped, privileged MySQL history-guard helper
  flutter/
    lib/main.dart               startup, error reporting, workspace restore/reinitialization
    lib/core/
      app_initializer.dart, app_routes.dart, app_providers.dart
      constants/, models/, providers/, formatting/, logging/
      network/                 REST, secure server token storage, connection/live handling
      services/                local auth/tickets/reports/attachments/backup services
      storage/                 SQLite migrations, migration snapshots, workspace generations
    lib/ui/
      theme/
      widgets/                 shell, sidebar, section tabs, board, charts, chips, shared state
      screens/                 auth, tickets, users, administration, knowledge, AI, automation,
                               notifications, dashboard, reports, profile, settings, help
    assets/branding/            shared Flutter mark
    windows/runner/resources/app_icon.ico
    android/                   application manifest and Gradle configuration
    test/, integration_test/   existing verification assets; not run by this docs update
  web/
    src/App.tsx, Sidebar.tsx, SectionNavigation.tsx
    src/pages/                 tickets, workspace, Administration, SLA/notifications, KB, AI,
                               Automation, Help
    src/AutomationConfiguration.tsx, AdminComponents.tsx, ui.tsx, analytics.tsx
    src/api.ts, auth.tsx, realtime.ts, format.ts, styles.css
    src/helpTopics.ts           structured in-app tutorial content
    public/branding/, public/favicon.ico
    vite.config.ts             /api development proxy to Laravel
  backend/
    app/Http/Controllers/Api/V1/, Middleware/, Requests/, Resources/
    app/Services/              authorization, tickets, reports, SLA, knowledge, realtime,
                               Automation/ and AI/ services
    app/Console/Commands/      bootstrap/reset, evaluate SLA, deliver automation/AI
    routes/api.php, routes/console.php
    database/migrations/, database/seeders/
    config/, php-conf.d/       deployment configuration and launcher request limits
    storage/app/private/      server-managed private files; never expose as public downloads
  automation/
    compose.yaml               ticketflow-automation; n8n + matching external runner
    task-runners.json          trusted Code-node environment/crypto allowlists
    setup.ps1                  first-time project secret generation, refuses replacement
    workflows/01-...json through 11-...json
```

## Data, authorization and state

Local SQLite schema constant is **3**. Account, ticket, team/category, comment, attachment, activity and local SLA-foundation data are migrated transactionally; a validated snapshot precedes supported upgrades. Local backup packages include database and attachment evidence. Restore activates a validated workspace generation through a pointer, retains previous data and retires old sessions.

Server migrations additionally own personal access tokens, applied SLA policy/calendar snapshots and pauses, article revisions/feedback, in-app notifications, automation events/actions/executions/nonces, AI requests/recommendations/executions/settings and audit records. Do not infer schema from a historical ERD; migrations are authoritative.

- **Authentication:** Laravel Sanctum bearer tokens in Server Mode. Flutter persists tokens per API origin through `flutter_secure_storage`; React keeps its token in memory. Local authentication/session behavior is separate. No MySQL or bot credential is embedded in either client.
- **Authorization:** active account, forced password-change state, stored grants, requester ownership, active-team membership and current resource visibility are validated by services. Fixed roles are not an unrestricted bypass. Internal comments/articles retain staff/visibility boundaries.
- **Mutations:** ticket versions, valid transitions and required reasons are checked by the service. Reopen, assignment and AI approval use the existing mutation rules. Audit/activity writes accompany the protected operation.
- **Audit durability:** application history is append-only in behavior. MySQL UPDATE/DELETE prevention additionally requires the four optional/DBA-installed triggers described in Operations; they are not silently guaranteed by migrations alone.
- **Updates:** Reverb sends authorized invalidations, not an all-record firehose. Clients coalesce refreshes and avoid duplicate requests; pending AI uses focused polling. Server business-time SLA values refresh in the detail panel rather than wall-clock subtraction.
- **Widget/state safety:** purpose/identity namespaced keys, distinct PageStorage identities and isolated expansion storage prevent record/scroll key collisions. Reply drafts, selections and supported scroll state are preserved during background updates.

## Shared presentation

Administration tabs preserve existing Users/Teams/Categories/SLA routes; Integrations tabs preserve Automation/AI Configuration routes. Sidebar entries choose an allowed remembered destination. Role and mode checks filter navigation; the server still authorizes requests. Help and account controls are pinned; collapsed navigation renders a real icon rail. Desktop tables expand to the available width and narrow layouts use cards/stacked rows. Wide tables and Kanban own their scrolling; the application root must not scroll horizontally.

The ticket board has a bounded viewport that fills remaining window space, independent column scroll positions and a small floating bottom-center pagination pill. Its counts are page-local. Recent source changes to these layouts are **not a new verified native/browser release**.

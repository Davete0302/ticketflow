# TicketFlow Laravel backend

Laravel API for shared TicketFlow clients, MySQL persistence, scoped authorization, private attachments, SLA, Knowledge Base, notifications, reports, Reverb and signed automation/AI integration. **Do not follow generic Laravel skeleton setup commands instead of this project's guide.** Documentation baseline: 13 December 2026.

The manifest requires PHP **^8.3**; the lock resolves Laravel **13.40.0**, Reverb **1.12.0** and Sanctum **4.3.3**. The recorded host uses PHP **8.5.12** under `C:\php84`; `scripts/php.ps1` selects that runtime, its INI and project overrides without changing global PATH/XAMPP.

## Install or operate

Follow [Installation §3](../docs/INSTALLATION.md#3-laravel-php-composer-and-mysql) for MySQL account/database, dependencies, private environment, APP_KEY, migrations, seeding and interactive administrator setup. Preserve existing data/keys; bootstrap refuses if **any user exists**. Account recovery uses the secure interactive reset command, not reseeding or database replacement.

From `D:\Projects\ticketing-system`, after installation, separate terminals:

```powershell
.\scripts\php.ps1 php backend/artisan serve --host=127.0.0.1 --port=8000
.\scripts\php.ps1 php backend/artisan reverb:start --host=127.0.0.1 --port=8080
.\scripts\php.ps1 php backend/artisan schedule:work
```

Start only missing services. The development API is not production hosting. `/api/v1/health` returns application/API metadata; it does **not** prove database login, private subscription or the AI pipeline. See [complete startup/shutdown](../docs/INSTALLATION.md#10-complete-stack-startup-and-shutdown).

## Source contracts

- `routes/api.php`: `/api/v1` login, protected client resources, private broadcasting auth and signature-protected integration routes. No public signup/reset-email endpoint.
- `app/Services/Access.php`: fixed-role defaults and permission codes; stored grants, current scope and active state remain authoritative.
- `app/Services/`: ticket/domain authorization, dashboards/reports, SLA, knowledge, notifications, realtime, Automation and AI orchestration/validation.
- `app/Http/`: API controllers, requests, resources and active/signature middleware.
- `app/Console/Commands/`: administrator bootstrap/reset, SLA evaluation, automation/AI delivery.
- `routes/console.php`: SLA/automation minute cadence and AI ten-second cadence, overlap guards.
- `database/migrations/`, `database/seeders/`: schema and default roles/grants/categories. Do not reseed a customized deployment blindly.
- `storage/app/private/`: authorized file storage; never publish as a public download directory.
- `config/`, `php-conf.d/`: source deployment settings and launcher PHP limits.

Sanctum bearer tokens authenticate clients. Role/grant, requester/team scope, valid transition, version and source-access checks protect operations. n8n has no direct MySQL credentials; signed claim/completion APIs mediate work. Application audit behavior is append-only; four DBA-installed MySQL guards are a separate deployment step, not guaranteed by migrations. [Operations](../docs/OPERATIONS.md#server-backup-and-history-guards).

Use dedicated n8n **5689**, not shared 5678; local Ollama/AI does not require Telegram. Configuration switches and health endpoints are not proof of remote activation/delivery. See [architecture](../docs/ARCHITECTURE.md), [configuration](../docs/CONFIGURATION.md), [features/grants](../docs/FEATURES.md) and [dated verification](../docs/VERIFICATION.md). No dependencies, migrations, service commands or checks were executed during this documentation update.

# TicketFlow

TicketFlow is a single-organization helpdesk with Flutter Windows/Android clients and a React web client. Flutter can run independently with SQLite or connect to Laravel/MySQL in Server Mode. React is server-only. Optional Laravel Reverb, dedicated n8n and local Ollama services provide live updates, workflow automation and advisory AI.

Documentation reconciled with source on **13 December 2026**. **Implemented does not mean deployed, configured or verified.** The recent UI, navigation, configuration, Telegram-test and viewport changes have not had a new build, analyzer, test or end-to-end pass. See [verification status](docs/VERIFICATION.md).

## Quick Start · standalone Flutter

Use the existing compatible SDK; the recorded workspace SDK is `D:\Flutter\flutter`.

```powershell
Set-Location D:\Projects\ticketing-system\flutter
flutter pub get
flutter run -d windows
```

Choose **Local Mode** and complete first-run administrator setup for an empty local workspace. Existing local accounts sign in instead. There is no default password. SQLite and private attachments stay on that installation; no MySQL, Laravel, Node, Docker or Ollama is needed at runtime. See [standalone installation](docs/INSTALLATION.md#2-standalone-flutter-with-sqlite).

## Quick Start · complete server stack

First complete the [installation guide](docs/INSTALLATION.md): dependencies, private environment files, MySQL database/user, migrations/seeding and initial account. These startup commands alone do not install or enable integrations.

From `D:\Projects\ticketing-system`, use separate terminals and start only missing processes:

```powershell
# Start MySQL and Docker Desktop using their existing service/application controls first.
.\scripts\php.ps1 php backend/artisan serve --host=127.0.0.1 --port=8000
.\scripts\php.ps1 php backend/artisan reverb:start --host=127.0.0.1 --port=8080
.\scripts\php.ps1 php backend/artisan schedule:work
# Separate terminal:
npm --prefix web run dev
# Separate terminal, after automation/.env is securely configured:
docker compose --project-directory automation up -d
# Only if the installed Ollama app/server is not already running:
& "$env:LOCALAPPDATA\Programs\Ollama\ollama.exe" serve
```

Open React at `http://127.0.0.1:5173`. For Flutter Server Mode on that computer, enter **`http://127.0.0.1:8000`**, without `/api/v1`. Production and non-loopback Flutter connections require HTTPS. Use only dedicated TicketFlow n8n on **5689**; preserve shared n8n on **5678** and its PostgreSQL deployment. Reuse `qwen2.5:7b`. Import/activate only intended workflows and explicitly enable reviewed features; Telegram requires verified, approved recipients and credentials in n8n.

## What is implemented

- Four fixed user roles, stored permission enforcement, forced temporary-password changes, secure administrator bootstrap/reset and token revocation.
- Internal IT and Customer Support requests, compatible categories, assignment, public replies, internal notes, private attachments and audited lifecycle transitions.
- Board/List views; compact scope/search/filter/layout toolbar; Apply/Reset/Cancel filter modal; all status columns; per-column scrolling; bottom-center floating pagination without a count/footer row.
- Dashboard distributions/trends, scoped reports and available CSV exports.
- Server SLA policy/calendar administration, response/resolution tracking, requester pauses, escalation evaluation and server-derived countdown refreshes.
- Knowledge Base search, article lifecycle, revisions, feedback, categories and permission-controlled visibility.
- In-app notifications and private Reverb invalidations with REST retained during reconnection.
- Dedicated n8n workflow automation and local Ollama AI: analysis, summary, reply drafts, Knowledge Base answers and routing advice. AI recommendations require approval; drafts are not automatically sent.
- Administration and Integrations as single sidebar entries with internal page tabs. Persistent sidebar/tab preferences, functional icon rail, pinned Help/account controls and a searchable role-based in-app help center.
- Solid priority chips: Critical red, High red-orange, Medium amber, Low green; category chips/icons, dark mode and responsive layouts. TicketFlow branding and a multi-resolution Windows ICO are in source; a changed resource needs a rebuilt binary.

## Documentation

| Guide | Purpose |
|---|---|
| [Installation](docs/INSTALLATION.md) | Fresh setup, requirements, exact commands, startup/shutdown, remote deployment |
| [Architecture](docs/ARCHITECTURE.md) | Components, data/security boundaries and project structure |
| [Features and permissions](docs/FEATURES.md) | Feature matrix, roles, grants and workflows 01–11 |
| [User guide](docs/USER_GUIDE.md) | Customers, employees, agents and administrators |
| [Configuration](docs/CONFIGURATION.md) | Environment contracts, integration readiness and UI configuration |
| [Operations](docs/OPERATIONS.md) | Troubleshooting, backups, restore, upgrade and recovery |
| [Verification](docs/VERIFICATION.md) | Recorded evidence versus current unverified changes |
| [History](docs/HISTORY.md) | Consolidated phase history; old numbered links are compatibility redirects |

Source manifests/lockfiles, migrations, route guards and service validation take precedence over old phase descriptions. No public customer signup, automatic public hosting, Local/Server synchronization or separate customer acceptance button is implemented. Production hardening and Android release signing remain deployment work.

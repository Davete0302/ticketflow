# TicketFlow workflow automation

This directory supplies the **dedicated** `ticketflow-automation` Compose instance, workflow exports and first-install configuration helper. Use host port **5689**. The existing shared instance on **5678**, its PostgreSQL container, credentials and workflows are unrelated and must be preserved.

Start with the canonical [installation guide](../docs/INSTALLATION.md#7-dedicated-n8n-and-workflows), [configuration reference](../docs/CONFIGURATION.md), [workflow catalog](../docs/FEATURES.md#automation-catalog) and [operations](../docs/OPERATIONS.md). In both clients, **Integrations → Automation** provides Overview, Workflows, Setup Guide and Execution History. AI Configuration is a separate tab/path.

## Files and contracts

- `compose.yaml`: pinned n8n + external runners **2.50.8**, loopback host binding, private persistent `n8n_data` volume, read-only `/imports` workflow mount.
- `task-runners.json`: matching runner configuration and trusted Code-node environment/crypto permissions. Workflow editors can access integration environment; restrict editor access accordingly.
- `.env.example`: endpoint/key **names**, not live credentials. Private `.env` retains the encryption key, runner token and matching Laravel HMAC configuration.
- `setup.ps1`: genuinely new installations only; generates private keys without printing them and refuses an existing environment/signing setup. It is not a restart/repair command.
- `workflows/01…11`: inactive importable exports. Import actual error workflow **05** first, then assign its imported ID in intended workflows. A TicketFlow switch does not activate an n8n workflow.

Laravel owns permissions, ticket mutations, SLA calculations, recipients and MySQL writes. n8n uses signed, timestamp/nonce-protected integration APIs and authorized claim/context responses; it does not receive database credentials. Host `127.0.0.1` and container `localhost` differ. The source `TICKETFLOW_API` default uses `host.docker.internal:8001`; the dated working installation used port **8000**. Verify the chosen listener before changing a deployment.

## Workflows

| Export | Purpose |
|---|---|
| 01 | Ordered compatible ticket routing rules and eligible assignment |
| 02 | Approved Critical Telegram alerts |
| 03 | Approved approaching/breached SLA Telegram alerts |
| 04 | Configured daily summary; own five-minute n8n schedule |
| 05 | Error handling and recorded outcome/context |
| 06–10 | AI analysis, summary, styled reply, Knowledge Base answer and routing recommendation |
| 11 | Explicitly confirmed one-message Telegram connection test, with durable one-time claim |

Configure General Settings, independent Workflows, readable IF/THEN Routing Rules and approved Telegram Destinations through the applications. Searchable active-record selectors replace manually entered category/team/agent IDs; daily time uses a time picker. Save the staged configuration and resolve inline/server validation errors. Connection health, configuration readiness, n8n production activation and actual execution are separate statuses.

**Do not enable everything.** Routing requires eligible rules; Telegram requires the dedicated bot credential, approved destination/scopes and explicit enablement. Select the n8n Telegram credential in intended nodes; never put the token in Laravel or client settings. Workflow 11 sends a real fixed synthetic message only after explicit recipient confirmation; uncertain outcomes require review before another test. Full [Telegram/BotFather/Chat ID instructions](../docs/INSTALLATION.md#8-telegram-setup-and-test) include local webhook limitations.

## Start/stop after installation

From `D:\Projects\ticketing-system`, after private configuration and dependencies are ready:

```powershell
docker compose --project-directory automation up -d
# Stop only the dedicated instance, retaining data:
docker compose --project-directory automation stop
```

Use the [full startup order](../docs/INSTALLATION.md#10-complete-stack-startup-and-shutdown) for Laravel, scheduler, Reverb and Ollama. Restarting does not require re-importing or regenerating keys. Never use broad activation, `down --volumes` or unredacted interpolated Compose output. Back up the volume **and** its unchanged encryption key.

On **11 December 2026**, 01–10 were imported, 05–10 active and local AI independently enabled; Telegram remained disabled and one summary passed. This is historical evidence, **not current health**. Workflow 11 and Telegram delivery have no recorded live verification. See [status](../docs/VERIFICATION.md).

# Configuration reference

Source baseline: **13 December 2026**. Private deployed values were not read or reproduced for this update. Defaults/templates describe a fresh installation, not the current running state. Follow [Installation](INSTALLATION.md) for ordered commands.

## Environment contracts

| File / boundary | Settings and meaning |
|---|---|
| `backend/.env` | APP_KEY, MySQL application account, host-side n8n/Ollama URLs, Reverb, signing keys; private |
| `automation/.env` | dedicated port, n8n encryption key, runner auth token, matching HMAC key ID/secret, Docker-reachable Laravel origin; private |
| `web/.env` | `VITE_API_BASE_URL=/api/v1`, `API_PROXY_TARGET=http://127.0.0.1:8000`; browser variables must contain no secret |
| Flutter connection settings | mode and server **origin**, no `/api/v1`; HTTPS except exact supported loopback hosts |
| n8n Telegram credential | bot token encrypted by the retained n8n encryption key; never an application form field |

Host and container addresses are different contracts:

```dotenv
# Non-secret endpoint example for backend/.env:
AUTOMATION_N8N_URL=http://127.0.0.1:5689
AI_N8N_URL=http://127.0.0.1:5689
AI_OLLAMA_URL=http://127.0.0.1:11434
AI_N8N_OLLAMA_URL=http://host.docker.internal:11434
# automation/.env:
N8N_PORT=5689
TICKETFLOW_API=http://host.docker.internal:8001
```

The source template uses Docker-facing API port 8001. The recorded 11 December setup used Docker→host port 8000. Choose and verify the actual reachable listener; a historical result is not proof that a different host supports loopback routing.

`AUTOMATION_KEY_ID` ↔ `TICKETFLOW_KEY_ID` and `AUTOMATION_SIGNING_SECRET` ↔ `TICKETFLOW_SECRET` must match. Previous ID/secret settings support controlled key rotation. Keep retired-key changes coordinated; do not rotate APP_KEY, n8n encryption key and HMAC secrets as if they were interchangeable. Setup refuses replacement of existing secret files. Never show full `.env`, interpolated `docker compose config`, bot-token URLs or raw inference/context payloads as troubleshooting evidence.

Reverb uses `REVERB_APP_ID`, client-visible `REVERB_APP_KEY`, private `REVERB_APP_SECRET`, listener/advertised host, port, scheme and allowed origins. Local defaults are 8080/http; remote deployment needs the correct reachable TLS/WSS origin. Redis/scaling is disabled in the supplied single-node default. Clients obtain live configuration from Laravel and authenticate private subscriptions; do not disable authorization to solve reconnects.

## General Settings and workflow enablement

In **Integrations → Automation → Setup Guide** or Flutter's linked Automation Configuration screen:

1. **General Settings:** real reachable TicketFlow Web URL for notification links; Asia/Manila daily summary time using the time picker; explicit global enablement and operator readiness confirmation.
2. **Workflows:** independent Routing, Critical, SLA and Daily switches. A switch is stored configuration, not verified remote activation.
3. **Routing Rules:** modal IF conditions / THEN assignment, ordering and enabled state. Category lists follow actual ticket-type compatibility; active team selectors and eligible team-member agent lists replace manual IDs. No invented team ticket-type property is assumed.
4. **Telegram Destinations:** modal numeric Chat ID, enabled/approved state, allowed ticket types, optional searchable multi-team scope and Critical/SLA/Daily selections. Empty team scope means all teams within the other selected restrictions.

Keep Changes stages a row. Save Configuration persists the form after validation; Cancel leaves the row unchanged. Missing required values, invalid URLs, incompatible/retired records and incomplete enabled configurations block valid saves or surface server errors. Unsaved drafts/version conflicts remain distinct from successful server saves. IDs remain internal API identifiers, not manually typed relationship fields.

The UI shows readiness and missing requirements, with a separate explicit **Check n8n Connection** health action. A healthy `/healthz` proves only that endpoint. Signing, private context access, production activation, Telegram credentials, delivery and AI callback persistence require separate evidence. Execution history belongs in Automation; it is not duplicated in the new Workflow Automation configuration editor.

## AI Configuration

AI is configured independently of Workflow Automation/Telegram. Existing settings include provider/model, Classify/Summary/Reply/Routing/Ask/Similar feature switches, optional automatic local analysis, bounded user/global/concurrency/context/output/timeout limits, and usage/provider-health views. Source-supported optional cloud processing needs explicit enablement, consent and reviewed budget/pricing configuration. It is not configured or verified by choosing local Ollama and never activates as an automatic fallback.

Automatic comprehensive analysis applies only to eligible new tickets when local Ollama, enabled AI and Classify/automatic-analysis settings allow it, using an authorized actor. Recommendations remain pending human review. A generated reply is a draft, not an automatic customer message. Stale ticket/source access invalidates approval eligibility.

## SLA and schedule configuration

Policies include type/priority/team scope, response/resolution business-minute targets, timezone/weekdays/opening/closing times or 24/7 behavior, enabled state and up to four approaching/breached rule kinds. The server validates IANA timezone, non-empty weekdays, valid times with end after start and numeric bounds. Even a 24/7 policy retains valid stored calendar fields.

Applied cycle targets/calendars are snapshots. Escalation switches/thresholds participate in evaluation of applied cycles as implemented; edits do not fabricate new retrospective commitments. Awaiting-requester pauses differ from other Pending reasons. Server-derived remaining/overdue values refresh every 30 seconds in detail panels, with stale-update warnings.

The source scheduler runs SLA evaluation and outbox delivery every minute, and AI delivery every ten seconds. The activated n8n Daily workflow polls every five minutes and asks Laravel to prepare the configured daily report. Do not promise second-exact daily message delivery or start multiple copies of the scheduler.

## Operator checklist before enabling

- Database, account/grant scope, correct client origin and private attachment access work.
- Advertised Reverb origin and private subscription are verified separately from REST.
- Dedicated n8n 5689 and matching runner images/allowlists are in use; shared 5678 is untouched.
- Signing and Docker-reachable Laravel/Ollama routes match the installed deployment.
- Only intended production workflows are activated; actual imported workflow 05 is assigned as error handler.
- Routing targets are eligible; Telegram recipients are verified/enabled/approved; bot token stays in n8n.
- Local AI/model/feature limits are reviewed; no paid provider is silently selected.
- One synthetic verification is observed end to end, without approving AI mutations or sending Telegram unless explicitly intended.

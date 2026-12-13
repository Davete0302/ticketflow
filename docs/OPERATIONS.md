# Operations, troubleshooting, backup and upgrade

Reviewed **13 December 2026**. Perform these actions as a responsible operator, with backups and the correct environment selected. No commands were executed as part of this documentation update. Startup/shutdown commands have one canonical home: [Installation §10](INSTALLATION.md#10-complete-stack-startup-and-shutdown).

## Troubleshooting

| Symptom | Check / supported action |
|---|---|
| PHP unavailable or wrong version | Use project `scripts/php.ps1`; its fixed C:\php84 directory currently represents recorded PHP 8.5.12, not 8.4. Check real installation/INI and Composer PHAR location; preserve XAMPP/global PATH. |
| Composer platform error | Use the same PHP executable/INI and `check-platform-reqs --lock`; enable compatible extensions. Never use platform-ignore flags as the fix. |
| MySQL access denied | Check application account, host/port/database and grants privately. Root credentials do not belong in `.env`; do not guess/reset them or change unrelated databases. |
| Bootstrap refused | It only works before **any accounts exist** and requires seeded roles. Use the existing-admin reset CLI or trusted recovery instead of a new administrator/database reset. |
| 401 after restart / 403 / password change required | Sign in again, complete forced change and verify active account/grants/current ticket scope. Flutter secure storage and React memory token behavior differ. Do not remove authorization checks. |
| React API fetch fails | Start Laravel, verify Vite /api proxy target or production reverse proxy, restart Vite after env changes. Vite preview has no development API proxy. |
| Deep link 404 after production deploy | Configure React SPA fallback and preserve /api routing to Laravel rather than serving index.html for API requests. |
| Flutter rejects server URL | Supply origin only, no /api/v1/query/credentials. Non-loopback HTTP is rejected; use reachable trusted HTTPS. |
| Android cannot reach Windows | A phone/emulator localhost is not Windows. Use reachable HTTPS; review network/certificate/manifest policy. adb reverse is transport only, not TLS bypass. |
| Live: reconnecting while REST works | Check Reverb process/listener, advertised host/port/scheme/app key, reachable WS/WSS route, origins and private auth response. REST health alone does not verify subscription. |
| n8n localhost confusion / unreachable Docker API | Verify dedicated port 5689, runner pair, TICKETFLOW_API origin and actual 8000 versus template 8001 listener. Use a restricted verified adapter/proxy; do not broadly bind model/database/API services. |
| Code node environment/crypto failure | Retain matching pinned runner image, runner auth token and task-runners.json allowlists. Restrict workflow editing to trusted administrators. |
| Configuration save rejected | Read inline/server errors; select actual active compatible category/team/member, valid URL/time/Chat ID and required scopes. Preserve/review drafts on version conflicts. |
| Enabled but nothing executes | Check readiness, signing, actual n8n production activation/error references, scheduler, feature switches and eligible event/destination scope. Daily also needs its n8n schedule. |
| AI queued/failed/stale | Inspect limits, scheduler, workflow 06–10, context claim, installed Ollama model, actual inference, callback validation and current source access. Health/tags do not prove inference. No automatic cloud fallback. |
| Telegram Chat ID lookup empty/conflict | Send a new addressed message; check bot privacy/recipient. Polling cannot coexist with a registered webhook; do not delete someone else's webhook. Local n8n needs a reachable HTTPS callback for Trigger use. |
| Telegram test not configured / ambiguous | Import/activate workflow 11 and select credential; verify approved target. Check actual chat/executions before another test. No automatic resend is provided. |
| Upload rejected | Follow actual file type/MIME/size/count validation; PHP limits alone are not the attachment policy. Keep private storage writable to the application, not publicly exposed. |
| Missing sidebar/tab feature | Confirm role, grants and Local/Server mode. Remembered destinations are filtered for current access; direct links do not grant permissions. |
| Layout/key/scroll runtime error after hot reload | Record sanitized application-widget diagnostics. Full restart may apply changed parent layout/state/resources; it is not a substitute for fixing duplicate keys or verifying the release. Do not replace stable keys with UniqueKey. |

Keep diagnostic output sanitized: no `.env` dumps, request authorization headers, raw context, bot URLs, signatures or token-bearing screenshots. The source's API exception logger suppresses exception details deliberately.

## Local backup and restore

Local storage initially lives at `%LOCALAPPDATA%\ticketing_system`; Android uses application-support storage. A restored generation can live in `workspaces\<id>` selected by `settings\workspace.json`. `PathService`/`WorkspaceLocation` resolve the actual active paths. Blindly copying the original `database\ticketflow.db` can miss the active restored workspace and committed WAL data.

The Local administrator maintenance flow creates a `.ticketflow` **directory package**, not a ZIP: consistent SQLite snapshot, manifest/checksums and permitted attachments. Source limits are 256 MiB database, 1 GiB total package and 10,000 files. Protect the complete package as private data; SQLite and backup files are not encrypted by this application. No automatic retention deletion is promised.

To restore when the UI's safety/session/mode checks allow it:

1. Stop other work and retain an independent copy of the current installation data/package.
2. Choose the complete supported package using the maintenance picker; never only a database file or an arbitrary ZIP.
3. Let validation check structure, containment, integrity and checksums. Do not bypass a rejected package or a disabled restore action.
4. Read and explicitly confirm replacement. The implementation prepares/validates a complete generation, retains pre-restore/previous data and switches the workspace pointer.
5. Sign in to the restored workspace after session retirement/reinitialization; verify records and attachment access before any manual cleanup.

One coherent backup/restore regression was recorded historically; native pickers, Android storage grants, restart UX and power-loss behavior are not newly verified. If safety cannot be established, leave restore unavailable and use trusted recovery. Never manually edit the active pointer to an incomplete directory.

## Server backup and history guards

Server mode has no client-side MySQL restore button. Back up together:

- MySQL application database/schema and trigger definitions;
- `backend/storage/app/private` and any other configured private attachment disk;
- restricted Laravel environment including the existing APP_KEY and signing configuration;
- dedicated n8n volume **and its unchanged N8N_ENCRYPTION_KEY**, runner/signing configuration, credential-protected exports and import metadata;
- deployment/proxy/service configuration and release/lockfile versions.

Use a private backup directory outside the public web root. In a planned write-quiescent maintenance window, stop/pause intended dispatch/client writes and coordinate any shared services; never stop unrelated MySQL/n8n deployments. A logical database backup example (requires MySQL tools and appropriate authorized credentials):

```powershell
New-Item -ItemType Directory -Force -Path D:\TicketFlowBackups | Out-Null
# Restrict this directory's ACL to the backup operator before writing sensitive data.
mysqldump --host=127.0.0.1 --port=3306 --user=ticketflow_user --password --single-transaction --triggers --no-tablespaces --result-file=D:\TicketFlowBackups\ticketflow.sql ticketflow
```

Use `--result-file` rather than PowerShell text redirection for the SQL dump. This command does not copy attachments/env/n8n data. Protect the backup and verify the dump's exit status before proceeding.

Migrations/application services do not alone guarantee database-level append-only enforcement. The existing privileged helper `scripts/install-ticketflow-audit-guards.php` targets local `ticketflow` and consumes an administrator secret from stdin; do not put a password on its command line or pipe a visible literal. A DBA can instead inspect `SHOW TRIGGERS FROM ticketflow` in the normal prompted MySQL client, then create **only missing** scoped guards:

```sql
USE ticketflow;
CREATE TRIGGER ticket_activity_no_update BEFORE UPDATE ON ticket_activity FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='History is append-only';
CREATE TRIGGER ticket_activity_no_delete BEFORE DELETE ON ticket_activity FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='History is append-only';
CREATE TRIGGER security_audit_no_update BEFORE UPDATE ON security_audit FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='History is append-only';
CREATE TRIGGER security_audit_no_delete BEFORE DELETE ON security_audit FOR EACH ROW SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT='History is append-only';
```

Binary-logging/trigger privileges can require DBA involvement. Do not grant global SUPER to the application as a workaround. Existing triggers must not be overwritten automatically. These guards do not defend against a database owner deliberately dropping schema/triggers; OS/DB administrator access remains a trust boundary.

### Dedicated n8n volume backup

Determine the actual volume name through the **dedicated** Compose/container inspection; do not assume a similarly named shared volume. Stop only the dedicated services for a consistent volume copy and retain its encryption key privately. Operator example:

```powershell
docker compose --project-directory automation stop
docker volume ls
# Replace VERIFIED_TICKETFLOW_VOLUME after checking dedicated-container mount metadata.
# This backup helper image is optional operator tooling, not an application dependency.
docker run --rm --mount type=volume,src=VERIFIED_TICKETFLOW_VOLUME,dst=/data,readonly --mount type=bind,src=D:\TicketFlowBackups,dst=/backup alpine:3.21 tar czf /backup/ticketflow-n8n.tgz -C /data .
docker compose --project-directory automation up -d
```

This helper may need an image download on a new host; it was not run here. Workflow JSON exports alone are not a backup of encrypted credentials, owner settings or all n8n data. Never use `down --volumes` as an upgrade/recovery step.

### Restore rehearsal

Restore into an **isolated** database/storage/container environment first. Use a compatible MySQL/n8n/application release and the matching private keys. Example SQL shell sequence for a DBA-created separate verification database:

```sql
CREATE DATABASE ticketflow_restorecheck CHARACTER SET utf8mb4 COLLATE utf8mb4_unicode_ci;
USE ticketflow_restorecheck;
SOURCE D:/TicketFlowBackups/ticketflow.sql;
```

Do not run this against `ticketflow` or point existing clients at it. Review trigger definers/privileges, application credentials and paired private-file paths. Keep integrations disabled in a rehearsal so restored pending jobs cannot send messages or mutate the live system. Restore n8n data only with its matching encryption key and reviewed release. There is no fully automated, source-verified server disaster-recovery wizard; document and rehearse the deployment-specific procedure.

## Upgrade procedure

1. Read the new release's source/migration and workflow changes; record current release/lockfiles, keys and backup locations.
2. Back up database, private files, Local packages where relevant and dedicated n8n data/keys. Rehearse restoration before relying on it.
3. Quiesce affected application writes and scheduler/dispatch work; keep unrelated projects running. Account for in-flight/ambiguous external messages.
4. Install the reviewed release files. Preserve `.env`, user storage, keys and deployment-specific configuration. Do not regenerate APP_KEY or n8n encryption material.
5. From `backend`, install the committed Composer lock (production may use reviewed `--no-dev --optimize-autoloader`), then check platform requirements. Do not use `composer update` to improvise a migration.
6. Run reviewed forward migrations with the project launcher (`php backend/artisan migrate --force` through `scripts/php.ps1`). Do not use `migrate:fresh` or automatic seeding of a customized existing permission database.
7. Build/deploy the reviewed React/Flutter artifacts when that upgrade procedure calls for them. Preserve the entire Windows bundle and Android signing identity. Source icon changes need a new binary; hot reload is not release validation.
8. Clear/rebuild only appropriate Laravel caches after private environment review, and restart/supervise the intended API, Reverb and scheduler. Recreate only the dedicated Compose services if their reviewed environment/images changed.
9. Re-import only changed workflow exports deliberately; review credential/error-workflow references and intended activation instead of bulk enabling all workflows.
10. Verify account/grant scope, one synthetic ticket, attachment authorization, Reverb subscription, business-time SLA, one intended AI round trip and only explicitly approved external delivery. A prior test log is not a result for the new release.
11. Resume operation and retain backups. Rollback may require the matching complete database/files/key backup; do not assume every migration is safely reversible.

# Verification and deployment status

Documentation/source baseline: **13 December 2026**. This update reviewed source, manifests, workflow exports and earlier recorded results. **No builds, tests, analysis, service checks or end-to-end runs were performed during this documentation task.** No private deployment values were inspected. Current service health/activation must be checked by the operator.

## Read status precisely

- **Implemented:** the feature exists in source; permissions, mode and configuration still apply.
- **Configured (recorded):** a prior setup recorded settings/imports/activation. This is not proof that the service is running today.
- **Verified (dated):** a specific scenario was actually exercised at the recorded revision/time.
- **Unverified:** no corresponding result is available, or later changes have not been rechecked. A screen, health response or API method alone is not an end-to-end pass.

## Evidence matrix

| Area | Implemented / configuration | Recorded verification | Limits / remaining verification |
|---|---|---|---|
| Local authentication | Fixed roles, account administration, protected sessions, temporary-password handling | Phase 2: 34 local tests, clean Flutter analysis and Windows authentication smoke, 6 November 2026 | Later changes do not inherit this pass; not every role/native platform was rechecked |
| Local tickets | Scoped tickets, attachment evidence, comments, assignment, lifecycle/activity | Phase 3: six focused ticket-management tests; authorization-focused follow-up | Not a full regression/native-device result |
| Local backup/restore | Validated directory packages, generation activation, retained prior workspace, session retirement | Phase 4: one coherent backup/restore regression including corrupt-package rejection and explicit confirmation | Native file pickers, Android permissions, restart UX and power-loss behavior remain unverified; leave restore disabled if safety cannot be established |
| Laravel/MySQL | Sanctum, scoped services, migrations/private files; recorded dedicated application database/user | Earlier server setup and signed AI persistence exercised MySQL | No fresh credential/grant/migration health check here; optional DBA history triggers require inspection |
| React / Flutter Server | REST clients, authorized operations, resilient resource refresh | Earlier phase-specific TypeScript/Flutter checks and manual server work | No fresh browser/native parity sweep; current navigation/admin/help/layout changes need manual validation |
| Live updates | Reverb private subscriptions, invalidation coalescing and focused AI polling | Earlier connectivity work; subsequent Windows AI workspace/key checks were reported successful | Current WS/WSS handshake/subscription, reconnect and cross-client updates must be checked on the deployed hosts |
| Widget/state safety | Purpose-namespaced keys; separate expansion/scroll storage; preserved draft state | Earlier targeted regression and Windows workspace switching/AI draft checks reported passed | Latest layout changes have not received a new rendered/native verification |
| Dedicated n8n | Compose project `ticketflow-automation`, localhost 5689, pinned n8n/runners 2.50.8 | 11 December: imported 01–10; configured error references; 05–10 active, 01–04 inactive | Historical snapshot only; owner-account completion not confirmed; preserve unrelated 5678/PostgreSQL |
| Local AI | Independent enablement; installed Ollama `qwen2.5:7b`; signed durable request/context/result flow | **11 December: one actual synthetic summarization completed** after two rejected attempts; signed callback and MySQL recommendation persistence verified | Does not prove output truth, other AI workflows, human approvals, automatic new-ticket analysis or every client path |
| AI service validation | Structured output, access/version validation, advisory recommendations, limits | Phase 10: four focused backend tests / 27 assertions using synthetic provider results; TypeScript check; Flutter analysis without compilation errors | Mock/provider-validation tests alone are not actual model inference; only the summary has the separate live proof above |
| Telegram | Alerts, approved recipients and explicit confirmed test workflow 11 in source | **No actual Telegram send recorded**; messaging remained disabled in the AI proof | Bot credential, target approval, import/activation of 11 and explicit operator-confirmed delivery still required |
| UI/branding | Compact toolbar/filter modal, centered floating pagination, responsive tables, solid priority chips, Windows multi-resolution ICO | Source assets/layouts reviewed | No newly built executable/icon-cache validation; latest desktop/mobile/dark-mode layouts unverified |
| Android / production | Source target, server connection settings, private deployment boundaries | No complete deployment proof available | Android release uses debug signing in source; configure proper private signing. LAN TLS, reverse proxy, firewall, production supervision and disaster recovery need deployment-specific verification |

For the exact live summary evidence, see [11 December integration record](integration-verification.md). Older phase checks are consolidated in [History](HISTORY.md); none are a blanket certificate for the current working tree.

## Minimal deployment acceptance checklist (not executed here)

1. Confirm intended PHP/Composer platform, database/application user, seeded permissions and administrator login without changing existing accounts.
2. Create one synthetic ticket; verify correct requester/staff scope, attachment access and one authorized response in the intended clients.
3. Observe a real private Reverb subscription and one cross-client update without losing drafts, filters or scroll state.
4. Confirm scheduler delivery, matching HMAC configuration, actual dedicated n8n production workflows and Docker routes.
5. Submit one intended local AI request; observe context claim, real Ollama inference, validated callback and persisted result. Do not approve suggested changes merely to prove transport.
6. Test Telegram **only after explicit confirmation** of the approved recipient. A healthy n8n endpoint is not delivery proof.
7. Exercise the chosen backup/restore rehearsal in isolation and validate deployment-specific TLS/mobile/signing requirements.

Use synthetic, non-sensitive data. Preserve the shared n8n instance and never log credentials, signatures or raw private ticket context.

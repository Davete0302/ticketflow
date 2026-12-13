# Historical integration verification — 11 December 2026

**This is dated evidence, not a current service-health or activation report.** Current instructions are in [Installation](INSTALLATION.md); outstanding checks are in [Verification](VERIFICATION.md). No part of this run was repeated during the 13 December documentation refresh.

## Recorded configuration

- Dedicated Compose project `ticketflow-automation`, localhost **5689**, n8n and external runners **2.50.8**, persistent n8n volume/encryption key. Laravel's automation and AI n8n URLs targeted 5689; private signing credentials matched.
- Shared n8n **5678** and its PostgreSQL configuration, credentials and workflows were preserved. Docker Desktop was restarted when its daemon stopped during that run; no unrelated project configuration was edited.
- Exports **01–10** were imported. Error references pointed to the then-imported `TFAutoErrors90001`; **05–10** were published/active, **01–04** inactive. Confirm actual imported IDs on another installation.
- Telegram/global external automation remained disabled. Local AI was enabled independently with the already installed **qwen2.5:7b**; cloud enablement/consent stayed false.
- Containers reached Laravel through `host.docker.internal:8000` and Ollama through `host.docker.internal:11434`; host listeners remained loopback. The scheduler was running **at verification time**. The source Docker-facing API template uses port 8001; do not substitute it without checking the actual listener.

## Actual end-to-end summary

One synthetic ticket/request went through normal authenticated services. A temporary employee token was held in memory and revoked after enqueue; the synthetic account was disabled afterward. The synthetic ticket and recommendation were retained as evidence.

| Evidence | Recorded value |
|---|---|
| Ticket | **TCK-000009**, `55e7dd4c-0ca2-4ad7-8686-46b5d21cc22d` |
| AI request | `7d3b5a01-69d7-4bfc-a184-f110720feeae` |
| Successful n8n execution | **3** |
| Recommendation | `0841bf00-0e92-46d1-9b4b-59b73fba3e72`, **pending_review** |
| Provider/model | Ollama / `qwen2.5:7b` |
| Successful inference | 478 input / 212 output tokens, approximately 4.3 seconds |
| Ticket after result | Version **1**, no accepted recommendation and no posted reply |

The run verified **signed dispatch → signed authorized context claim → real local inference → signed callback → strict result validation → MySQL persistence**. Two rejected executions preceded the successful retry of the **same** request; this was not a first-attempt pass.

## Defects resolved during that run

1. Packaged runner startup expected a Python configuration entry. Its restricted runtime configuration was retained alongside JavaScript; no extra packages were installed and the AI workflows remained JavaScript.
2. The zero-source output schema had supplied the invented citation ID `none`. Laravel rejected the model's invalid citation. The schema was corrected to require zero citations when there are no sources, with no fabricated source ID; the retry then passed.

Temporary private diagnostic capture was removed. No sensitive payload, credential or signature is reproduced here. The resulting text was advisory and proposed troubleshooting not recorded as performed: transport/persistence proof is **not factual-accuracy or human-approval proof**.

## What this did not establish

No Telegram message, paid API call or additional model download occurred. AI workflows other than the summary were not separately exercised end to end. Dedicated n8n human owner-account completion was not confirmed. Later workflow 11, automatic new-ticket analysis, current UI layouts, LAN/TLS deployment and Android release distribution are outside this result. Current activation/health needs fresh operator observation, not an assumption from this historical record.

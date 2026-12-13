# Local AI workflow setup

Use [Installation §9](../docs/INSTALLATION.md#9-ollama-and-ai) for the complete Ollama/hardware/network/model steps, [§7](../docs/INSTALLATION.md#7-dedicated-n8n-and-workflows) for secure n8n import/activation, and [AI assistance](../docs/ai-assistant.md) for behavior and review rules. These are the canonical instructions; no second set of signing/startup steps is maintained here.

Required for the supplied local path:

1. Working Laravel/MySQL authentication and authorized synthetic ticket context.
2. Existing Ollama with **qwen2.5:7b**; reuse it rather than downloading another model.
3. Dedicated n8n **5689**, matching pinned runners and matching private HMAC credentials; preserve shared 5678.
4. Verified container→Laravel origin and container→Ollama route. Host Ollama defaults to 127.0.0.1:11434; container inference normally uses host.docker.internal:11434. Do not expose Ollama publicly.
5. Intended **06–10** imports with actual error workflow **05** assigned and production activation reviewed.
6. Separate AI enablement, selected local model/feature limits and a single working Laravel scheduler.

Telegram and global external Workflow Automation do **not** need to be enabled for local AI. Optional cloud configuration is neither required nor an automatic fallback. A health response/model listing is not an inference pass.

For a deliberate end-to-end check, submit one synthetic summary through an authenticated client and observe the persisted request, signed dispatch/claim, actual inference, validated signed callback and pending-review recommendation. Do not accept advice or post a reply simply to prove the pipeline. Review request errors before resubmitting.

The dated **11 December** record already proves one real summary using this model after two rejected attempts; other workflows/current changes need their own verification. [Evidence and limits](../docs/integration-verification.md). No model, service or workflow was changed during the documentation update.

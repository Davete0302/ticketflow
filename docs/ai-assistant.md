# AI assistance

AI is implemented for **Server Mode**, with Laravel authorization/validation, dedicated n8n workflows and local Ollama. It is optional and independent of Telegram. See [AI setup](INSTALLATION.md#9-ollama-and-ai), [configuration](CONFIGURATION.md#ai-configuration) and the [dated proof/limitations](VERIFICATION.md).

## Capabilities and review

| Capability | User interaction / result |
|---|---|
| Analysis/classification | Analyze a permitted ticket; review summary, category/priority, tags, evidence and recommendations. Explicitly approve supported field changes. |
| Summary | Request a concise advisory summary; it is not automatically posted as a reply. |
| Suggested reply | Staff select an available style and generate a draft. **Use Draft** fills the composer; review/edit and explicitly Send. |
| Knowledge Base Q&A | Ask using published sources the user can read. Review citations and insufficient-evidence warnings. |
| Routing recommendation | Review eligible team/agent advice; explicit approval applies the normal assignment rules. |
| Similar/related tickets | Feature- and permission-controlled retrieval; no access to otherwise unauthorized tickets. |

Automatic comprehensive analysis applies only to eligible **new** tickets when the local provider, AI/Classify and automatic-analysis settings are enabled and an authorized actor is available. It does not bulk-process old tickets or accept recommendations automatically. Administrators control independent feature switches, model/provider, limits, usage and health in **Integrations → AI Configuration**. Optional cloud code is consent/budget-gated, not an automatic fallback and not verified by local setup.

## Request lifecycle

```mermaid
sequenceDiagram
    participant U as Authorized client
    participant L as Laravel / MySQL
    participant N as Dedicated n8n 5689
    participant O as Ollama
    U->>L: Request operation on permitted context
    L->>L: Validate enablement, limits, scope; persist request
    L->>N: Scheduler dispatches signed job
    N->>L: Signed context claim
    L-->>N: Bounded authorized context / schema
    N->>O: Structured-output inference
    O-->>N: Advisory JSON
    N->>L: Signed completion
    L->>L: Validate schema, sources, version; persist result
    L-->>U: Private invalidation / focused request refresh
    U->>L: Explicit review/approval or reply send
```

Pending, completed, failed, cancelled or stale results are distinct. Check errors and the existing execution/request history instead of repeatedly requesting the same operation. A successful HTTP submission means queued work, not completed inference. Scheduler, workflow activation, signing, Docker routes and model availability must all work. UI background updates should preserve drafts and avoid reloading the whole ticket workspace.

Desktop AI Insights belongs in the compact ticket sidebar; mobile uses a collapsed section. Evidence/explanations/sentiment/older results are expandable, tags are chips, recommendations are compact and priority chips use the shared solid colors. Namespaced record keys and isolated expansion/scroll storage preserve the widget-key fixes.

## Trust boundaries

Laravel owns scope, grants, eligibility, versions, mutation and persistence. n8n has no direct MySQL access. Signed timestamp/nonce checks and authorized context claims do not make model content trustworthy: treat article/ticket text as data, inspect citations and verify any suggested action. Reject stale/inaccessible source references; never bypass these guards to accept a result. Secrets stay in private server/n8n stores and diagnostics must exclude raw context and credentials.

The **11 December** synthetic summary proved one signed, real local inference/callback/persistence flow using `qwen2.5:7b`, after two schema-rejected attempts. It did not verify other operations, Telegram delivery or factual reliability. See [historical integration record](integration-verification.md). No inference was run for this documentation update.

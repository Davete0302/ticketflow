import 'package:flutter/material.dart';
import 'stored_expansion_tile.dart';

class AutomationGuide extends StatelessWidget {
  const AutomationGuide({super.key});
  @override
  Widget build(BuildContext context) => StoredExpansionTile(
    storageId: 'automation-setup-guide',
    maintainState: true,
    title: const Text('Setup, Workflows & Troubleshooting'),
    children: [
      const Padding(
        padding: EdgeInsets.only(bottom: 16),
        child: SelectableText(
          'AI setup: import workflows 06–10 into dedicated n8n port 5689 and assign workflow 05 as their error workflow. Use the existing signing credentials and Docker-reachable Laravel API URL. Reuse installed Ollama and qwen2.5:7b; configure the container-reachable Ollama URL in the existing AI settings. Activate the AI production webhooks, enable local AI and the required features in AI Configuration, and run the Laravel scheduler. Test a synthetic ticket summary and confirm its callback and persisted result. AI does not require Telegram.',
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: SelectableText(
                'AI setup: import workflows 06–10 into dedicated n8n port 5689 and assign workflow 05 as their error workflow. Use the existing signing credentials and Docker-reachable Laravel API URL. Reuse installed Ollama and qwen2.5:7b; configure the container-reachable Ollama URL in the existing AI settings. Activate the AI production webhooks, enable local AI and the required features in AI Configuration, and run the Laravel scheduler. Test a synthetic ticket summary and confirm its callback and persisted result. AI does not require Telegram.',
              ),
            ),
            Text(
              "Workflow Automation vs. AI Automation",
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SelectableText(
              "External automation uses n8n for routing, critical-ticket alerts, SLA escalation and daily summaries. Local AI uses separate workflows 06–10 with Ollama for ticket analysis and drafts. Enable AI in AI Configuration independently of Telegram.",
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: SelectableText(
                'AI setup: import workflows 06–10 into dedicated n8n port 5689 and assign workflow 05 as their error workflow. Use the existing signing credentials and Docker-reachable Laravel API URL. Reuse installed Ollama and qwen2.5:7b; configure the container-reachable Ollama URL in the existing AI settings. Activate the AI production webhooks, enable local AI and the required features in AI Configuration, and run the Laravel scheduler. Test a synthetic ticket summary and confirm its callback and persisted result. AI does not require Telegram.',
              ),
            ),
            Text(
              "Requirements & Setup",
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SelectableText(
              "Use the dedicated TicketFlow n8n instance at http://127.0.0.1:5689. Preserve the shared instance on 5678. Start Docker Desktop, then run: docker compose --project-directory automation up -d. Configure matching signing credentials securely in the ignored Laravel and automation environment files; never paste keys into workflow nodes. Run the Laravel scheduler with: .\\scripts\\php.ps1 php backend/artisan schedule:work.",
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: SelectableText(
                'AI setup: import workflows 06–10 into dedicated n8n port 5689 and assign workflow 05 as their error workflow. Use the existing signing credentials and Docker-reachable Laravel API URL. Reuse installed Ollama and qwen2.5:7b; configure the container-reachable Ollama URL in the existing AI settings. Activate the AI production webhooks, enable local AI and the required features in AI Configuration, and run the Laravel scheduler. Test a synthetic ticket summary and confirm its callback and persisted result. AI does not require Telegram.',
              ),
            ),
            Text(
              "Import & Enable Workflows",
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SelectableText(
              "Import workflow 05 (error handler), then 01–04, and select 05 as their error workflow in n8n Settings. Configure production webhook URLs, signing and network access. Activate only the workflows you need. In TicketFlow configuration, enable the matching workflow switch and confirm readiness before enabling external automation globally. Telegram workflows require a bot credential in n8n plus an enabled, approved destination in TicketFlow. Leave Telegram disabled until credentials and destinations are ready.",
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: SelectableText(
                'AI setup: import workflows 06–10 into dedicated n8n port 5689 and assign workflow 05 as their error workflow. Use the existing signing credentials and Docker-reachable Laravel API URL. Reuse installed Ollama and qwen2.5:7b; configure the container-reachable Ollama URL in the existing AI settings. Activate the AI production webhooks, enable local AI and the required features in AI Configuration, and run the Laravel scheduler. Test a synthetic ticket summary and confirm its callback and persisted result. AI does not require Telegram.',
              ),
            ),
            Text(
              "01 · Ticket Routing",
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SelectableText(
              "Assigns eligible tickets using administrator-defined routing rules. Configure compatible categories, teams and support agents in Routing Rules, activate workflow 01 in n8n, then enable Routing. Laravel validates the assignment; existing permissions still apply.",
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: SelectableText(
                'AI setup: import workflows 06–10 into dedicated n8n port 5689 and assign workflow 05 as their error workflow. Use the existing signing credentials and Docker-reachable Laravel API URL. Reuse installed Ollama and qwen2.5:7b; configure the container-reachable Ollama URL in the existing AI settings. Activate the AI production webhooks, enable local AI and the required features in AI Configuration, and run the Laravel scheduler. Test a synthetic ticket summary and confirm its callback and persisted result. AI does not require Telegram.',
              ),
            ),
            Text(
              "02 · Critical Ticket Alerts",
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SelectableText(
              "Sends critical-ticket notifications to approved Telegram destinations. Configure the Telegram credential in n8n and select Critical for the approved destination. Activate workflow 02, then enable Critical alerts.",
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: SelectableText(
                'AI setup: import workflows 06–10 into dedicated n8n port 5689 and assign workflow 05 as their error workflow. Use the existing signing credentials and Docker-reachable Laravel API URL. Reuse installed Ollama and qwen2.5:7b; configure the container-reachable Ollama URL in the existing AI settings. Activate the AI production webhooks, enable local AI and the required features in AI Configuration, and run the Laravel scheduler. Test a synthetic ticket summary and confirm its callback and persisted result. AI does not require Telegram.',
              ),
            ),
            Text(
              "03 · SLA Escalation",
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SelectableText(
              "Delivers SLA approaching/breach notifications. Enable reviewed SLA policies and escalation thresholds, run the scheduler, configure an approved SLA destination and activate workflow 03 before enabling SLA automation. Business calendars and pauses remain controlled by Laravel.",
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: SelectableText(
                'AI setup: import workflows 06–10 into dedicated n8n port 5689 and assign workflow 05 as their error workflow. Use the existing signing credentials and Docker-reachable Laravel API URL. Reuse installed Ollama and qwen2.5:7b; configure the container-reachable Ollama URL in the existing AI settings. Activate the AI production webhooks, enable local AI and the required features in AI Configuration, and run the Laravel scheduler. Test a synthetic ticket summary and confirm its callback and persisted result. AI does not require Telegram.',
              ),
            ),
            Text(
              "04 · Daily Summary",
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SelectableText(
              "Sends a scheduled ticket summary to approved Telegram destinations. Set the daily time (Asia/Manila), configure a Daily destination, activate workflow 04 and enable Daily. The scheduler checks the configured schedule.",
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: SelectableText(
                'AI setup: import workflows 06–10 into dedicated n8n port 5689 and assign workflow 05 as their error workflow. Use the existing signing credentials and Docker-reachable Laravel API URL. Reuse installed Ollama and qwen2.5:7b; configure the container-reachable Ollama URL in the existing AI settings. Activate the AI production webhooks, enable local AI and the required features in AI Configuration, and run the Laravel scheduler. Test a synthetic ticket summary and confirm its callback and persisted result. AI does not require Telegram.',
              ),
            ),
            Text(
              "05 · Error Handler",
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SelectableText(
              "Records workflow failures and execution context. Activate the error workflow and select it in the Settings of every imported workflow. Review Execution History and Outbox Events for actual outcomes.",
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: SelectableText(
                'AI setup: import workflows 06–10 into dedicated n8n port 5689 and assign workflow 05 as their error workflow. Use the existing signing credentials and Docker-reachable Laravel API URL. Reuse installed Ollama and qwen2.5:7b; configure the container-reachable Ollama URL in the existing AI settings. Activate the AI production webhooks, enable local AI and the required features in AI Configuration, and run the Laravel scheduler. Test a synthetic ticket summary and confirm its callback and persisted result. AI does not require Telegram.',
              ),
            ),
            Text(
              "Connection Testing",
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SelectableText(
              "Endpoint checks do not prove signed workflow delivery. In PowerShell, run: Invoke-RestMethod http://127.0.0.1:5689/healthz. Verify Laravel /api/v1/health from inside the dedicated n8n container using the configured Docker-reachable API URL. Refresh Integration Status to inspect signing configuration and last delivery. For a full test, use a synthetic ticket with Routing only; confirm its signed dispatch, workflow execution and callback in history. Do not test Telegram until messaging is explicitly intended.",
            ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(bottom: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(bottom: 16),
              child: SelectableText(
                'AI setup: import workflows 06–10 into dedicated n8n port 5689 and assign workflow 05 as their error workflow. Use the existing signing credentials and Docker-reachable Laravel API URL. Reuse installed Ollama and qwen2.5:7b; configure the container-reachable Ollama URL in the existing AI settings. Activate the AI production webhooks, enable local AI and the required features in AI Configuration, and run the Laravel scheduler. Test a synthetic ticket summary and confirm its callback and persisted result. AI does not require Telegram.',
              ),
            ),
            Text(
              "Troubleshooting",
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 8),
            SelectableText(
              "No events: check global enablement, readiness, matching workflow switches and the scheduler. Connection failures: verify Docker networking; container localhost is not Windows localhost. Use the configured Docker-reachable Laravel listener, never expose the API broadly. Authorization failures: compare signing key IDs and timestamps without printing secrets. Missing executions: activate production webhooks, not webhook-test URLs, and configure error references. Review failed events before using eligible Retry; ambiguous deliveries must not be resent blindly. For AI failures, use AI Configuration and verify local Ollama/model availability separately.",
            ),
          ],
        ),
      ),
    ],
  );
}

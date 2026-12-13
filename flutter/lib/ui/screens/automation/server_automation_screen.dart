import '../../widgets/automation_readiness.dart';
import '../../widgets/automation_catalog.dart';
import '../../widgets/automation_guide.dart';
import '../../widgets/stored_expansion_tile.dart';
import '../../widgets/workspace_components.dart';
import '../../../core/formatting/display_format.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/providers/server_resource_provider.dart';
import '../../widgets/app_shell.dart';

class ServerAutomationScreen extends StatefulWidget {
  const ServerAutomationScreen({super.key});
  @override
  State<ServerAutomationScreen> createState() => _ServerAutomationScreenState();
}

class _ServerAutomationScreenState extends State<ServerAutomationScreen> {
  int page = 0;
  String tab = 'Overview';
  @override
  Widget build(BuildContext context) {
    final p = context.watch<ServerResourceProvider>();
    final data = p.data;
    final settings = data?['settings'] as Map?;
    return AppShell(
      destination: null,
      content: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            WorkspaceHeader(
              title: 'Automation',
              actions: [
                OutlinedButton(
                  onPressed: p.loading ? null : () => p.load(),
                  child: const Text('Refresh'),
                ),
                FilledButton(
                  onPressed: () =>
                      Navigator.of(context).pushNamed('/automation-settings'),
                  child: const Text('Configure Automation'),
                ),
              ],
            ),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final name in [
                    'Overview',
                    'Workflows',
                    'Setup Guide',
                    'Execution History',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: ChoiceChip(
                        label: Text(name),
                        selected: tab == name,
                        onSelected: (_) => setState(() => tab = name),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Offstage(
              offstage: tab != 'Setup Guide',
              child: const AutomationGuide(),
            ),
            const SizedBox(height: 16),
            if (p.loading) const LinearProgressIndicator(),
            if (p.error != null) Text(p.error!),
            if (data != null && settings != null) ...[
              AutomationCatalog(
                showSetup: tab == 'Setup Guide',
                showWorkflows: tab == 'Workflows',
                rows: data['catalog'] as List? ?? [],
                settings: settings,
                onRefresh: () => p.load(),
              ),
              const SizedBox(height: 16),
              if (tab == 'Overview') ...[
                AutomationReadiness(
                  settings: settings,
                  health: data['health'] as Map,
                  onSetup: () => setState(() => tab = 'Setup Guide'),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final entry in <String, String>{
                      'Automation': settings['enabled'] == true
                          ? 'Enabled'
                          : 'Disabled',
                      'Signed Delivery': Display.label(
                        (data['health'] as Map)['live_connection'],
                      ),
                      'Signing':
                          (data['health'] as Map)['signing_configured'] == true
                          ? 'Configured'
                          : 'Not Configured',
                      'Last Delivery': Display.date(
                        (data['health'] as Map)['last_delivery'],
                      ),
                    }.entries)
                      SizedBox(
                        width: 220,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  entry.key,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.labelMedium,
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  entry.value,
                                  style: Theme.of(
                                    context,
                                  ).textTheme.titleMedium,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final entry
                        in (settings['workflows'] as Map? ?? {}).entries)
                      Chip(
                        label: Text(
                          '${Display.label(entry.key)} · ${entry.value == true ? 'Enabled' : 'Disabled'}',
                        ),
                      ),
                  ],
                ),
                const Text(
                  'Workflow switches reflect TicketFlow configuration; remote activation is not inferred.',
                ),
                DisplayData(data['counts']),
                if ((data['events'] as List).isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'No outbox events yet. Eligible ticket events appear after automation is enabled.',
                    ),
                  ),
                const SizedBox(height: 16),
              ],
              if (tab == 'Execution History') ...[
                const Text('Recent Outbox Events'),
                for (final event in data['events'] as List)
                  ListTile(
                    title: Text(
                      '${Display.label(event['type'])} · ${Display.label(event['status'])}',
                    ),
                    trailing:
                        event['status'] == 'failed' &&
                            (event['attempts'] as num) < 10 &&
                            [
                              'temporary_network_failure',
                              'attempt_limit',
                            ].contains(event['last_result'])
                        ? TextButton(
                            onPressed: p.working
                                ? null
                                : () async {
                                    final result = await p.mutate(
                                      'automation/events/${event['id']}/retry',
                                      'POST',
                                      {},
                                    );
                                    if (result != null) await p.load();
                                  },
                            child: const Text('Retry Eligible Event'),
                          )
                        : null,
                    subtitle: Text(
                      'Attempts: ${Display.number(event['attempts'] as num?)} · ${Display.label(event['last_result'])}',
                    ),
                  ),
                StoredExpansionTile(
                  storageId: 'server-automation-screen-1',
                  maintainState: true,
                  title: const Text('Execution & Delivery History'),
                  children: [
                    const Text('Execution History'),
                    if ((data['executions'] as List).isEmpty)
                      const Text('No recorded workflow executions.'),
                    for (final e in data['executions'] as List)
                      ListTile(
                        title: Text(
                          '${Display.label(e['workflow'])} · ${Display.label(e['status'])}',
                        ),
                        subtitle: Text('${Display.date(e['created_at'])}'),
                      ),
                    const Text('Durable Delivery / Mutation Claims'),
                    for (final a in data['actions'] as List)
                      ListTile(
                        title: Text(Display.label(a['status'])),
                        subtitle: Text('${Display.date(a['created_at'])}'),
                      ),
                  ],
                ),
                Row(
                  children: [
                    TextButton(
                      onPressed: page == 0 || p.loading
                          ? null
                          : () {
                              page--;
                              p.load('automation?page=$page');
                            },
                      child: const Text('Previous'),
                    ),
                    Text('Page ${page + 1}'),
                    TextButton(
                      onPressed:
                          p.loading ||
                              ((data['events'] as List).length < 25 &&
                                  (data['executions'] as List).length < 25 &&
                                  (data['actions'] as List).length < 25)
                          ? null
                          : () {
                              page++;
                              p.load('automation?page=$page');
                            },
                      child: const Text('Next'),
                    ),
                  ],
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

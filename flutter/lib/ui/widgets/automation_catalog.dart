import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../../core/app_initializer.dart';
import '../../core/formatting/display_format.dart';
import 'stored_expansion_tile.dart';
import 'workspace_components.dart';

class AutomationCatalog extends StatefulWidget {
  const AutomationCatalog({
    super.key,
    required this.rows,
    required this.settings,
    required this.onRefresh,
    this.showSetup = true,
    this.showWorkflows = true,
  });
  final bool showSetup, showWorkflows;
  final List rows;
  final Map settings;
  final VoidCallback onRefresh;
  @override
  State<AutomationCatalog> createState() => _AutomationCatalogState();
}

class _AutomationCatalogState extends State<AutomationCatalog> {
  String kind = 'external';
  String? destination, message;
  bool busy = false;
  Future<void> test(Map target) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Send a real Telegram test message?'),
        content: Text(
          'Send one fixed synthetic message to ${target['id']} · ${target['chat_id']}? No ticket data is included. Verify the recipient. No automatic retries.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Confirm & Send One Test'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted || busy) return;
    setState(() {
      busy = true;
      message = null;
    });
    try {
      final result =
          await context.read<AppServices>().api!.request(
                'POST',
                'automation/telegram-test',
                body: {
                  'destination_id': target['id'],
                  'confirmed': true,
                  'request_id': const Uuid().v4(),
                },
              )
              as Map;
      if (mounted) {
        setState(() => message = result['message'] as String);
        widget.onRefresh();
      }
    } catch (_) {
      if (mounted)
        setState(
          () => message =
              'Test delivery was not confirmed. Check workflow 11, the destination chat and execution history before trying again.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final destinations = (widget.settings['destinations'] as List? ?? [])
        .where((d) => d['enabled'] == true && d['approved'] == true)
        .toList();
    final selected = destinations
        .where((d) => d['id'] == destination)
        .firstOrNull;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.showSetup)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Telegram Setup & Connection Test',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 16),
                  const SelectableText(
                    '1. Open verified @BotFather in Telegram; send /newbot and choose a name and unique bot username. Store the bot token only in an n8n Telegram credential. Never enter it in TicketFlow.\n\n2. Start the bot. Add it to your group if needed and allow sending messages. Use an n8n Telegram Trigger on your own chat/group to obtain its numeric chat ID from an incoming message. Remove any temporary trigger that conflicts with a production webhook.\n\n3. In Workflow Configuration, add the chat ID, scope and workflow selections. Enable and approve the destination after checking the recipient.\n\n4. Import the required workflows on dedicated n8n port 5689. Select the Telegram credential in each Telegram node, assign workflow 05 as the error handler and activate production workflows. Import and activate 11-telegram-connection-test.json for this test.\n\n5. Choose an approved destination and explicitly confirm one synthetic message. Check the chat and history. This confirms message delivery only; it does not test every automation rule.',
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SizedBox(
                        width: 280,
                        child: DropdownButtonFormField<String>(
                          initialValue: destination,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Approved Destination',
                          ),
                          items: [
                            for (final d in destinations)
                              DropdownMenuItem(
                                value: d['id'] as String,
                                child: Text(
                                  '${d['id']} · ${d['chat_id']}',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: busy
                              ? null
                              : (value) => setState(() => destination = value),
                        ),
                      ),
                      FilledButton.icon(
                        onPressed: selected == null || busy
                            ? null
                            : () => test(selected as Map),
                        icon: const Icon(Icons.send_outlined),
                        label: Text(
                          busy ? 'Sending…' : 'Test Telegram Message',
                        ),
                      ),
                    ],
                  ),
                  if (destinations.isEmpty)
                    const Text(
                      'Add an enabled, approved destination before testing.',
                    ),
                  if (message != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(message!),
                    ),
                ],
              ),
            ),
          ),
        if (widget.showWorkflows) ...[
          const SizedBox(height: 16),
          Text(
            'Implemented Workflows',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              ChoiceChip(
                label: const Text('Workflow Automation'),
                avatar: const Icon(Icons.hub_outlined, size: 18),
                selected: kind == 'external',
                onSelected: (_) => setState(() => kind = 'external'),
              ),
              ChoiceChip(
                label: const Text('AI Automation'),
                avatar: const Icon(Icons.auto_awesome_outlined, size: 18),
                selected: kind == 'ai',
                onSelected: (_) => setState(() => kind = 'ai'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) => Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final row in widget.rows.where(
                  (row) => row['kind'] == kind,
                ))
                  SizedBox(
                    width: constraints.maxWidth >= 850
                        ? (constraints.maxWidth - 16) / 2
                        : constraints.maxWidth,
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  row['kind'] == 'ai'
                                      ? Icons.auto_awesome_outlined
                                      : Icons.hub_outlined,
                                  size: 20,
                                  color: Theme.of(context).colorScheme.primary,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${row['number']} · ${row['name']}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text('${row['action']}'),
                            const SizedBox(height: 12),
                            WorkspaceStatus(
                              row['configuration'].toString().startsWith(
                                    'Enabled',
                                  )
                                  ? 'enabled'
                                  : row['configuration'].toString().startsWith(
                                      'Disabled',
                                    )
                                  ? 'disabled'
                                  : 'setup_required',
                            ),
                            const SizedBox(height: 12),
                            Text('Trigger: ${row['trigger']}'),
                            const SizedBox(height: 8),
                            StoredExpansionTile(
                              storageId:
                                  'workflow-requirements:${row['number']}',
                              title: const Text('Setup & Requirements'),
                              children: [
                                Text('${row['requirements']}'),
                                for (final (index, step)
                                    in (row['setup'] as List? ?? []).indexed)
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 8,
                                    ),
                                    child: Text('${index + 1}. $step'),
                                  ),
                                if (row['example'] != null)
                                  Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Text('Example: ${row['example']}'),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            TextButton.icon(
                              onPressed: () => Navigator.of(context).pushNamed(
                                row['kind'] == 'ai'
                                    ? '/ai-settings'
                                    : '/automation-settings',
                              ),
                              icon: Icon(
                                row['kind'] == 'ai'
                                    ? Icons.auto_awesome_outlined
                                    : Icons.settings_outlined,
                                size: 18,
                              ),
                              label: const Text('Configure'),
                            ),
                            StoredExpansionTile(
                              key: ValueKey((
                                'workflow-history',
                                row['number'],
                              )),
                              storageId: 'workflow-history:${row['number']}',
                              maintainState: true,
                              title: const Text('Recent Execution History'),
                              children: [
                                if ((row['history'] as List).isEmpty)
                                  const Text(
                                    'No recent recorded executions; remote activation is not confirmed.',
                                  ),
                                for (final run in row['history'] as List)
                                  ListTile(
                                    dense: true,
                                    title: WorkspaceStatus('${run['status']}'),
                                    subtitle: Text(
                                      Display.date(run['created_at']),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

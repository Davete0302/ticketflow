import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_initializer.dart';
import '../../core/network/api_client.dart';
import '../../core/formatting/display_format.dart';
import 'workspace_components.dart';

class AutomationReadiness extends StatefulWidget {
  const AutomationReadiness({
    super.key,
    required this.settings,
    required this.health,
    required this.onSetup,
  });
  final Map settings, health;
  final VoidCallback onSetup;
  @override
  State<AutomationReadiness> createState() => _AutomationReadinessState();
}

class _AutomationReadinessState extends State<AutomationReadiness> {
  bool checking = false;
  Map? result;
  String? error;
  Future<void> check() async {
    if (checking) return;
    setState(() {
      checking = true;
      error = null;
    });
    try {
      final data =
          await context.read<AppServices>().api!.request(
                'POST',
                'automation/check-connection',
                body: {},
              )
              as Map;
      if (mounted) setState(() => result = data);
    } catch (e) {
      if (mounted)
        setState(
          () => error = e is ApiFailure
              ? e.message
              : 'Connection check could not complete. Check server access and configuration.',
        );
    } finally {
      if (mounted) setState(() => checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final flows = widget.settings['workflows'] as Map,
        rules = widget.settings['rules'] as List,
        destinations = widget.settings['destinations'] as List;
    final checks = <String, bool>{
      'Signing configured': widget.health['signing_configured'] == true,
      'Operator setup confirmation': widget.settings['ready'] == true,
      if (flows['routing'] == true)
        'Enabled routing rule': rules.any((r) => r['enabled'] == true),
      for (final flow in ['critical', 'sla', 'daily'])
        if (flows[flow] == true)
          '${Display.label(flow)} approved destination': destinations.any(
            (d) =>
                d['enabled'] == true &&
                d['approved'] == true &&
                (d['workflows'] as List).contains(flow),
          ),
    };
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Setup Readiness & Connection',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 16,
              runSpacing: 12,
              children: [
                for (final entry in checks.entries)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(entry.key),
                      const SizedBox(width: 8),
                      WorkspaceStatus(entry.value ? 'configured' : 'missing'),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                OutlinedButton(
                  onPressed: widget.onSetup,
                  child: const Text('Review Setup'),
                ),
                OutlinedButton.icon(
                  onPressed: checking ? null : check,
                  icon: const Icon(Icons.network_check),
                  label: Text(checking ? 'Checking…' : 'Check n8n Connection'),
                ),
              ],
            ),
            const SizedBox(height: 12),
            if (error != null)
              Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (result == null)
              const Text(
                'Connection is unverified in this session. Readiness does not verify remote activation, signed delivery or Telegram credentials.',
              )
            else ...[
              WorkspaceStatus(
                result!['reachable'] == true ? 'healthy' : 'unreachable',
              ),
              const SizedBox(height: 8),
              Text(result!['message'] as String),
              Text(
                'Checked ${Display.date(result!['checked_at'])}',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

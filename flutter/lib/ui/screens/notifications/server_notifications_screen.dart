import '../../widgets/admin_components.dart';
import '../administration/sla_policy_editor.dart';
import '../../widgets/workspace_components.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/formatting/display_format.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/app_initializer.dart';
import '../../../core/providers/server_notifications_provider.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/ticket_badge.dart';

class ServerNotificationBell extends StatelessWidget {
  const ServerNotificationBell({super.key});
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ServerNotificationsProvider>();
    return IconButton(
      tooltip: 'Notifications (${provider.unread} unread)',
      onPressed: () => Navigator.of(context).pushNamed('/notifications'),
      icon: Badge(
        label: Text('${provider.unread}'),
        isLabelVisible: provider.unread > 0,
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}

class ServerNotificationScreen extends StatefulWidget {
  const ServerNotificationScreen({super.key});
  @override
  State<ServerNotificationScreen> createState() =>
      _ServerNotificationScreenState();
}

class _ServerNotificationScreenState extends State<ServerNotificationScreen> {
  ServerNotificationsProvider? _provider;
  @override
  void dispose() {
    _provider?.viewing = false;
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.read<AppServices>().isServer) {
        _provider = context.read<ServerNotificationsProvider>();
        _provider!.viewing = true;
        _provider!.load(0);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!context.read<AppServices>().isServer)
      return const AppShell(
        destination: null,
        pageTitle: 'Notifications',
        content: Text('Notifications are available in Server Mode only.'),
      );
    final provider = context.watch<ServerNotificationsProvider>();
    return AppShell(
      destination: null,
      pageTitle: 'Notifications',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 12,
            children: [
              Text(
                '${provider.unread} unread',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              OutlinedButton(
                onPressed: provider.loading ? null : () => provider.load(),
                child: const Text('Refresh'),
              ),
              FilledButton(
                onPressed: provider.working ? null : () => provider.read(null),
                child: const Text('Mark All As Read'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            segments: const [
              ButtonSegment(value: false, label: Text('All')),
              ButtonSegment(value: true, label: Text('Unread')),
            ],
            selected: {provider.unreadOnly},
            onSelectionChanged: (values) => provider.filter(values.first),
          ),
          const SizedBox(height: 12),
          if (provider.loading) const LinearProgressIndicator(),
          if (provider.error != null) Text(provider.error!),
          if (!provider.loading && provider.items.isEmpty)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text('No authorized notifications.'),
            ),
          for (final item in provider.items)
            Card(
              color: item['read_at'] == null
                  ? Theme.of(
                      context,
                    ).colorScheme.primaryContainer.withValues(alpha: .4)
                  : Theme.of(context).colorScheme.surface,
              child: ListTile(
                leading: Icon(
                  '${item['kind']}'.contains('sla')
                      ? Icons.timer_outlined
                      : '${item['kind']}'.contains('assign')
                      ? Icons.person_outline
                      : '${item['kind']}'.contains('reply')
                      ? Icons.chat_bubble_outline
                      : Icons.notifications_outlined,
                ),
                title: Row(
                  children: [
                    if (item['read_at'] == null) ...[
                      Icon(
                        Icons.circle,
                        size: 8,
                        color: Theme.of(context).colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Expanded(
                      child: Text(
                        item['title'] as String,
                        style: TextStyle(
                          fontWeight: item['read_at'] == null
                              ? FontWeight.w700
                              : FontWeight.w400,
                        ),
                      ),
                    ),
                  ],
                ),
                subtitle: Text(
                  '${item['ticket_reference'] ?? ''} · ${item['ticket_title'] ?? ''}\n${ticketDate(DateTime.parse(item['created_at'] as String))}',
                ),
                onTap: provider.working
                    ? null
                    : () async {
                        final success = await provider.read(
                          item['id'] as String,
                        );
                        if (success && context.mounted)
                          Navigator.of(
                            context,
                          ).pushNamed('/tickets/${item['ticket_id']}');
                      },
                trailing: item['read_at'] == null
                    ? IconButton(
                        tooltip: 'Mark Read',
                        onPressed: provider.working
                            ? null
                            : () => provider.read(item['id'] as String),
                        icon: const Icon(Icons.done),
                      )
                    : null,
              ),
            ),
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton(
                onPressed: provider.loading || provider.page == 0
                    ? null
                    : () => provider.load(provider.page - 1),
                child: const Text('Previous'),
              ),
              Text(
                'Page ${provider.page + 1} · ${provider.total} notifications',
              ),
              OutlinedButton(
                onPressed:
                    provider.loading ||
                        (provider.page + 1) * 25 >= provider.total
                    ? null
                    : () => provider.load(provider.page + 1),
                child: const Text('Next'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ServerSlaSummary extends StatelessWidget {
  const ServerSlaSummary({super.key, required this.sla, this.compact = false});
  final Map<String, dynamic>? sla;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    if (sla == null) return const SizedBox.shrink();
    if (sla!['tracked'] != true)
      return compact
          ? const SizedBox.shrink()
          : const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'SLA untracked: no policy was applied to this cycle.',
                ),
              ),
            );
    final response = sla!['response'] as Map,
        resolution = sla!['resolution'] as Map,
        breached =
            response['breached'] == true || resolution['breached'] == true;
    if (compact)
      return breached
          ? const Text(
              'SLA overdue',
              style: TextStyle(color: Colors.deepOrange, fontSize: 12),
            )
          : Text(
              resolution['paused'] == true
                  ? 'SLA paused'
                  : resolution['completed'] == true
                  ? 'SLA completed'
                  : 'SLA ${Display.duration(resolution['remaining_business_seconds'] as num)} remaining',
              style: Theme.of(context).textTheme.labelSmall,
            );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'SLA · Cycle ${sla!['cycle']}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            Text('${sla!['policy_name']} · Calendar ${sla!['timezone']}'),
            const Text('Deadlines displayed in Asia/Manila'),
            for (final entry in {
              'First response': response,
              'Resolution': resolution,
            }.entries) ...[
              const SizedBox(height: 12),
              Text(entry.key, style: Theme.of(context).textTheme.titleMedium),
              Text(
                entry.value['required'] != true
                    ? 'Already responded in an earlier cycle'
                    : entry.value['completed'] == true
                    ? 'Completed'
                    : entry.value['stopped'] == true
                    ? 'Stopped without recorded completion'
                    : entry.value['paused'] == true
                    ? 'Paused awaiting requester'
                    : 'Running',
              ),
              if (entry.value['due_at'] != null)
                Text(
                  'Deadline: ${ticketDate(DateTime.parse(entry.value['due_at'] as String))}',
                ),
              Text(
                'Remaining ${Display.duration(entry.value['remaining_business_seconds'] as num)} · Target ${Display.duration((entry.value['target_minutes'] as num) * 60)} · Overdue ${Display.duration(entry.value['overdue_business_seconds'] as num)}',
              ),
              if (entry.value['breached'] == true)
                const Text(
                  'BREACHED',
                  style: TextStyle(color: Colors.deepOrange),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class ServerSlaPolicyScreen extends StatefulWidget {
  const ServerSlaPolicyScreen({super.key});
  @override
  State<ServerSlaPolicyScreen> createState() => _ServerSlaPolicyScreenState();
}

class _ServerSlaPolicyScreenState extends State<ServerSlaPolicyScreen> {
  String search = '';
  String? status, type;
  int page = 0;
  Future<void> edit([Map<String, dynamic>? policy]) async {
    final row =
        policy ??
        <String, dynamic>{
          'name': '',
          'ticket_type': 'both',
          'priority': 'all',
          'team_id': null,
          'active': false,
          'response_minutes': 240,
          'resolution_minutes': 1440,
          'calendar': {
            'timezone': 'Asia/Manila',
            'weekdays': [1, 2, 3, 4, 5],
            'start': '09:00',
            'end': '17:00',
            'always_open': false,
          },
          'rules': [],
        };
    await showDialog<bool>(
      context: context,
      builder: (_) => SlaPolicyEditor(
        policy: row,
        provider: context.read<ServerSlaPolicyProvider>(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ServerSlaPolicyProvider>();
    const rank = {'critical': 0, 'high': 1, 'medium': 2, 'low': 3, 'all': 4};
    final rows =
        provider.policies
            .where(
              (p) =>
                  (p['name'] as String).toLowerCase().contains(
                    search.toLowerCase(),
                  ) &&
                  (status == null ||
                      ((p['active'] == true || p['active'] == 1) ==
                          (status == 'active'))) &&
                  (type == null || p['ticket_type'] == type),
            )
            .toList()
          ..sort((a, b) {
            final compared = (rank[a['priority']] ?? 5).compareTo(
              rank[b['priority']] ?? 5,
            );
            return compared != 0
                ? compared
                : (a['name'] as String).compareTo(b['name'] as String);
          });
    final last = rows.isEmpty ? 0 : (rows.length - 1) ~/ 25,
        current = page > last ? last : page,
        visible = rows.skip(current * 25).take(25);
    Widget priority(Map policy) => policy['priority'] == 'all'
        ? const WorkspaceStatus('all_priorities')
        : TicketBadge.priority(
            TicketPriority.values.firstWhere(
              (p) => p.code == policy['priority'],
            ),
          );
    return AppShell(
      destination: null,
      pageTitle: 'SLA Policies',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WorkspaceHeader(
            title: 'SLA Policies',
            actions: [
              OutlinedButton(
                onPressed: provider.busy ? null : provider.load,
                child: const Text('Refresh'),
              ),
              FilledButton.icon(
                onPressed: provider.busy ? null : () => edit(),
                icon: const Icon(Icons.add),
                label: const Text('Create Policy'),
              ),
            ],
          ),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: LayoutBuilder(
                builder: (context, bounds) => Wrap(
                  spacing: 12,
                  runSpacing: 16,
                  children: [
                    SizedBox(
                      width: bounds.maxWidth >= 750
                          ? bounds.maxWidth - 400
                          : bounds.maxWidth,
                      child: TextField(
                        decoration: const InputDecoration(
                          labelText: 'Search Policies',
                          prefixIcon: Icon(Icons.search),
                        ),
                        onChanged: (value) => setState(() {
                          search = value;
                          page = 0;
                        }),
                      ),
                    ),
                    SizedBox(
                      width: 188,
                      child: DropdownButtonFormField<String>(
                        initialValue: status,
                        isExpanded: true,
                        decoration: const InputDecoration(labelText: 'Status'),
                        items: const [
                          DropdownMenuItem(
                            value: null,
                            child: Text('All Statuses'),
                          ),
                          DropdownMenuItem(
                            value: 'active',
                            child: Text('Active'),
                          ),
                          DropdownMenuItem(
                            value: 'inactive',
                            child: Text('Inactive'),
                          ),
                        ],
                        onChanged: (value) => setState(() {
                          status = value;
                          page = 0;
                        }),
                      ),
                    ),
                    SizedBox(
                      width: 188,
                      child: DropdownButtonFormField<String>(
                        initialValue: type,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Ticket Type',
                        ),
                        items: const [
                          DropdownMenuItem(
                            value: null,
                            child: Text('All Types'),
                          ),
                          DropdownMenuItem(
                            value: 'both',
                            child: Text('Both Types'),
                          ),
                          DropdownMenuItem(
                            value: 'internal_it',
                            child: Text('Internal IT'),
                          ),
                          DropdownMenuItem(
                            value: 'customer_support',
                            child: Text('Customer Support'),
                          ),
                        ],
                        onChanged: (value) => setState(() {
                          type = value;
                          page = 0;
                        }),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            '${provider.policies.where((p) => p['active'] == true || p['active'] == 1).length} active · ${provider.policies.where((p) => p['active'] != true && p['active'] != 1).length} inactive. Sorted by priority severity. Existing cycle snapshots are retained.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          if (provider.busy) const LinearProgressIndicator(),
          if (provider.error != null)
            Text(
              provider.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          LayoutBuilder(
            builder: (context, bounds) {
              if (bounds.maxWidth < 750)
                return Column(
                  children: [
                    for (final policy in visible)
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                policy['name'] as String,
                                style: Theme.of(context).textTheme.titleMedium,
                              ),
                              const SizedBox(height: 12),
                              Wrap(
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  priority(policy),
                                  WorkspaceStatus(
                                    policy['ticket_type'] as String,
                                  ),
                                  WorkspaceStatus(
                                    policy['active'] == true ||
                                            policy['active'] == 1
                                        ? 'active'
                                        : 'inactive',
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'Response: ${policy['response_minutes']} business min\nResolution: ${policy['resolution_minutes']} business min',
                              ),
                              Text(
                                '${policy['calendar']['timezone']} · ${policy['calendar']['always_open'] == true ? '24/7' : '${policy['calendar']['start']}–${policy['calendar']['end']}'}',
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: TextButton(
                                  onPressed: provider.busy
                                      ? null
                                      : () => edit(policy),
                                  child: const Text('Edit Policy'),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                );
              return AdminTableSurface(
                child: DataTable(
                  dataRowMinHeight: 64,
                  dataRowMaxHeight: 88,
                  columns: const [
                    DataColumn(label: Text('Policy')),
                    DataColumn(label: Text('Ticket Type')),
                    DataColumn(label: Text('Priority')),
                    DataColumn(label: Text('Response')),
                    DataColumn(label: Text('Resolution')),
                    DataColumn(label: Text('Status')),
                    DataColumn(label: Text('Actions')),
                  ],
                  rows: [
                    for (final policy in visible)
                      DataRow(
                        cells: [
                          DataCell(
                            SizedBox(
                              width: 230,
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    policy['name'] as String,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleSmall,
                                  ),
                                  Text(
                                    '${policy['calendar']['timezone']} · ${policy['calendar']['always_open'] == true ? '24/7' : '${policy['calendar']['start']}–${policy['calendar']['end']}'}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          DataCell(
                            WorkspaceStatus(policy['ticket_type'] as String),
                          ),
                          DataCell(priority(policy)),
                          DataCell(
                            Text('${policy['response_minutes']} business min'),
                          ),
                          DataCell(
                            Text(
                              '${policy['resolution_minutes']} business min',
                            ),
                          ),
                          DataCell(
                            WorkspaceStatus(
                              policy['active'] == true || policy['active'] == 1
                                  ? 'active'
                                  : 'inactive',
                            ),
                          ),
                          DataCell(
                            TextButton(
                              onPressed: provider.busy
                                  ? null
                                  : () => edit(policy),
                              child: const Text('Edit Policy'),
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
              );
            },
          ),
          if (rows.isEmpty && !provider.busy)
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No matching SLA policies. Clear filters or create a reviewed policy.',
              ),
            ),
          AdminPager(
            total: rows.length,
            page: current,
            onPage: (value) => setState(() => page = value),
          ),
        ],
      ),
    );
  }
}

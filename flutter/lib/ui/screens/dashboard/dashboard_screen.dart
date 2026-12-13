import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/providers/report_provider.dart';
import '../../../core/formatting/display_format.dart';
import '../../../core/models/ticket.dart';
import '../../widgets/analytics.dart';
import '../../widgets/ticket_badge.dart';

class DashboardScreen extends StatelessWidget {
  const DashboardScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final p = context.watch<ReportProvider>(), d = p.data;
    int status(String key) =>
        d?.status
            .where((g) => g.label == key)
            .fold<int>(0, (s, g) => s + g.count) ??
        0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 12,
          runSpacing: 10,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Support Overview',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const Text('Your authorized ticket workspace, at a glance.'),
              ],
            ),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: p.loading ? null : () => p.load(),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh'),
                ),
                FilledButton.icon(
                  onPressed: () => Navigator.pushNamed(context, '/reports'),
                  icon: const Icon(Icons.insights_outlined),
                  label: const Text('Reports'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 20),
        if (p.loading) const LinearProgressIndicator(),
        if (p.error != null)
          Text(
            p.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (d != null) ...[
          AnalyticsGrid(
            minimum: 180,
            children: [
              KpiCard(
                'Total Tickets',
                Display.number(d.total),
                icon: Icons.confirmation_number_outlined,
                color: Analytics.colors[0],
              ),
              KpiCard(
                'Open Tickets',
                Display.number(status('open')),
                icon: Icons.inbox_outlined,
                color: Analytics.colors[0],
              ),
              KpiCard(
                'In Progress',
                Display.number(status('in_progress')),
                icon: Icons.timelapse,
                color: Analytics.colors[1],
              ),
              KpiCard(
                'Pending',
                Display.number(status('pending')),
                icon: Icons.pause_circle_outline,
                color: Analytics.colors[2],
              ),
              KpiCard(
                'Resolved',
                Display.number(status('resolved')),
                icon: Icons.task_alt,
                color: Analytics.colors[3],
              ),
              KpiCard(
                'Unassigned',
                Display.number(d.unassigned),
                icon: Icons.person_search_outlined,
                color: Analytics.colors[5],
              ),
            ],
          ),
          const SizedBox(height: 16),
          ChartPanel(
            'Requires Attention',
            child: Wrap(
              spacing: 24,
              runSpacing: 8,
              children: [
                Text(
                  '${Display.number(d.priority.where((g) => g.label == 'critical').fold<int>(0, (s, g) => s + g.count))} critical tickets',
                  style: TextStyle(color: Analytics.colors[5]),
                ),
                TextButton.icon(
                  onPressed: () => Navigator.pushNamed(context, '/tickets'),
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  label: const Text('Open Ticket Workspace'),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          AnalyticsGrid(
            children: [
              DistributionChart('Ticket Status', d.status, donut: true),
              DistributionChart('Priority Distribution', d.priority),
              DistributionChart('Categories', d.categories),
            ],
          ),
          const SizedBox(height: 16),
          if (p.trendData != null)
            AnalyticsGrid(
              children: [
                TicketTrend(
                  p.trendData!.created,
                  p.trendData!.resolved,
                  periodLabel: 'Last 30 Days',
                ),
                DistributionChart('Current Agent Workload', d.workload),
              ],
            ),
          const SizedBox(height: 16),
          AnalyticsGrid(
            minimum: 400,
            children: [
              ChartPanel(
                'Recent Tickets',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(
                      alignment: Alignment.centerRight,
                      child: TextButton(
                        onPressed: () =>
                            Navigator.pushNamed(context, '/tickets'),
                        child: const Text('View All Tickets'),
                      ),
                    ),
                    if (p.recentTicketsError != null)
                      Text(p.recentTicketsError!),
                    RecentTicketTable(p.recentTickets.take(6).toList()),
                  ],
                ),
              ),
              ChartPanel(
                'Recent Activity',
                child: Column(
                  children: [
                    if (d.recent.isEmpty) const Text('No recent activity.'),
                    for (final e in d.recent)
                      ActivityTimelineEntry(
                        description: e.$2,
                        actor: e.$3,
                        time: e.$4,
                        ticket: p.recentTickets
                            .where((t) => t.id == e.$1)
                            .firstOrNull,
                        onTap: () =>
                            Navigator.pushNamed(context, '/tickets/${e.$1}'),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class RecentTicketTable extends StatelessWidget {
  const RecentTicketTable(this.tickets, {super.key});
  final List<Ticket> tickets;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, c) {
      if (tickets.isEmpty)
        return const Padding(
          padding: EdgeInsets.all(20),
          child: Text('No recent tickets available.'),
        );
      void open(Ticket t) =>
          Navigator.of(context).pushNamed('/tickets/${t.id}');
      if (c.maxWidth < 1050)
        return Column(
          children: [
            for (final t in tickets)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(vertical: 4),
                dense: true,
                onTap: () => open(t),
                title: Text(
                  '${t.reference} · ${t.title}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      children: [
                        TicketBadge.status(t.status),
                        TicketBadge.priority(t.priority),
                      ],
                    ),
                    Text(
                      '${t.categoryName} · ${t.assigneeName ?? 'Unassigned'}',
                    ),
                    Text(
                      Display.date(t.updatedAt),
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ],
                ),
              ),
          ],
        );
      return DataTable(
        showCheckboxColumn: false,
        columnSpacing: 16,
        columns: [
          for (final title in [
            'Ticket',
            'Status',
            'Priority',
            'Category',
            'Assigned Agent',
            'Updated',
          ])
            DataColumn(label: Text(title)),
        ],
        rows: [
          for (final t in tickets)
            DataRow(
              onSelectChanged: (_) => open(t),
              cells: [
                DataCell(
                  SizedBox(
                    width: c.maxWidth * .23,
                    child: Text(
                      '${t.reference}\n${t.title}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                DataCell(TicketBadge.status(t.status)),
                DataCell(TicketBadge.priority(t.priority)),
                DataCell(
                  SizedBox(
                    width: c.maxWidth * .12,
                    child: Text(
                      t.categoryName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                DataCell(
                  SizedBox(
                    width: c.maxWidth * .12,
                    child: Text(
                      t.assigneeName ?? 'No Assignment',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
                DataCell(
                  Text(
                    Display.date(t.updatedAt),
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
              ],
            ),
        ],
      );
    },
  );
}

class ActivityTimelineEntry extends StatelessWidget {
  const ActivityTimelineEntry({
    super.key,
    required this.description,
    required this.actor,
    required this.time,
    this.ticket,
    required this.onTap,
  });
  final String description, actor;
  final DateTime time;
  final Ticket? ticket;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) {
    final match = RegExp(
      r'^(open|in_progress|pending|resolved|closed|cancelled) → (open|in_progress|pending|resolved|closed|cancelled)(?::\s?([\s\S]*))?$',
    ).firstMatch(description);
    final title = match == null
        ? description
        : 'Ticket moved from ${Display.label(match[1])} to ${Display.label(match[2])}.';
    final reason = match?.group(3);
    final icon = match != null
        ? Icons.swap_horiz
        : switch (description) {
            'Ticket created.' => Icons.add_circle_outline,
            'Assignment updated.' => Icons.person_outline,
            'Public reply added.' => Icons.chat_bubble_outline,
            'Internal note added.' => Icons.sticky_note_2_outlined,
            _ => Icons.history,
          };
    final color = match == null
        ? Analytics.colors[0]
        : Analytics.color(match[2]!, 0);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 3, right: 12),
              child: Icon(icon, size: 20, color: color),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: Theme.of(context).textTheme.bodyMedium),
                  if (ticket != null)
                    Text(
                      '${ticket!.reference} · ${ticket!.title}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelMedium,
                    ),
                  if (match != null)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Wrap(
                        spacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          StatusPill(match[1]!),
                          const Icon(Icons.arrow_forward, size: 13),
                          StatusPill(match[2]!),
                        ],
                      ),
                    ),
                  if (reason != null && reason.isNotEmpty)
                    Text(
                      'Reason: $reason',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  Text(
                    '$actor · ${Display.date(time)}',
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

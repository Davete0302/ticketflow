import '../../widgets/stored_expansion_tile.dart';
import '../../../core/formatting/display_format.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/app_initializer.dart';
import '../../../core/network/remote_reporting_services.dart';
import '../../../core/providers/server_resource_provider.dart';
import '../../../core/services/report_service.dart';
import '../../widgets/analytics.dart';

class ServerEnhancedReports extends StatelessWidget {
  const ServerEnhancedReports({
    super.key,
    required this.filter,
    required this.tab,
    this.interval = 'day',
    this.teamId,
    this.refresh = 0,
  });
  final ReportFilter filter;
  final String tab, interval;
  final String? teamId;
  final int refresh;
  @override
  Widget build(BuildContext context) {
    final api = context.read<AppServices>().api;
    if (api == null) return const SizedBox();
    final query = Uri(
      queryParameters: {
        ...reportQuery(filter),
        'interval': interval,
        if (teamId != null && tab != 'Overview') 'team_id': teamId!,
      },
    ).query;
    return ChangeNotifierProvider(
      create: (_) =>
          ServerResourceProvider(api, 'reports/enhanced?$query', 'report')
            ..load(),
      child: _EnhancedContent(query: query, tab: tab, refresh: refresh),
    );
  }
}

class _EnhancedContent extends StatefulWidget {
  const _EnhancedContent({
    required this.query,
    required this.tab,
    required this.refresh,
  });
  final String query, tab;
  final int refresh;
  @override
  State<_EnhancedContent> createState() => _EnhancedContentState();
}

class _EnhancedContentState extends State<_EnhancedContent> {
  @override
  void didUpdateWidget(covariant _EnhancedContent old) {
    super.didUpdateWidget(old);
    if (old.query != widget.query || old.refresh != widget.refresh)
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted)
          context.read<ServerResourceProvider>().load(
            'reports/enhanced?${widget.query}',
          );
      });
  }

  List<GroupCount> groups(Map data, String key) => [
    for (final row in data[key] as List)
      GroupCount(
        row['label'] as String,
        (row['count'] ?? row['resolved_tickets']) as int,
      ),
  ];
  @override
  Widget build(BuildContext context) {
    final p = context.watch<ServerResourceProvider>(), d = p.data;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (p.loading) const LinearProgressIndicator(),
        if (p.error != null)
          Text(
            p.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (d != null) ...[
          if (widget.tab == 'Overview')
            AnalyticsGrid(
              minimum: 220,
              children: [
                KpiCard(
                  'Overdue Tickets',
                  Display.number(d['overdue_open_tickets'] as num?),
                  icon: Icons.warning_amber_rounded,
                  color: Analytics.colors[5],
                ),
                KpiCard(
                  'SLA Coverage',
                  (d['cohort_tickets'] as num) == 0
                      ? 'Not Available'
                      : Display.percent(
                          (d['tickets_with_tracked_cycles'] as num) /
                              (d['cohort_tickets'] as num) *
                              100,
                        ),
                  icon: Icons.verified_outlined,
                  color: Analytics.colors[1],
                  note: 'Tickets with tracked cycles / creation cohort',
                ),
              ],
            ),
          if (widget.tab == 'SLA Performance') ...[
            if (d['tracked_cycles'] == 0)
              const ChartPanel(
                'No Tracked SLA Cycles',
                child: Text(
                  'This scope has no tracked SLA cycles. Compliance is not available.',
                ),
              )
            else ...[
              AnalyticsGrid(
                minimum: 220,
                children: [
                  KpiCard(
                    'Tracked Cycles',
                    Display.number(d['tracked_cycles'] as num?),
                    icon: Icons.track_changes,
                    color: Analytics.colors[0],
                  ),
                  KpiCard(
                    'Untracked Cycles',
                    Display.number(d['untracked_cycles'] as num?),
                    icon: Icons.remove_circle_outline,
                    color: Analytics.colors[4],
                  ),
                ],
              ),
              const SizedBox(height: 16),
              AnalyticsGrid(
                children: [
                  for (final key in ['response', 'resolution'])
                    Builder(
                      builder: (context) {
                        final m = d[key] as Map;
                        return ChartPanel(
                          key == 'response'
                              ? 'First Response Compliance'
                              : 'Resolution Compliance',
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                Display.percent(
                                  m['compliance_percent'] as num?,
                                ),
                                style: Theme.of(context).textTheme.headlineLarge
                                    ?.copyWith(color: Analytics.colors[3]),
                              ),
                              const SizedBox(height: 14),
                              for (final entry in {
                                'Completed Obligations': Display.number(
                                  m['completed'] as num?,
                                ),
                                'Breached Obligations': Display.number(
                                  m['breached_obligations'] as num?,
                                ),
                                'Ongoing': Display.number(m['ongoing'] as num?),
                                'Stopped Incomplete': Display.number(
                                  m['stopped_incomplete'] as num?,
                                ),
                                'Average Business Time': Display.duration(
                                  m['average_business_hours'] == null
                                      ? null
                                      : (m['average_business_hours'] as num) *
                                            3600,
                                ),
                              }.entries)
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 5,
                                  ),
                                  child: Row(
                                    children: [
                                      Expanded(child: Text(entry.key)),
                                      Text(entry.value),
                                    ],
                                  ),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                ],
              ),
            ],
          ],
          if (widget.tab == 'Ticket Trends') ...[
            TicketTrend(groups(d, 'created'), groups(d, 'resolved')),
            const SizedBox(height: 16),
            AnalyticsGrid(
              children: [
                DistributionChart(
                  'Ticket Aging · Calendar Days',
                  groups(d, 'aging'),
                ),
                DistributionChart('Ticket Types', groups(d, 'types')),
              ],
            ),
          ],
          if (widget.tab == 'Agent Performance')
            ChartPanel(
              'Agent Workload and Resolution Activity',
              child: LayoutBuilder(
                builder: (context, c) {
                  final rows = d['agents'] as List;
                  if (rows.isEmpty)
                    return const Text(
                      'No staff-scoped agent data for these filters.',
                    );
                  if (c.maxWidth < 760)
                    return Column(
                      children: [
                        for (final a in rows)
                          ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(a['name'] as String),
                            subtitle: Text(
                              'Assigned ${Display.number(a['currently_assigned_tickets'] as num?)} · Unresolved ${Display.number(a['current_unresolved_workload'] as num?)}\nSLA breaches ${Display.number(a['assigned_tickets_with_sla_breaches'] as num?)} · Resolution events ${Display.number(a['recorded_resolution_events'] as num?)}\nTickets resolved as actor ${Display.number(a['tickets_resolved_by_recorded_actor'] as num?)}',
                            ),
                          ),
                      ],
                    );
                  return SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: DataTable(
                      columns: [
                        for (final h in [
                          'Agent',
                          'Assigned',
                          'Unresolved',
                          'SLA Breaches',
                          'Resolution Events',
                          'Tickets Resolved as Actor',
                          'Avg. Business Time · Current Ownership',
                        ])
                          DataColumn(label: Text(h)),
                      ],
                      rows: [
                        for (final a in rows)
                          DataRow(
                            cells: [
                              DataCell(Text(a['name'] as String)),
                              for (final k in [
                                'currently_assigned_tickets',
                                'current_unresolved_workload',
                                'assigned_tickets_with_sla_breaches',
                                'recorded_resolution_events',
                                'tickets_resolved_by_recorded_actor',
                              ])
                                DataCell(Text(Display.number(a[k] as num?))),
                              DataCell(
                                Text(
                                  '${Display.duration(a['average_business_resolution_hours_for_current_assignment'] == null ? null : (a['average_business_resolution_hours_for_current_assignment'] as num) * 3600)}\n${Display.number(a['resolution_samples_for_current_assignment'] as num?)} samples',
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          const SizedBox(height: 16),
          StoredExpansionTile(
            storageId: 'server-enhanced-reports-1',
            tilePadding: EdgeInsets.zero,
            title: const Text('About These Metrics'),
            children: [
              for (final value in (d['definitions'] as Map).values)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Text('$value'),
                ),
              Text(d['backlog_history_reason'] as String),
              Text(d['resolver_average_reason'] as String),
              const Text(
                'Current ownership is not historical blame. Averages describe current ownership, not individual resolver performance.',
              ),
            ],
          ),
        ],
      ],
    );
  }
}

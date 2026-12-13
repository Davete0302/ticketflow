import '../../widgets/stored_expansion_tile.dart';
import '../../../core/formatting/display_format.dart';
import 'dart:io';
import 'dart:typed_data';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:provider/provider.dart';
import '../../../core/app_initializer.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/auth_constants.dart';
import '../../../core/constants/ticket_constants.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/report_provider.dart';
import '../../../core/services/report_service.dart';
import '../../widgets/analytics.dart';
import '../../../core/network/remote_reporting_services.dart';
import 'server_enhanced_reports.dart';

class ReportsScreen extends StatefulWidget {
  const ReportsScreen({super.key});
  @override
  State<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends State<ReportsScreen> {
  late DateTimeRange _range;
  String? _type, _category, _status, _priority, _agent;
  bool _exporting = false;
  String _tab = 'Overview', _interval = 'day';
  String? _team;
  int _refresh = 0;
  @override
  void initState() {
    super.initState();
    final filter = context.read<ReportProvider>().filter;
    _range = DateTimeRange(
      start: filter.from!.add(const Duration(hours: 8)),
      end: filter.until!
          .subtract(const Duration(days: 1))
          .add(const Duration(hours: 8)),
    );
  }

  ReportFilter get filter => ReportFilter.days(
    _range.start,
    _range.end,
    type: _type,
    categoryId: _category,
    status: _status,
    priority: _priority,
    assigneeId: _agent,
  );
  void _reload() {
    setState(() => _refresh++);
    context.read<ReportProvider>().load(filter);
  }

  Future<void> _dates() async {
    final range = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime.now().add(const Duration(days: 1)),
      initialDateRange: _range,
    );
    if (range != null && mounted) {
      setState(() => _range = range);
      _reload();
    }
  }

  Widget _select(
    String label,
    String? value,
    List<(String, String)> entries,
    ValueChanged<String?> changed,
  ) => SizedBox(
    width: 180,
    child: DropdownButtonFormField<String>(
      key: ValueKey('$label-$value'),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        isDense: true,
      ),
      items: [
        const DropdownMenuItem(value: null, child: Text('All')),
        for (final entry in entries)
          DropdownMenuItem(
            value: entry.$1,
            child: Text(entry.$2, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: (value) {
        setState(() => changed(value));
        _reload();
      },
    ),
  );
  Future<void> _export() async {
    setState(() => _exporting = true);
    try {
      final bytes = Uint8List.fromList(
        await (_tab != 'Overview' && context.read<AppServices>().isServer
            ? context.read<AppServices>().api!.bytes(
                'GET',
                'reports/enhanced/export',
                query: {
                  ...reportQuery(context.read<ReportProvider>().filter),
                  'interval': _interval,
                  if (_team != null) 'team_id': _team!,
                },
              )
            : context.read<ReportProvider>().export()),
      );
      if (!mounted) return;
      final root = context.read<AppServices>().paths.root;
      final output = await FilePicker.platform.saveFile(
        fileName: 'ticketflow-report.csv',
        type: FileType.custom,
        allowedExtensions: ['csv'],
        bytes: Platform.isAndroid ? bytes : null,
      );
      if (output != null && Platform.isWindows) {
        if (p.equals(p.normalize(root), p.normalize(output)) ||
            p.isWithin(p.normalize(root), p.normalize(output)))
          throw const FormatException(
            'Choose a location outside application storage.',
          );
        await File(output).writeAsBytes(bytes, flush: true);
      }
      if (mounted && output != null)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Authorized CSV report exported.')),
        );
    } catch (_) {
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Export failed. Check access, filters and the selected destination.',
            ),
          ),
        );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<ReportProvider>(),
        data = provider.data,
        options = provider.options;
    final actor = context.watch<AuthProvider>().currentUser!,
        server = context.read<AppServices>().isServer;
    int count(String key) =>
        data?.status
            .where((g) => g.label == key)
            .fold<int>(0, (s, g) => s + g.count) ??
        0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          spacing: 12,
          runSpacing: 10,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text('Reports', style: Theme.of(context).textTheme.headlineMedium),
            Wrap(
              spacing: 8,
              children: [
                OutlinedButton.icon(
                  onPressed: provider.loading ? null : _reload,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh'),
                ),
                FilledButton.icon(
                  onPressed: _exporting || provider.loading ? null : _export,
                  icon: const Icon(Icons.download),
                  label: Text(_exporting ? 'Exporting…' : 'Export CSV'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: _dates,
                      icon: const Icon(Icons.date_range),
                      label: Text(
                        '${Display.date(_range.start).split(',').first} — ${Display.date(_range.end).split(',').first}',
                      ),
                    ),
                    if (server)
                      SizedBox(
                        width: 210,
                        child: DropdownButtonFormField<String>(
                          initialValue: _interval,
                          decoration: const InputDecoration(
                            labelText: 'Grouping · Detailed Reports',
                          ),
                          items: [
                            for (final v in ['day', 'week', 'month'])
                              DropdownMenuItem(
                                value: v,
                                child: Text(Display.label(v)),
                              ),
                          ],
                          onChanged: (v) => setState(() => _interval = v!),
                        ),
                      ),
                  ],
                ),
                StoredExpansionTile(
                  storageId: 'reports-screen-1',
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Advanced Filters'),
                  children: [
                    Wrap(
                      spacing: 12,
                      runSpacing: 12,
                      children: [
                        if (server &&
                            (actor.role == UserRole.administrator ||
                                actor.role == UserRole.supportAgent))
                          SizedBox(
                            width: 210,
                            child: DropdownButtonFormField<String>(
                              initialValue: _team,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Team · Detailed Reports',
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: null,
                                  child: Text('All Teams'),
                                ),
                                for (final t in options?.teams ?? [])
                                  DropdownMenuItem(
                                    value: t.id,
                                    child: Text(
                                      t.name,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                              ],
                              onChanged: (v) => setState(() => _team = v),
                            ),
                          ),
                        _select('Ticket Type', _type, [
                          for (final t in TicketType.values) (t.code, t.label),
                        ], (v) => _type = v),
                        _select('Category', _category, [
                          for (final c in options?.categories ?? [])
                            (c.id, c.name),
                        ], (v) => _category = v),
                        _select('Status', _status, [
                          for (final s in TicketStatus.values)
                            (s.code, s.label),
                        ], (v) => _status = v),
                        _select('Priority', _priority, [
                          for (final p in TicketPriority.values)
                            (p.code, p.label),
                        ], (v) => _priority = v),
                        if (actor.role == UserRole.administrator ||
                            actor.role == UserRole.supportAgent)
                          _select('Assigned Agent', _agent, [
                            for (final u in options?.staff ?? [])
                              (u.id, u.name),
                          ], (v) => _agent = v),
                      ],
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final t in [
                'Overview',
                'SLA Performance',
                'Ticket Trends',
                'Agent Performance',
              ])
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(t),
                    selected: _tab == t,
                    onSelected: (_) => setState(() => _tab = t),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (provider.loading) const LinearProgressIndicator(),
        if (provider.error != null)
          Text(
            provider.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (data != null && _tab == 'Overview') ...[
          AnalyticsGrid(
            minimum: 220,
            children: [
              KpiCard(
                'Total Tickets',
                Display.number(data.total),
                icon: Icons.confirmation_number_outlined,
                color: Analytics.colors[0],
              ),
              KpiCard(
                'Resolved Tickets',
                Display.number(count('resolved')),
                icon: Icons.task_alt,
                color: Analytics.colors[3],
                note: 'Current status in creation cohort',
              ),
              KpiCard(
                'Pending Tickets',
                Display.number(count('pending')),
                icon: Icons.pause_circle_outline,
                color: Analytics.colors[2],
              ),
              KpiCard(
                'Average Resolution Time',
                Display.duration(
                  data.averageHours == null ? null : data.averageHours! * 3600,
                ),
                icon: Icons.timer_outlined,
                color: Analytics.colors[1],
                note:
                    '${Display.number(data.resolutionSamples)} valid recorded cycles',
              ),
            ],
          ),
          const SizedBox(height: 16),
          AnalyticsGrid(
            children: [
              DistributionChart('Ticket Status', data.status, donut: true),
              DistributionChart('Priority', data.priority),
              DistributionChart('Categories', data.categories),
            ],
          ),
          const SizedBox(height: 16),
        ],
        if (server)
          ServerEnhancedReports(
            key: const ValueKey('enhanced-analytics'),
            filter: provider.filter,
            tab: _tab,
            interval: _interval,
            teamId: _team,
            refresh: _refresh,
          ),
        if (!server && data != null && _tab == 'Ticket Trends') ...[
          TicketTrend(data.created, data.resolved),
          const SizedBox(height: 16),
          AnalyticsGrid(
            children: [
              DistributionChart('Ticket Status', data.status),
              DistributionChart('Priority', data.priority),
            ],
          ),
        ],
        if (!server && data != null && _tab == 'Agent Performance')
          DistributionChart('Active Agent Workload', data.workload),
        if (!server && _tab == 'SLA Performance')
          const ChartPanel(
            'SLA Performance',
            child: Text(
              'Tracked SLA compliance reports are available in Server Mode. Local resolution times remain available in Overview.',
            ),
          ),
        StoredExpansionTile(
          storageId: 'reports-screen-2',
          tilePadding: EdgeInsets.zero,
          title: const Text('Report Scope and Export Definitions'),
          children: const [
            Text(
              'Dates use Asia/Manila, with a maximum range of 366 days. Overview volumes and workload use creation dates. Resolution trends count distinct tickets within each period; averages use valid recorded cycles, including earlier reopen cycles and Pending time. No SLA compliance is inferred from local elapsed time. Team and grouping apply to detailed Server Mode reports. The CSV export follows the selected report scope.',
            ),
          ],
        ),
      ],
    );
  }
}

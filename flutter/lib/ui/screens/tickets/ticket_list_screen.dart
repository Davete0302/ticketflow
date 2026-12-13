import '../../widgets/workspace_components.dart';
import '../../widgets/ticket_board.dart';
import '../notifications/server_notifications_screen.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/auth_constants.dart';
import '../../../core/constants/ticket_constants.dart';
import '../../../core/models/ticket.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/ticket_list_provider.dart';
import '../../widgets/ticket_badge.dart';

class TicketListScreen extends StatefulWidget {
  const TicketListScreen({super.key});
  @override
  State<TicketListScreen> createState() => _TicketListScreenState();
}

class _TicketListScreenState extends State<TicketListScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  void _change({
    TicketStatus? status,
    TicketPriority? priority,
    String? category,
    TicketType? type,
    String? assignee,
    String? view,
    String? sort,
    int? page,
    String? clear,
  }) {
    final provider = context.read<TicketListProvider>(), old = provider.query;
    provider.load(
      TicketQuery(
        search: _search.text,
        status: clear == 'status' ? null : status ?? old.status,
        priority: clear == 'priority' ? null : priority ?? old.priority,
        categoryId: clear == 'category' ? null : category ?? old.categoryId,
        type: clear == 'type' ? null : type ?? old.type,
        assigneeId: clear == 'assignee' ? null : assignee ?? old.assigneeId,
        view: view ?? old.view,
        sort: sort ?? old.sort,
        page: page ?? 0,
      ),
    );
  }

  Widget _filter<T>(
    String label,
    T? value,
    List<(T, String)> items,
    ValueChanged<T?> change,
  ) => SizedBox(
    width: 188,
    child: DropdownButtonFormField<T>(
      key: ValueKey('$label-$value'),
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 16,
        ),
      ),
      items: [
        DropdownMenuItem<T>(value: null, child: const Text('All')),
        for (final item in items)
          DropdownMenuItem(
            value: item.$1,
            child: Text(item.$2, overflow: TextOverflow.ellipsis),
          ),
      ],
      onChanged: change,
    ),
  );
  Future<void> _showFilters() async {
    final provider = context.read<TicketListProvider>();
    final q = provider.query, options = provider.options;
    final role = context.read<AuthProvider>().currentUser!.role;
    final staff =
        role == UserRole.administrator || role == UserRole.supportAgent;
    var status = q.status, priority = q.priority, type = q.type;
    String? category = q.categoryId, assignee = q.assigneeId;
    var sort = q.sort;
    var showTerminal = _showTerminal;
    final result = await showDialog<TicketQuery>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, change) => AlertDialog(
          title: const Text('Filter & Sort'),
          content: SizedBox(
            width: 640,
            child: SingleChildScrollView(
              child: Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Wrap(
                  spacing: 12,
                  runSpacing: 16,
                  children: [
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Include Closed and Cancelled columns'),
                      value: showTerminal,
                      onChanged: (value) => change(() => showTerminal = value),
                    ),
                    _filter('Status', status, [
                      for (final item in TicketStatus.values)
                        (item, item.label),
                    ], (value) => change(() => status = value)),
                    _filter('Priority', priority, [
                      for (final item in TicketPriority.values)
                        (item, item.label),
                    ], (value) => change(() => priority = value)),
                    _filter('Type', type, [
                      for (final item in TicketType.values) (item, item.label),
                    ], (value) => change(() => type = value)),
                    _filter('Category', category, [
                      for (final item
                          in options?.categories ?? <TicketCategory>[])
                        (item.id, item.name),
                    ], (value) => change(() => category = value)),
                    if (staff)
                      _filter('Assignee', assignee, [
                        for (final item in options?.staff ?? <TicketPerson>[])
                          (item.id, item.name),
                      ], (value) => change(() => assignee = value)),
                    _filter('Sort', sort, [
                      ('updated', 'Updated Date'),
                      ('created', 'Created Date'),
                      ('priority', 'Priority'),
                      ('status', 'Status'),
                    ], (value) => change(() => sort = value ?? 'updated')),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => change(() {
                status = null;
                priority = null;
                type = null;
                category = null;
                assignee = null;
                sort = 'updated';
                showTerminal = true;
              }),
              child: const Text('Reset'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                TicketQuery(
                  search: _search.text,
                  status: status,
                  priority: priority,
                  type: type,
                  categoryId: category,
                  assigneeId: assignee,
                  sort: sort,
                  view: q.view,
                ),
              ),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
    if (mounted && result != null) {
      _debounce?.cancel();
      setState(() => _showTerminal = showTerminal);
      await provider.load(result);
    }
  }

  bool _board = true;
  bool _showTerminal = true;
  @override
  void initState() {
    super.initState();
    TicketViewPreference.load(context).then((v) {
      if (mounted) setState(() => _board = v);
    });
  }

  String? _selectedId;
  Future<void> _open(String route) async {
    if (route.startsWith('/tickets/') && !route.endsWith('/new'))
      setState(() => _selectedId = route.split('/').last);
    final result = await Navigator.of(context).pushNamed(route);
    if (mounted && result is Ticket) {
      await Navigator.of(context).pushNamed('/tickets/${result.id}');
    }
    if (mounted) await context.read<TicketListProvider>().load();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TicketListProvider>(),
        auth = context.watch<AuthProvider>(),
        q = provider.query,
        options = provider.options;
    final staff =
        auth.currentUser!.role == UserRole.administrator ||
        auth.currentUser!.role == UserRole.supportAgent;
    return Stack(
      fit: StackFit.expand,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WorkspaceHeader(
              title: 'Tickets',
              actions: [
                OutlinedButton.icon(
                  onPressed: provider.loading ? null : () => provider.load(),
                  icon: const Icon(Icons.refresh),
                  label: const Text('Refresh'),
                ),
                FilledButton.icon(
                  onPressed: () => _open('/tickets/new'),
                  icon: const Icon(Icons.add),
                  label: const Text('Create Ticket'),
                ),
              ],
            ),

            LayoutBuilder(
              builder: (context, bounds) {
                final filterCount = [
                  q.status,
                  q.priority,
                  q.type,
                  q.categoryId,
                  q.assigneeId,
                  if (q.sort != 'updated') q.sort,
                  if (!_showTerminal) 'terminal',
                ].where((value) => value != null).length;
                final scope = SizedBox(
                  width: 190,
                  child: DropdownButtonFormField<String>(
                    initialValue: q.view,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Ticket Scope',
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 12,
                      ),
                    ),
                    items: [
                      DropdownMenuItem(
                        value: 'all',
                        child: Text(TicketLabels.all),
                      ),
                      DropdownMenuItem(
                        value: 'mine',
                        child: Text(TicketLabels.myTickets),
                      ),
                      if (staff)
                        DropdownMenuItem(
                          value: 'assigned',
                          child: Text(TicketLabels.assigned),
                        ),
                    ],
                    onChanged: (value) {
                      if (value != null) _change(view: value);
                    },
                  ),
                );
                final search = TextField(
                  controller: _search,
                  decoration: const InputDecoration(
                    hintText: 'Search reference or title…',
                    isDense: true,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    prefixIcon: Icon(Icons.search),
                  ),
                  onChanged: (_) {
                    _debounce?.cancel();
                    _debounce = Timer(
                      const Duration(milliseconds: 300),
                      () => _change(),
                    );
                  },
                  onSubmitted: (_) => _change(),
                );
                final filter = OutlinedButton.icon(
                  onPressed: _showFilters,
                  icon: const Icon(Icons.filter_list, size: 18),
                  label: Text('Filter & Sort ($filterCount)'),
                );
                final mode = SegmentedButton<bool>(
                  showSelectedIcon: false,
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    minimumSize: WidgetStatePropertyAll(Size(44, 40)),
                    padding: WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                    ),
                  ),
                  segments: const [
                    ButtonSegment(
                      value: true,
                      label: Text('Board'),
                      icon: Icon(Icons.view_kanban_outlined, size: 18),
                    ),
                    ButtonSegment(
                      value: false,
                      label: Text('List'),
                      icon: Icon(Icons.view_list_outlined, size: 18),
                    ),
                  ],
                  selected: {_board},
                  onSelectionChanged: (values) {
                    setState(() => _board = values.first);
                    TicketViewPreference.save(context, _board);
                  },
                );
                if (bounds.maxWidth >= 920)
                  return Row(
                    children: [
                      scope,
                      const SizedBox(width: 12),
                      Expanded(child: search),
                      const SizedBox(width: 12),
                      filter,
                      const SizedBox(width: 12),
                      mode,
                    ],
                  );
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    scope,
                    SizedBox(
                      width: bounds.maxWidth >= 620
                          ? bounds.maxWidth - 202
                          : bounds.maxWidth,
                      child: search,
                    ),
                    filter,
                    mode,
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            if (provider.loading) const LinearProgressIndicator(),
            if (provider.error != null)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        provider.error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => provider.load(),
                      child: const Text(TicketLabels.refresh),
                    ),
                  ],
                ),
              ),
            if (!_board && provider.page.tickets.isEmpty && !provider.loading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Text(TicketLabels.empty, textAlign: TextAlign.center),
              ),
            if (_board)
              Expanded(
                child: TicketBoard(
                  open: (route) => _open(route),
                  showTerminal: _showTerminal,
                ),
              )
            else
              Expanded(
                child: SingleChildScrollView(
                  key: const PageStorageKey('ticket-list-scroll'),
                  padding: const EdgeInsets.only(bottom: 64),
                  child: LayoutBuilder(
                    builder: (context, bounds) {
                      if (bounds.maxWidth >= 900) {
                        final width = (bounds.maxWidth - 130) / 5;
                        Widget cell(Widget child) =>
                            SizedBox(width: width, child: child);
                        return Card(
                          child: DataTable(
                            showCheckboxColumn: false,
                            columnSpacing: 16,
                            horizontalMargin: 16,
                            dataRowMinHeight: 88,
                            dataRowMaxHeight: 96,
                            columns: [
                              for (final label in [
                                'Ticket',
                                'Type / Category',
                                'Status / Priority',
                                'Requester / Assignee',
                                'Created / Updated',
                              ])
                                DataColumn(
                                  label: cell(
                                    Text(
                                      label,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ),
                            ],
                            rows: [
                              for (final ticket in provider.page.tickets)
                                DataRow(
                                  selected: ticket.id == _selectedId,
                                  onSelectChanged: (_) =>
                                      _open('/tickets/${ticket.id}'),
                                  cells: [
                                    DataCell(
                                      cell(
                                        Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(ticket.reference),
                                            if (ticket.serverSla != null)
                                              ServerSlaSummary(
                                                sla: ticket.serverSla,
                                                compact: true,
                                              ),
                                            Text(
                                              ticket.title,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      cell(
                                        Text(
                                          '${ticket.type.label}\n${ticket.categoryName}',
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      cell(
                                        Column(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            TicketBadge.status(ticket.status),
                                            const SizedBox(height: 4),
                                            TicketBadge.priority(
                                              ticket.priority,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      cell(
                                        Text(
                                          '${ticket.requesterName}\n${ticket.assigneeName ?? TicketLabels.unassigned}',
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ),
                                    DataCell(
                                      cell(
                                        Text(
                                          '${ticketDate(ticket.createdAt)}\n${ticketDate(ticket.updatedAt)}',
                                          maxLines: 3,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        );
                      }
                      return Column(
                        children: [
                          for (final ticket in provider.page.tickets)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 12),
                              child: Card(
                                color: ticket.id == _selectedId
                                    ? Theme.of(
                                        context,
                                      ).colorScheme.primaryContainer
                                    : null,
                                child: InkWell(
                                  onTap: () => _open('/tickets/${ticket.id}'),
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          ticket.reference,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.labelLarge,
                                        ),
                                        if (ticket.serverSla != null)
                                          ServerSlaSummary(
                                            sla: ticket.serverSla,
                                            compact: true,
                                          ),
                                        const SizedBox(height: 6),
                                        Text(
                                          ticket.title,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleMedium,
                                        ),
                                        const SizedBox(height: 12),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 6,
                                          children: [
                                            TicketBadge.status(ticket.status),
                                            TicketBadge.priority(
                                              ticket.priority,
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          '${ticket.type.label} · ${ticket.categoryName}',
                                        ),
                                        Text(
                                          '${ticket.requesterName} → ${ticket.assigneeName ?? TicketLabels.unassigned}',
                                        ),
                                        Text(
                                          'Created ${ticketDate(ticket.createdAt)}\nUpdated ${ticketDate(ticket.updatedAt)}',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
          ],
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 16,
          child: Center(
            child: Material(
              elevation: 6,
              shadowColor: Colors.black26,
              color: Theme.of(context).colorScheme.surfaceContainerHigh,
              shape: StadiumBorder(
                side: BorderSide(
                  color: Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      tooltip: 'Previous Page',
                      onPressed: q.page > 0 && !provider.loading
                          ? () => _change(page: q.page - 1)
                          : null,
                      icon: const Icon(Icons.chevron_left),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        'Page ' + (q.page + 1).toString(),
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Next Page',
                      onPressed:
                          (q.page + 1) * TicketRules.pageSize <
                                  provider.page.total &&
                              !provider.loading
                          ? () => _change(page: q.page + 1)
                          : null,
                      icon: const Icon(Icons.chevron_right),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

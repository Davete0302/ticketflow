import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:uuid/uuid.dart';
import '../../../core/app_initializer.dart';
import '../../../core/network/api_client.dart';
import '../../../core/formatting/display_format.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/workspace_components.dart';

class ServerAutomationConfiguration extends StatefulWidget {
  const ServerAutomationConfiguration({super.key});
  @override
  State<ServerAutomationConfiguration> createState() =>
      _ServerAutomationConfigurationState();
}

class _ServerAutomationConfigurationState
    extends State<ServerAutomationConfiguration> {
  Map<String, dynamic>? value, options;
  Map health = {};
  bool loading = true, busy = false, dirty = false;
  String section = 'General Settings';
  String? error, success;
  final web = TextEditingController();
  @override
  void initState() {
    super.initState();
    load();
  }

  @override
  void dispose() {
    web.dispose();
    super.dispose();
  }

  Map<String, dynamic> copy(Map source) =>
      Map<String, dynamic>.from(jsonDecode(jsonEncode(source)) as Map);
  Future<void> load() async {
    final api = context.read<AppServices>().api;
    if (api == null) {
      setState(() => loading = false);
      return;
    }
    setState(() {
      loading = true;
      error = null;
    });
    try {
      final result = await Future.wait([
        api.request('GET', 'automation'),
        api.request('GET', 'automation/options'),
      ]);
      if (!mounted) return;
      setState(() {
        value = copy((result[0] as Map)['settings'] as Map);
        health = (result[0] as Map)['health'] as Map;
        options = copy(result[1] as Map);
        web.text = value!['web_url'] as String;
        dirty = false;
      });
    } catch (e) {
      if (mounted)
        setState(
          () => error = e is ApiFailure
              ? e.message
              : 'Configuration could not be loaded. Check access and server connectivity.',
        );
    } finally {
      if (mounted) setState(() => loading = false);
    }
  }

  void change(String key, dynamic next) {
    setState(() {
      value![key] = next;
      dirty = true;
      success = null;
    });
  }

  List<Map<String, dynamic>> records(String key) =>
      ((options?[key] as List?) ?? [])
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
  String name(String key, dynamic id) => id == null || id == ''
      ? 'Any'
      : records(key).where((item) => item['id'] == id).firstOrNull?['name']
                as String? ??
            'Unavailable record';
  List<String> rowErrors(Map row, bool destination) {
    if (destination)
      return [
        if (!RegExp(r'^-?\d{1,24}$').hasMatch('${row['chat_id']}'))
          'Enter a numeric Chat ID; groups may use a leading minus sign.',
        if ((row['types'] as List).isEmpty) 'Choose at least one ticket type.',
        if ((row['workflows'] as List).isEmpty)
          'Choose at least one alert type.',
        if ((row['team_ids'] as List).any(
          (id) => !records('teams').any((team) => team['id'] == id),
        ))
          'Remove unavailable teams or select active teams.',
      ];
    final category = records(
      'categories',
    ).where((item) => item['id'] == row['category_id']).firstOrNull;
    final team = records(
      'teams',
    ).where((item) => item['id'] == row['team_id']).firstOrNull;
    return [
      if (team == null) 'Choose an active team.',
      if (row['category_id'] != null &&
          (category == null ||
              (row['type'] != null &&
                  category['ticket_type'] != 'both' &&
                  category['ticket_type'] != row['type'])))
        'Choose a category compatible with the ticket type.',
      if (row['assignee_id'] != null &&
          (!records(
                'staff',
              ).any((person) => person['id'] == row['assignee_id']) ||
              !((team?['members'] as List?) ?? []).contains(
                row['assignee_id'],
              )))
        'Choose an eligible agent in the selected team.',
      if (row['order'] is! int ||
          (row['order'] as int) < 0 ||
          (row['order'] as int) > 1000)
        'Rule order must be an integer from 0 to 1000.',
    ];
  }

  List<String> get errors {
    if (value == null || options == null) return [];
    final v = value!,
        uri = Uri.tryParse(v['web_url'] as String),
        flows = v['workflows'] as Map,
        destinations = v['destinations'] as List,
        rules = v['rules'] as List;
    return [
      if (uri == null ||
          !['http', 'https'].contains(uri.scheme) ||
          uri.host.isEmpty ||
          uri.userInfo.isNotEmpty)
        'Enter a valid HTTP(S) TicketFlow Web URL without embedded credentials.',
      if (!RegExp(
        r'^([01]\d|2[0-3]):[0-5]\d$',
      ).hasMatch(v['daily_time'] as String))
        'Choose a valid daily summary time.',
      for (final (i, row) in rules.indexed)
        for (final message in rowErrors(row as Map, false))
          'Rule ${i + 1}: $message',
      for (final (i, row) in destinations.indexed)
        for (final message in rowErrors(row as Map, true))
          'Destination ${i + 1}: $message',
      if (v['enabled'] == true) ...[
        if (v['ready'] != true || health['signing_configured'] != true)
          'Confirm setup readiness and configure signing before enabling automation.',
        if (flows['routing'] == true &&
            !rules.any((row) => row['enabled'] == true))
          'Add an enabled routing rule before enabling Routing.',
        for (final flow in ['critical', 'sla', 'daily'])
          if (flows[flow] == true &&
              !destinations.any(
                (row) =>
                    row['enabled'] == true &&
                    row['approved'] == true &&
                    (row['workflows'] as List).contains(flow),
              ))
            'Configure an enabled, approved ${Display.label(flow)} destination.',
      ],
    ];
  }

  Future<Map?> pickRecord(
    String title,
    List<Map<String, dynamic>> items,
    dynamic selected, {
    bool required = false,
  }) async {
    var query = '';
    return showDialog<Map>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: Text('Choose $title'),
          content: SizedBox(
            width: 460,
            height: 380,
            child: Column(
              children: [
                TextField(
                  decoration: InputDecoration(
                    labelText: 'Search $title',
                    prefixIcon: const Icon(Icons.search),
                  ),
                  onChanged: (value) =>
                      refresh(() => query = value.toLowerCase()),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: ListView(
                    children: [
                      if (!required)
                        ListTile(
                          title: const Text('Any / No Restriction'),
                          onTap: () => Navigator.pop(context, {'value': null}),
                        ),
                      for (final item in items.where(
                        (item) => (item['name'] as String)
                            .toLowerCase()
                            .contains(query),
                      ))
                        ListTile(
                          selected: item['id'] == selected,
                          title: Text(item['name'] as String),
                          onTap: () =>
                              Navigator.pop(context, {'value': item['id']}),
                        ),
                      if (!items.any(
                        (item) => (item['name'] as String)
                            .toLowerCase()
                            .contains(query),
                      ))
                        const ListTile(
                          title: Text('No eligible matching records.'),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
          ],
        ),
      ),
    );
  }

  Future<List?> pickTeams(List initial) async {
    final selected = Set<String>.from(initial);
    var query = '';
    return showDialog<List>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, refresh) => AlertDialog(
          title: const Text('Destination Team Scope'),
          content: SizedBox(
            width: 460,
            height: 380,
            child: Column(
              children: [
                const Text('Leave empty for all teams.'),
                const SizedBox(height: 12),
                TextField(
                  decoration: const InputDecoration(labelText: 'Search Teams'),
                  onChanged: (value) =>
                      refresh(() => query = value.toLowerCase()),
                ),
                Expanded(
                  child: ListView(
                    children: [
                      for (final team in records('teams').where(
                        (team) => (team['name'] as String)
                            .toLowerCase()
                            .contains(query),
                      ))
                        CheckboxListTile(
                          title: Text(team['name'] as String),
                          value: selected.contains(team['id']),
                          onChanged: (yes) => refresh(() {
                            yes == true
                                ? selected.add(team['id'] as String)
                                : selected.remove(team['id']);
                          }),
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => refresh(selected.clear),
              child: const Text('All Teams'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, selected.toList()),
              child: const Text('Apply'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> editRow(bool destination, [int? index]) async {
    final key = destination ? 'destinations' : 'rules',
        rows = value![destination ? 'destinations' : 'rules'] as List;
    final row = index != null
        ? copy(rows[index] as Map)
        : <String, dynamic>{
            'id':
                'config_${const Uuid().v4().replaceAll('-', '').substring(0, 24)}',
            'enabled': false,
            ...(destination
                ? {
                    'approved': false,
                    'chat_id': '',
                    'types': ['internal_it'],
                    'team_ids': [],
                    'workflows': ['critical'],
                  }
                : {
                    'order': rows.length,
                    'type': null,
                    'category_id': null,
                    'priority': null,
                    'team_id': '',
                    'assignee_id': null,
                  }),
          };
    final kept = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (dialog, refresh) {
          void update(String key, dynamic next) =>
              refresh(() => row[key] = next);
          Widget picker(
            String label,
            String field,
            List<Map<String, dynamic>> items, {
            bool required = false,
          }) => InkWell(
            onTap: () async {
              final result = await pickRecord(
                label,
                items,
                row[field],
                required: required,
              );
              if (result != null && dialog.mounted)
                refresh(() {
                  row[field] = result['value'];
                  if (field == 'team_id') row['assignee_id'] = null;
                });
            },
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: label,
                errorText: required && (row[field] == null || row[field] == '')
                    ? 'Required'
                    : null,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      row[field] == null || row[field] == ''
                          ? (required
                                ? 'Choose $label'
                                : 'Any / No Restriction')
                          : items
                                        .where(
                                          (item) => item['id'] == row[field],
                                        )
                                        .firstOrNull?['name']
                                    as String? ??
                                'Unavailable record',
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const Icon(Icons.arrow_drop_down),
                ],
              ),
            ),
          );
          Widget select(String title, String field, List<String> choices) =>
              DropdownButtonFormField<String>(
                key: ValueKey(('automation-select', field, row[field])),
                initialValue: row[field] as String?,
                isExpanded: true,
                decoration: InputDecoration(labelText: title),
                items: [
                  const DropdownMenuItem(value: null, child: Text('Any')),
                  for (final item in choices)
                    DropdownMenuItem(
                      value: item,
                      child: Text(Display.label(item)),
                    ),
                ],
                onChanged: (next) => refresh(() {
                  row[field] = next;
                  if (field == 'type') row['category_id'] = null;
                }),
              );
          final messages = rowErrors(row, destination);
          return AlertDialog(
            title: Text(destination ? 'Telegram Destination' : 'Routing Rule'),
            content: SizedBox(
              width: 680,
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      destination
                          ? 'Use a verified numeric Chat ID. Tokens belong only in n8n credentials.'
                          : 'IF these ticket conditions match, THEN assign to the chosen team/agent.',
                    ),
                    const SizedBox(height: 16),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Enabled'),
                      value: row['enabled'] == true,
                      onChanged: (yes) => update('enabled', yes),
                    ),
                    if (destination) ...[
                      TextFormField(
                        initialValue: row['chat_id'] as String,
                        decoration: const InputDecoration(
                          labelText: 'Numeric Chat ID',
                          helperText:
                              'Example: 123456789 or -1001234567890; not a bot username.',
                        ),
                        maxLength: 24,
                        onChanged: (text) => update('chat_id', text.trim()),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'I verified and approve this recipient',
                        ),
                        value: row['approved'] == true,
                        onChanged: (yes) => update('approved', yes),
                      ),
                      for (final field in ['types', 'workflows']) ...[
                        Text(
                          field == 'types'
                              ? 'Ticket Types'
                              : 'Supported Alert Types',
                        ),
                        Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            for (final option
                                in field == 'types'
                                    ? ['internal_it', 'customer_support']
                                    : ['critical', 'sla', 'daily'])
                              FilterChip(
                                label: Text(Display.label(option)),
                                selected: (row[field] as List).contains(option),
                                onSelected: (yes) {
                                  final list = List.of(row[field] as List);
                                  yes ? list.add(option) : list.remove(option);
                                  update(field, list);
                                },
                              ),
                          ],
                        ),
                        const SizedBox(height: 16),
                      ],
                      OutlinedButton.icon(
                        onPressed: () async {
                          final next = await pickTeams(row['team_ids'] as List);
                          if (next != null && dialog.mounted)
                            update('team_ids', next);
                        },
                        icon: const Icon(Icons.groups_outlined),
                        label: Text(
                          (row['team_ids'] as List).isEmpty
                              ? 'All Teams'
                              : '${(row['team_ids'] as List).length} Teams Selected',
                        ),
                      ),
                    ] else ...[
                      const Text('IF · Conditions'),
                      const SizedBox(height: 12),
                      ConfigGrid(
                        children: [
                          select('Ticket Type', 'type', [
                            'internal_it',
                            'customer_support',
                          ]),
                          picker(
                            'Category',
                            'category_id',
                            records('categories')
                                .where(
                                  (c) =>
                                      row['type'] == null ||
                                      c['ticket_type'] == 'both' ||
                                      c['ticket_type'] == row['type'],
                                )
                                .toList(),
                          ),
                          select('Priority', 'priority', [
                            'critical',
                            'high',
                            'medium',
                            'low',
                          ]),
                          TextFormField(
                            initialValue: '${row['order']}',
                            decoration: const InputDecoration(
                              labelText: 'Rule Order · 0–1000',
                            ),
                            keyboardType: TextInputType.number,
                            onChanged: (text) =>
                                update('order', int.tryParse(text)),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      const Text('THEN · Assignment'),
                      const SizedBox(height: 12),
                      ConfigGrid(
                        children: [
                          picker(
                            'Team',
                            'team_id',
                            records('teams'),
                            required: true,
                          ),
                          picker(
                            'Agent',
                            'assignee_id',
                            records('staff')
                                .where(
                                  (person) =>
                                      ((records('teams')
                                                      .where(
                                                        (team) =>
                                                            team['id'] ==
                                                            row['team_id'],
                                                      )
                                                      .firstOrNull?['members']
                                                  as List?) ??
                                              [])
                                          .contains(person['id']),
                                )
                                .toList(),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'Agents must be eligible members of the selected team. Active teams have no ticket-type field; categories are filtered by type.',
                      ),
                    ],
                    const SizedBox(height: 16),
                    for (final message in messages)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Text(
                          message,
                          style: TextStyle(
                            color: Theme.of(context).colorScheme.error,
                          ),
                        ),
                      ),
                    const Text(
                      'Keep Changes stages this item. Save Configuration persists it. No test is sent.',
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialog, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: messages.isNotEmpty
                    ? null
                    : () => Navigator.pop(dialog, true),
                child: const Text('Keep Changes'),
              ),
            ],
          );
        },
      ),
    );
    if (kept == true && mounted) {
      final next = List.of(rows);
      if (index == null) {
        next.add(row);
      } else {
        next[index] = row;
      }
      change(key, next);
    }
  }

  Future<void> save() async {
    if (busy || value == null || errors.isNotEmpty) return;
    setState(() {
      busy = true;
      error = null;
      success = null;
    });
    try {
      final api = context.read<AppServices>().api!;
      await api.request('PUT', 'automation', body: value!);
      if (!mounted) return;
      setState(() {
        dirty = false;
        success = 'Configuration saved. No test message was sent.';
      });
      final fresh = await api.request('GET', 'automation') as Map;
      if (mounted)
        setState(() {
          value = copy(fresh['settings'] as Map);
          health = fresh['health'] as Map;
        });
    } catch (e) {
      if (mounted)
        setState(
          () => error = e is ApiFailure
              ? e.message
              : 'Configuration could not be saved/refreshed. Your draft is preserved; review server state before retrying.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!context.read<AppServices>().isServer)
      return const AppShell(
        destination: null,
        content: Text('Automation Configuration requires Server Mode.'),
      );
    final v = value, issues = errors;
    return AppShell(
      destination: null,
      pageTitle: 'Automation Configuration',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WorkspaceHeader(
            title: 'Automation Configuration',
            actions: [
              OutlinedButton(
                onPressed: busy
                    ? null
                    : () => Navigator.of(context).pushNamed('/automation'),
                child: const Text('Automation Overview'),
              ),
              if (!dirty)
                OutlinedButton(
                  onPressed: loading || busy ? null : load,
                  child: const Text('Refresh'),
                ),
            ],
          ),
          if (loading) const LinearProgressIndicator(),
          if (error != null)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          if (v == null || options == null) ...[
            if (!loading)
              OutlinedButton(
                onPressed: load,
                child: const Text('Retry Loading'),
              ),
          ] else ...[
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final name in [
                    'General Settings',
                    'Workflows',
                    'Routing Rules',
                    'Telegram Destinations',
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: ChoiceChip(
                        label: Text(name),
                        selected: section == name,
                        onSelected: busy
                            ? null
                            : (_) => setState(() => section = name),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (section == 'General Settings') ...[
                      ConfigGrid(
                        children: [
                          TextFormField(
                            enabled: !busy,
                            controller: web,
                            decoration: const InputDecoration(
                              labelText: 'TicketFlow Web URL',
                              helperText:
                                  'Actual reachable app address used in notification links.',
                            ),
                            onChanged: (text) => change('web_url', text),
                          ),
                          TextFormField(
                            enabled: !busy,
                            key: ValueKey(('daily-time', v['daily_time'])),
                            initialValue: v['daily_time'] as String,
                            readOnly: true,
                            decoration: const InputDecoration(
                              labelText: 'Daily Summary Time · Asia/Manila',
                              suffixIcon: Icon(Icons.schedule),
                            ),
                            onTap: () async {
                              final parts = (v['daily_time'] as String).split(
                                ':',
                              );
                              final time = await showTimePicker(
                                context: context,
                                initialTime: TimeOfDay(
                                  hour: int.tryParse(parts.first) ?? 9,
                                  minute: parts.length > 1
                                      ? int.tryParse(parts[1]) ?? 0
                                      : 0,
                                ),
                              );
                              if (time != null && mounted)
                                change(
                                  'daily_time',
                                  '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}',
                                );
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Enable Workflow Automation globally',
                        ),
                        value: v['enabled'] == true,
                        onChanged: busy
                            ? null
                            : (yes) => change('enabled', yes),
                      ),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'I configured signing, activated required workflows and verified intended destinations.',
                        ),
                        value: v['ready'] == true,
                        onChanged: busy
                            ? null
                            : (yes) => change('ready', yes == true),
                      ),
                      const Text(
                        'AI enablement is separate. Saving does not add credentials or send a test.',
                      ),
                    ],
                    if (section == 'Workflows')
                      for (final entry in (v['workflows'] as Map).entries)
                        SwitchListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 4,
                          ),
                          title: Text(Display.label(entry.key)),
                          subtitle: Text(switch (entry.key) {
                            'routing' =>
                              'Assign eligible tickets using configured ordered rules.',
                            'critical' =>
                              'Notify approved destinations about critical tickets.',
                            'sla' =>
                              'Send configured approaching/breach alerts.',
                            _ => 'Deliver the scheduled daily summary.',
                          }),
                          value: entry.value == true,
                          onChanged: busy
                              ? null
                              : (yes) => change('workflows', {
                                  ...v['workflows'] as Map,
                                  entry.key: yes,
                                }),
                        ),
                    if (section == 'Routing Rules' ||
                        section == 'Telegram Destinations') ...[
                      Text(
                        section == 'Routing Rules'
                            ? 'IF conditions match, THEN assign to the chosen active team/agent. Existing assignment safeguards still apply.'
                            : 'Verify numeric Chat IDs and approve intended recipients. Supported alerts: Critical, SLA and Daily. Bot credentials stay in n8n.',
                      ),
                      const SizedBox(height: 16),
                      Align(
                        alignment: Alignment.centerRight,
                        child: FilledButton.icon(
                          onPressed:
                              busy ||
                                  (v[section == 'Routing Rules'
                                                  ? 'rules'
                                                  : 'destinations']
                                              as List)
                                          .length >=
                                      (section == 'Routing Rules' ? 50 : 20)
                              ? null
                              : () =>
                                    editRow(section == 'Telegram Destinations'),
                          icon: const Icon(Icons.add),
                          label: Text(
                            section == 'Routing Rules'
                                ? 'Add Rule'
                                : 'Add Destination',
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if ((v[section == 'Routing Rules'
                                  ? 'rules'
                                  : 'destinations']
                              as List)
                          .isEmpty)
                        const Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(
                            'No items configured. Add an item and review it before enabling.',
                          ),
                        ),
                      for (final (index, raw)
                          in (v[section == 'Routing Rules'
                                      ? 'rules'
                                      : 'destinations']
                                  as List)
                              .indexed)
                        Builder(
                          builder: (context) {
                            final row = raw as Map,
                                destination =
                                    section == 'Telegram Destinations';
                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 12,
                                      runSpacing: 8,
                                      children: [
                                        Text(
                                          '${destination ? 'Destination' : 'Rule'} ${index + 1}',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleSmall,
                                        ),
                                        WorkspaceStatus(
                                          row['enabled'] == true
                                              ? 'enabled'
                                              : 'disabled',
                                        ),
                                        if (destination)
                                          WorkspaceStatus(
                                            row['approved'] == true
                                                ? 'approved'
                                                : 'pending',
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      destination
                                          ? 'Chat ${row['chat_id']} · ${(row['workflows'] as List).map((v) => Display.label(v)).join(', ')}'
                                          : 'IF ${row['type'] == null ? 'any type' : Display.label(row['type'])} · ${name('categories', row['category_id'])} · ${row['priority'] == null ? 'any priority' : Display.label(row['priority'])} THEN ${name('teams', row['team_id'])} / ${row['assignee_id'] == null ? 'team queue' : name('staff', row['assignee_id'])}',
                                    ),
                                    const SizedBox(height: 8),
                                    Wrap(
                                      spacing: 12,
                                      children: [
                                        TextButton(
                                          onPressed: busy
                                              ? null
                                              : () =>
                                                    editRow(destination, index),
                                          child: const Text('Edit'),
                                        ),
                                        TextButton(
                                          onPressed: busy
                                              ? null
                                              : () => change(
                                                  destination
                                                      ? 'destinations'
                                                      : 'rules',
                                                  List.of(
                                                    v[destination
                                                            ? 'destinations'
                                                            : 'rules']
                                                        as List,
                                                  )..removeAt(index),
                                                ),
                                          child: const Text('Remove'),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            for (final message in issues)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  message,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (success != null) Text(success!),
            const SizedBox(height: 12),
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 12,
              runSpacing: 12,
              children: [
                if (dirty)
                  TextButton(
                    onPressed: busy
                        ? null
                        : () async {
                            final discard = await showDialog<bool>(
                              context: context,
                              builder: (context) => AlertDialog(
                                title: const Text('Discard unsaved changes?'),
                                actions: [
                                  TextButton(
                                    onPressed: () =>
                                        Navigator.pop(context, false),
                                    child: const Text('Cancel'),
                                  ),
                                  FilledButton(
                                    onPressed: () =>
                                        Navigator.pop(context, true),
                                    child: const Text('Discard'),
                                  ),
                                ],
                              ),
                            );
                            if (discard == true && mounted) await load();
                          },
                    child: const Text('Discard Changes'),
                  ),
                FilledButton(
                  onPressed: busy || !dirty || issues.isNotEmpty ? null : save,
                  child: Text(busy ? 'Saving…' : 'Save Configuration'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class ConfigGrid extends StatelessWidget {
  const ConfigGrid({super.key, required this.children});
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, bounds) => Wrap(
      spacing: 12,
      runSpacing: 16,
      children: [
        for (final child in children)
          SizedBox(
            width: bounds.maxWidth >= 600
                ? (bounds.maxWidth - 12) / 2
                : bounds.maxWidth,
            child: child,
          ),
      ],
    ),
  );
}

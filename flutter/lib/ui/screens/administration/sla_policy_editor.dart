import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/providers/server_notifications_provider.dart';
import '../../../core/formatting/display_format.dart';
import '../../widgets/stored_expansion_tile.dart';
import 'server_automation_configuration.dart' show ConfigGrid;

class SlaPolicyEditor extends StatefulWidget {
  const SlaPolicyEditor({
    super.key,
    required this.policy,
    required this.provider,
  });
  final Map<String, dynamic> policy;
  final ServerSlaPolicyProvider provider;
  @override
  State<SlaPolicyEditor> createState() => _SlaPolicyEditorState();
}

class _SlaPolicyEditorState extends State<SlaPolicyEditor> {
  final form = GlobalKey<FormState>();
  late final Map<String, dynamic> value = Map<String, dynamic>.from(
    jsonDecode(jsonEncode(widget.policy)) as Map,
  );
  late final name = TextEditingController(text: value['name'] as String),
      response = TextEditingController(text: '${value['response_minutes']}'),
      resolution = TextEditingController(
        text: '${value['resolution_minutes']}',
      ),
      timezone = TextEditingController(
        text: (value['calendar'] as Map)['timezone'] as String,
      );
  final thresholds = <String, TextEditingController>{};
  String? calendarError;
  Map get calendar => value['calendar'] as Map;
  static const kinds = [
    'response_approaching',
    'resolution_approaching',
    'response_breached',
    'resolution_breached',
  ];
  Map rule(String kind) =>
      (value['rules'] as List).where((row) => row['kind'] == kind).firstOrNull
          as Map? ??
      {'kind': kind, 'minutes': 0, 'enabled': false};
  void updateRule(String kind, String key, dynamic next) {
    final rules = List.of(value['rules'] as List)
      ..removeWhere((row) => row['kind'] == kind);
    rules.add({...rule(kind), key: next});
    setState(() => value['rules'] = rules);
  }

  TextEditingController threshold(String kind) => thresholds.putIfAbsent(
    kind,
    () => TextEditingController(text: '${rule(kind)['minutes']}'),
  );
  @override
  void dispose() {
    name.dispose();
    response.dispose();
    resolution.dispose();
    timezone.dispose();
    for (final item in thresholds.values) item.dispose();
    super.dispose();
  }

  String? minutes(String? input, {int minimum = 1, int maximum = 525600}) {
    final number = int.tryParse(input ?? '');
    return number == null || number < minimum || number > maximum
        ? 'Enter $minimum–$maximum whole minutes.'
        : null;
  }

  Future<void> pickTime(String key) async {
    final parts = (calendar[key] as String).split(':');
    final next = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: int.tryParse(parts.first) ?? 9,
        minute: int.tryParse(parts.last) ?? 0,
      ),
    );
    if (next != null && mounted)
      setState(
        () => calendar[key] =
            '${next.hour.toString().padLeft(2, '0')}:${next.minute.toString().padLeft(2, '0')}',
      );
  }

  Future<void> save() async {
    if (!form.currentState!.validate()) return;
    if ((calendar['weekdays'] as List).isEmpty ||
        (calendar['end'] as String).compareTo(calendar['start'] as String) <=
            0) {
      setState(
        () => calendarError =
            'Select a working day and a closing time later than opening time.',
      );
      return;
    }
    value['name'] = name.text.trim();
    value['response_minutes'] = int.parse(response.text);
    value['resolution_minutes'] = int.parse(resolution.text);
    calendar['timezone'] = timezone.text.trim();
    for (final kind in thresholds.keys) {
      final r = rule(kind);
      final rows = List.of(value['rules'] as List)
        ..removeWhere((row) => row['kind'] == kind);
      rows.add({...r, 'minutes': int.parse(thresholds[kind]!.text)});
      value['rules'] = rows;
    }
    final result = await widget.provider.save(value);
    if (result) {
      await widget.provider.load();
      if (mounted) Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) => ChangeNotifierProvider.value(
    value: widget.provider,
    child: Consumer<ServerSlaPolicyProvider>(
      builder: (context, provider, _) => PopScope(
        canPop: !provider.busy,
        child: AlertDialog(
          title: Text(
            value['id'] == null ? 'Create SLA Policy' : 'Edit SLA Policy',
          ),
          content: SizedBox(
            width: 720,
            child: SingleChildScrollView(
              child: Form(
                key: form,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Targets use business minutes. Existing ticket-cycle targets and calendars retain their applied snapshot.',
                    ),
                    const SizedBox(height: 16),
                    TextFormField(
                      controller: name,
                      maxLength: 100,
                      enabled: !provider.busy,
                      decoration: const InputDecoration(
                        labelText: 'Policy Name',
                      ),
                      validator: (text) => text == null || text.trim().isEmpty
                          ? 'Enter a policy name.'
                          : null,
                    ),
                    ConfigGrid(
                      children: [
                        DropdownButtonFormField<String>(
                          initialValue: value['ticket_type'] as String,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Ticket Type',
                          ),
                          items: [
                            for (final item in [
                              'both',
                              'internal_it',
                              'customer_support',
                            ])
                              DropdownMenuItem(
                                value: item,
                                child: Text(
                                  item == 'both'
                                      ? 'Both Types'
                                      : Display.label(item),
                                ),
                              ),
                          ],
                          onChanged: provider.busy
                              ? null
                              : (next) =>
                                    setState(() => value['ticket_type'] = next),
                        ),
                        DropdownButtonFormField<String>(
                          initialValue: value['priority'] as String,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Priority',
                          ),
                          items: [
                            for (final item in [
                              'critical',
                              'high',
                              'medium',
                              'low',
                              'all',
                            ])
                              DropdownMenuItem(
                                value: item,
                                child: Text(
                                  item == 'all'
                                      ? 'All Priorities'
                                      : Display.label(item),
                                ),
                              ),
                          ],
                          onChanged: provider.busy
                              ? null
                              : (next) =>
                                    setState(() => value['priority'] = next),
                        ),
                        DropdownButtonFormField<String>(
                          initialValue: value['team_id'] as String?,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Applicable Team',
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: null,
                              child: Text('Global / All Teams'),
                            ),
                            if (value['team_id'] != null &&
                                !provider.teams.any(
                                  (team) => team['id'] == value['team_id'],
                                ))
                              DropdownMenuItem(
                                value: value['team_id'] as String,
                                child: const Text(
                                  'Unavailable Team · Preserved',
                                ),
                              ),
                            for (final team in provider.teams)
                              DropdownMenuItem(
                                value: team['id'] as String,
                                child: Text(team['name'] as String),
                              ),
                          ],
                          onChanged: provider.busy
                              ? null
                              : (next) =>
                                    setState(() => value['team_id'] = next),
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('Policy Active'),
                          value:
                              value['active'] == true || value['active'] == 1,
                          onChanged: provider.busy
                              ? null
                              : (yes) => setState(() => value['active'] = yes),
                        ),
                        TextFormField(
                          controller: response,
                          enabled: !provider.busy,
                          decoration: const InputDecoration(
                            labelText: 'Response Business Minutes',
                          ),
                          keyboardType: TextInputType.number,
                          validator: (text) => minutes(text),
                        ),
                        TextFormField(
                          controller: resolution,
                          enabled: !provider.busy,
                          decoration: const InputDecoration(
                            labelText: 'Resolution Business Minutes',
                          ),
                          keyboardType: TextInputType.number,
                          validator: (text) => minutes(text),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Text(
                      'Business Calendar',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 16),
                    ConfigGrid(
                      children: [
                        TextFormField(
                          controller: timezone,
                          enabled: !provider.busy,
                          decoration: const InputDecoration(
                            labelText: 'IANA Timezone',
                            helperText:
                                'Example: Asia/Manila or UTC. Server validates the timezone.',
                          ),
                          validator: (text) =>
                              text == null || text.trim().isEmpty
                              ? 'Enter a timezone.'
                              : null,
                        ),
                        SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text('24/7 Calendar'),
                          value: calendar['always_open'] == true,
                          onChanged: provider.busy
                              ? null
                              : (yes) => setState(
                                  () => calendar['always_open'] = yes,
                                ),
                        ),
                        for (final key in ['start', 'end'])
                          TextFormField(
                            key: ValueKey((
                              'sla-calendar-time',
                              key,
                              calendar[key],
                            )),
                            initialValue: calendar[key] as String,
                            readOnly: true,
                            enabled:
                                !provider.busy &&
                                calendar['always_open'] != true,
                            decoration: InputDecoration(
                              labelText: key == 'start'
                                  ? 'Opening Time'
                                  : 'Closing Time',
                              suffixIcon: const Icon(Icons.schedule),
                            ),
                            onTap: () => pickTime(key),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final (index, day) in [
                          'Mon',
                          'Tue',
                          'Wed',
                          'Thu',
                          'Fri',
                          'Sat',
                          'Sun',
                        ].indexed)
                          FilterChip(
                            label: Text(day),
                            selected: (calendar['weekdays'] as List).contains(
                              index + 1,
                            ),
                            onSelected:
                                provider.busy || calendar['always_open'] == true
                                ? null
                                : (yes) => setState(() {
                                    final days = List.of(
                                      calendar['weekdays'] as List,
                                    );
                                    yes
                                        ? days.add(index + 1)
                                        : days.remove(index + 1);
                                    days.sort();
                                    calendar['weekdays'] = days;
                                  }),
                          ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      '24/7 ignores selected weekdays and hours; valid calendar values remain stored.',
                    ),
                    if (calendarError != null)
                      Text(
                        calendarError!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    const SizedBox(height: 16),
                    StoredExpansionTile(
                      storageId:
                          'sla-policy-escalations:${value['id'] ?? 'new'}',
                      maintainState: true,
                      title: const Text('Escalation Thresholds'),
                      children: [
                        const Text(
                          'Approaching uses business minutes remaining. Breached uses business minutes overdue; zero means first detected breach.',
                        ),
                        for (final kind in kinds)
                          Padding(
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            child: ConfigGrid(
                              children: [
                                SwitchListTile(
                                  contentPadding: EdgeInsets.zero,
                                  title: Text(Display.label(kind)),
                                  value: rule(kind)['enabled'] == true,
                                  onChanged: provider.busy
                                      ? null
                                      : (yes) =>
                                            updateRule(kind, 'enabled', yes),
                                ),
                                TextFormField(
                                  controller: threshold(kind),
                                  enabled: !provider.busy,
                                  decoration: const InputDecoration(
                                    labelText: 'Threshold Business Minutes',
                                  ),
                                  keyboardType: TextInputType.number,
                                  validator: (text) =>
                                      minutes(text, minimum: 0, maximum: 43200),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                    if (provider.error != null)
                      Text(
                        provider.error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: provider.busy ? null : () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: provider.busy ? null : save,
              child: Text(provider.busy ? 'Saving…' : 'Save Policy'),
            ),
          ],
        ),
      ),
    ),
  );
}

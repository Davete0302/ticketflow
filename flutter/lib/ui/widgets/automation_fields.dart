import 'package:flutter/material.dart';
import '../../core/formatting/display_format.dart';

/// Edits only the existing automation schema; values retain their API types.
class AutomationFields extends StatelessWidget {
  const AutomationFields({
    super.key,
    required this.rows,
    required this.destinations,
    required this.onChanged,
  });
  final List rows;
  final bool destinations;
  final ValueChanged<List> onChanged;
  static const choices = {
    'type': ['internal_it', 'customer_support'],
    'priority': ['low', 'medium', 'high', 'critical'],
    'types': ['internal_it', 'customer_support'],
    'workflows': ['critical', 'sla', 'daily'],
  };
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        destinations ? 'Alert Destinations' : 'Routing Rules',
        style: Theme.of(context).textTheme.titleMedium,
      ),
      for (final (index, raw) in rows.indexed) ...[
        Builder(
          builder: (context) {
            final row = Map<String, dynamic>.from(raw as Map);
            void update(String key, dynamic v) {
              final next = List.of(rows);
              next[index] = {...row, key: v};
              onChanged(next);
            }

            return Padding(
              key: ValueKey(row['id'] ?? index),
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${destinations ? 'Destination' : 'Rule'} ${index + 1}',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: () =>
                            onChanged(List.of(rows)..removeAt(index)),
                      ),
                    ],
                  ),
                  for (final key
                      in (destinations
                          ? [
                              'enabled',
                              'approved',
                              'chat_id',
                              'types',
                              'team_ids',
                              'workflows',
                            ]
                          : [
                              'enabled',
                              'order',
                              'type',
                              'category_id',
                              'priority',
                              'team_id',
                              'assignee_id',
                            ]))
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: row[key] is bool
                          ? SwitchListTile(
                              contentPadding: EdgeInsets.zero,
                              title: Text(Display.label(key)),
                              value: row[key] == true,
                              onChanged: (v) => update(key, v),
                            )
                          : row[key] is List && choices.containsKey(key)
                          ? Wrap(
                              spacing: 8,
                              children: [
                                for (final option in choices[key]!)
                                  FilterChip(
                                    label: Text(Display.label(option)),
                                    selected: (row[key] as List).contains(
                                      option,
                                    ),
                                    onSelected: (v) {
                                      final list = List.of(row[key] as List);
                                      v
                                          ? list.add(option)
                                          : list.remove(option);
                                      update(key, list);
                                    },
                                  ),
                              ],
                            )
                          : choices.containsKey(key)
                          ? DropdownButtonFormField<String>(
                              initialValue: row[key] as String?,
                              isExpanded: true,
                              decoration: InputDecoration(
                                labelText: Display.label(key),
                              ),
                              items: [
                                const DropdownMenuItem(
                                  value: null,
                                  child: Text('No Restriction'),
                                ),
                                for (final option in choices[key]!)
                                  DropdownMenuItem(
                                    value: option,
                                    child: Text(Display.label(option)),
                                  ),
                              ],
                              onChanged: (v) => update(key, v),
                            )
                          : TextFormField(
                              initialValue: row[key] is List
                                  ? (row[key] as List).join(', ')
                                  : '${row[key] ?? ''}',
                              keyboardType: key == 'order'
                                  ? TextInputType.number
                                  : TextInputType.text,
                              decoration: InputDecoration(
                                labelText: Display.label(key),
                                helperText: key == 'team_ids'
                                    ? 'Comma-separated team identifiers; blank includes all teams'
                                    : null,
                              ),
                              validator: (v) =>
                                  ['team_id', 'chat_id'].contains(key) &&
                                      (v == null || v.trim().isEmpty)
                                  ? 'This field is required.'
                                  : key == 'order' &&
                                        int.tryParse(v ?? '') == null
                                  ? 'Enter a whole number.'
                                  : null,
                              onChanged: (v) => update(
                                key,
                                key == 'order'
                                    ? int.tryParse(v) ?? 0
                                    : key == 'team_ids'
                                    ? v
                                          .split(',')
                                          .map((e) => e.trim())
                                          .where((e) => e.isNotEmpty)
                                          .toList()
                                    : v.isEmpty
                                    ? null
                                    : v,
                              ),
                            ),
                    ),
                  const Divider(),
                ],
              ),
            );
          },
        ),
      ],
      Align(
        alignment: Alignment.centerLeft,
        child: OutlinedButton.icon(
          icon: const Icon(Icons.add),
          label: Text(destinations ? 'Add Destination' : 'Add Routing Rule'),
          onPressed: () => onChanged([
            ...rows,
            destinations
                ? {
                    'id': 'config_${DateTime.now().microsecondsSinceEpoch}',
                    'enabled': false,
                    'approved': false,
                    'chat_id': '',
                    'types': ['internal_it'],
                    'team_ids': [],
                    'workflows': ['critical'],
                  }
                : {
                    'id': 'config_${DateTime.now().microsecondsSinceEpoch}',
                    'enabled': false,
                    'order': rows.length,
                    'type': null,
                    'category_id': null,
                    'priority': null,
                    'team_id': '',
                    'assignee_id': null,
                  },
          ]),
        ),
      ),
    ],
  );
}

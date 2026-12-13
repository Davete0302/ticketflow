import '../../core/formatting/display_format.dart';
import 'package:flutter/material.dart';
import '../../core/services/report_service.dart';

String reportLabel(String code) =>
    const {
      'open',
      'in_progress',
      'pending',
      'resolved',
      'closed',
      'cancelled',
      'low',
      'medium',
      'high',
      'critical',
      'internal_it',
      'customer_support',
    }.contains(code)
    ? Display.label(code)
    : code;

class CountBars extends StatelessWidget {
  const CountBars(this.title, this.groups, {super.key});
  final String title;
  final List<GroupCount> groups;
  @override
  Widget build(BuildContext context) {
    final maximum = groups.fold<int>(
      1,
      (value, group) => group.count > value ? group.count : value,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 16),
            if (groups.isEmpty) const Text('No matching data.'),
            for (final group in groups)
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Column(
                  children: [
                    Row(
                      children: [
                        Expanded(child: Text(reportLabel(group.label))),
                        const SizedBox(width: 12),
                        Text(Display.number(group.count)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    LinearProgressIndicator(
                      value: group.count / maximum,
                      minHeight: 5,
                      borderRadius: BorderRadius.circular(4),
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

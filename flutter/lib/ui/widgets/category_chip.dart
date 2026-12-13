import 'package:flutter/material.dart';
import '../../core/formatting/display_format.dart';

class CategoryChip extends StatelessWidget {
  const CategoryChip(this.name, {super.key});
  final String name;
  @override
  Widget build(BuildContext context) {
    var hash = 0;
    for (final unit in name.codeUnits) {
      hash = (hash * 31 + unit) & 0x7fffffff;
    }
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = HSLColor.fromAHSL(
      1,
      (hash % 360).toDouble(),
      .62,
      dark ? .72 : .36,
    ).toColor();
    final value = name.toLowerCase();
    final icon = value.contains('hardware')
        ? Icons.computer_outlined
        : value.contains('network')
        ? Icons.wifi
        : value.contains('account') || value.contains('access')
        ? Icons.manage_accounts_outlined
        : value.contains('customer')
        ? Icons.support_agent
        : value.contains('software') || value.contains('internal')
        ? Icons.code
        : Icons.folder_outlined;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              Display.label(name),
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

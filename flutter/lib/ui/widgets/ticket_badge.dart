import '../../core/formatting/display_format.dart';
import 'package:flutter/material.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/app_constants.dart';

class TicketBadge extends StatelessWidget {
  const TicketBadge.status(this.status, {super.key}) : priority = null;
  const TicketBadge.priority(this.priority, {super.key}) : status = null;
  final TicketStatus? status;
  final TicketPriority? priority;
  @override
  Widget build(BuildContext context) {
    final baseColor = status != null
        ? AppColors.status(status!)
        : AppColors.priority(priority!);
    final color = priority != null
        ? (priority == TicketPriority.medium ? const Color(0xFFF2B824) : baseColor)
        : Theme.of(context).brightness == Brightness.dark
        ? Color.lerp(baseColor, Colors.white, .35)!
        : baseColor;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: priority != null ? color : color.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        status?.label ?? priority!.label,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: priority != null
              ? (priority == TicketPriority.medium ? const Color(0xFF241A00) : Colors.white)
              : color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

String ticketDate(DateTime date) => Display.date(date);

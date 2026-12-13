import 'package:flutter/material.dart';
import 'app_constants.dart';

abstract final class AppColors {
  static const primary = Color(0xFF3F46BC);
  static const ink = Color(0xFF17213B);
  static const muted = Color(0xFF566078);
  static const canvas = Color(0xFFF5F6FA);
  static const border = Color(0xFFE1E5EE);
  static const success = Color(0xFF176746);
  static const warning = Color(0xFF825A0A);
  static const danger = Color(0xFFAF2938);
  static const sidebar = Color(0xFF161F39);
  static const sidebarMuted = Color(0xFFBFC8DE);
  static const white = Colors.white;
  static Color status(TicketStatus value) => switch (value) {
    TicketStatus.open => const Color(0xFF3675D4),
    TicketStatus.inProgress => const Color(0xFF805AD5),
    TicketStatus.pending => const Color(0xFFD19625),
    TicketStatus.resolved => const Color(0xFF239573),
    TicketStatus.closed => const Color(0xFF718096),
    TicketStatus.cancelled => const Color(0xFFD14B5A),
  };
  static Color priority(TicketPriority value) => switch (value) {
    TicketPriority.low => const Color(0xFF16805D),
    TicketPriority.medium => const Color(0xFF946A00),
    TicketPriority.high => const Color(0xFFBF4A0B),
    TicketPriority.critical => const Color(0xFFC6283D),
  };
}

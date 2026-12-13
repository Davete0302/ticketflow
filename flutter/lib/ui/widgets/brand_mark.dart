import 'package:flutter/material.dart';

/// Shared app identity; the same artwork is used by the Windows and web icons.
class TicketFlowMark extends StatelessWidget {
  const TicketFlowMark({super.key, this.size = 36});
  final double size;

  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/branding/ticketflow-mark.png',
    width: size,
    height: size,
    fit: BoxFit.contain,
    semanticLabel: 'TicketFlow',
    filterQuality: FilterQuality.high,
  );
}

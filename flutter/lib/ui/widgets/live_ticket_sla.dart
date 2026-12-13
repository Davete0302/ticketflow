import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_initializer.dart';
import '../screens/notifications/server_notifications_screen.dart';

class LiveTicketSla extends StatefulWidget {
  const LiveTicketSla({
    super.key,
    required this.ticketId,
    required this.initial,
  });
  final String ticketId;
  final Map<String, dynamic>? initial;
  @override
  State<LiveTicketSla> createState() => _LiveTicketSlaState();
}

class _LiveTicketSlaState extends State<LiveTicketSla> {
  Timer? timer;
  Map<String, dynamic>? current;
  bool busy = false;
  bool stale = false;
  @override
  void initState() {
    super.initState();
    current = widget.initial;
    timer = Timer.periodic(const Duration(seconds: 30), (_) => refresh());
  }

  @override
  void didUpdateWidget(covariant LiveTicketSla old) {
    super.didUpdateWidget(old);
    if (old.initial != widget.initial) {
      current = widget.initial;
      stale = false;
    }
  }

  Future<void> refresh() async {
    if (busy || current?['tracked'] != true) return;
    busy = true;
    final id = widget.ticketId;
    try {
      final result =
          await context.read<AppServices>().api!.request(
                'GET',
                'tickets/$id/sla',
              )
              as Map;
      if (mounted && widget.ticketId == id)
        setState(() {
          current = Map<String, dynamic>.from(result['current'] as Map);
          stale = false;
        });
    } catch (_) {
      if (mounted) setState(() => stale = true);
    } finally {
      busy = false;
    }
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ServerSlaSummary(sla: current),
      Text(
        stale
            ? 'SLA update unavailable. Showing last server values.'
            : 'Business-time countdown refreshes every 30 seconds; pauses follow the server calendar.',
        style: Theme.of(context).textTheme.labelSmall,
      ),
    ],
  );
}

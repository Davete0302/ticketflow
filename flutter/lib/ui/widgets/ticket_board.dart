import '../../core/services/ticket_service.dart';
import '../../core/services/password_service.dart';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_initializer.dart';
import '../../core/constants/app_constants.dart';
import '../../core/constants/app_colors.dart';
import '../../core/constants/auth_constants.dart';
import '../../core/constants/ticket_constants.dart';
import '../../core/models/ticket.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/providers/ticket_list_provider.dart';
import '../../core/formatting/display_format.dart';
import '../../core/logging/app_logger.dart';
import '../screens/notifications/server_notifications_screen.dart';
import 'ticket_badge.dart';
import 'category_chip.dart';

class TicketViewPreference {
  static File file(BuildContext c) =>
      File('${c.read<AppServices>().paths.settings}/ticket-view.txt');
  static Future<bool> load(BuildContext c) async {
    try {
      final f = file(c);
      return !await f.exists() || await f.readAsString() != 'list';
    } catch (e, s) {
      AppLogger.log(
        LogCategory.warning,
        'Ticket view preference unavailable',
        error: e,
        stack: s,
      );
      return true;
    }
  }

  static Future<void> save(BuildContext c, bool board) async {
    try {
      await file(c).writeAsString(board ? 'board' : 'list', flush: true);
    } catch (e, s) {
      AppLogger.log(
        LogCategory.warning,
        'Ticket view preference could not be saved',
        error: e,
        stack: s,
      );
    }
  }
}

class TicketBoard extends StatefulWidget {
  const TicketBoard({super.key, required this.open, this.showTerminal = true});
  final bool showTerminal;
  final ValueChanged<String> open;
  @override
  State<TicketBoard> createState() => _TicketBoardState();
}

class _TicketBoardState extends State<TicketBoard> {
  bool busy = false;
  final _horizontal = ScrollController();
  @override
  void dispose() {
    _horizontal.dispose();
    super.dispose();
  }

  String? error;
  List<TicketStatus> choices(Ticket t) {
    final a = context.read<AuthProvider>();
    return (TicketRules.transitions[t.status] ?? {}).where((next) {
      if (next == TicketStatus.open && TicketRules.terminal(t.status)) {
        if (t.status == TicketStatus.resolved)
          return t.resolvedAt != null &&
              DateTime.now().toUtc().difference(t.resolvedAt!) <=
                  TicketRules.reopenWindow &&
              a.hasPermission(
                t.requesterId == a.currentUser?.id
                    ? Permissions.replyOwn
                    : Permissions.updateTickets,
              );
        return a.currentUser?.role == UserRole.administrator &&
            a.hasPermission(Permissions.updateTickets);
      }
      return a.hasPermission(
        next == TicketStatus.resolved
            ? Permissions.resolveTickets
            : Permissions.updateTickets,
      );
    }).toList();
  }

  Future<void> move(Ticket t, TicketStatus next) async {
    if (busy || !choices(t).contains(next)) return;
    setState(() {
      busy = true;
      error = null;
    });
    final p = context.read<TicketListProvider>();
    try {
      final detail = await p.service.detail(t.id);
      if (!mounted) return;
      if (detail.ticket.version != t.version)
        throw const TicketFailure(
          'This ticket changed. Refresh before trying again.',
        );
      if (!detail.staff &&
          !(t.status == TicketStatus.resolved &&
              next == TicketStatus.open &&
              t.requesterId == context.read<AuthProvider>().currentUser?.id))
        throw const TicketFailure(
          'You do not have permission to change this ticket.',
        );
      if (!mounted) return;
      var reason = '', awaiting = true;
      final requiredReason =
          {
            TicketStatus.pending,
            TicketStatus.resolved,
            TicketStatus.cancelled,
          }.contains(next) ||
          (next == TicketStatus.open && TicketRules.terminal(t.status));
      final form = GlobalKey<FormState>();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => StatefulBuilder(
          builder: (context, setDialog) => AlertDialog(
            title: Text('Move ${t.reference} to ${next.label}?'),
            content: SizedBox(
              width: 420,
              child: SingleChildScrollView(
                child: Form(
                  key: form,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        maxLength: 2000,
                        maxLines: 2,
                        decoration: InputDecoration(
                          labelText: requiredReason
                              ? 'Public Reason *'
                              : 'Public Reason (Optional)',
                        ),
                        onChanged: (v) => reason = v,
                        validator: (v) =>
                            requiredReason && (v == null || v.trim().isEmpty)
                            ? 'Enter a reason before continuing.'
                            : null,
                      ),
                      if (next == TicketStatus.pending)
                        CheckboxListTile(
                          title: const Text('Awaiting Requester'),
                          value: awaiting,
                          onChanged: (v) =>
                              setDialog(() => awaiting = v ?? true),
                        ),
                    ],
                  ),
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (form.currentState!.validate())
                    Navigator.pop(context, true);
                },
                child: const Text('Change Status'),
              ),
            ],
          ),
        ),
      );
      if (confirmed != true) return;
      await p.service.transition(
        t.id,
        t.version,
        next,
        reason: reason,
        awaitingRequester: awaiting,
      );
      await p.load();
    } catch (e, s) {
      AppLogger.log(
        LogCategory.error,
        'Board transition failed',
        error: e,
        stack: s,
      );
      if (mounted)
        setState(
          () => error = e is AccountFailure
              ? e.message
              : 'The status could not be changed. Refresh the board and try again.',
        );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<TicketListProvider>();
    final tickets = p.page.tickets;
    return LayoutBuilder(
      builder: (context, constraints) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (busy) const LinearProgressIndicator(),
          if (error != null)
            Text(
              error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),

          Expanded(
            child: Scrollbar(
              controller: _horizontal,
              thumbVisibility: true,
              trackVisibility: true,
              scrollbarOrientation: ScrollbarOrientation.bottom,
              notificationPredicate: (notification) =>
                  notification.metrics.axis == Axis.horizontal,
              child: SingleChildScrollView(
                controller: _horizontal,
                padding: const EdgeInsets.only(bottom: 16),
                key: const PageStorageKey('ticket-board-horizontal-scroll'),
                scrollDirection: Axis.horizontal,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final status in TicketStatus.values.where(
                      (s) =>
                          widget.showTerminal ||
                          !{
                            TicketStatus.closed,
                            TicketStatus.cancelled,
                          }.contains(s),
                    ))
                      Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: SizedBox(
                          width:
                              ((constraints.maxWidth -
                                          (TicketStatus.values.length - 1) *
                                              12) /
                                      TicketStatus.values.length)
                                  .clamp(240.0, double.infinity),
                          child: DragTarget<Ticket>(
                            onWillAcceptWithDetails: (d) =>
                                !busy && choices(d.data).contains(status),
                            onAcceptWithDetails: (d) => move(d.data, status),
                            builder: (context, candidates, rejected) => Container(
                              decoration: BoxDecoration(
                                color: candidates.isNotEmpty
                                    ? Theme.of(
                                        context,
                                      ).colorScheme.primaryContainer
                                    : Theme.of(
                                        context,
                                      ).colorScheme.surfaceContainerLow,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: AppColors.status(status),
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            status.label,
                                            style: Theme.of(
                                              context,
                                            ).textTheme.titleSmall,
                                          ),
                                        ),
                                        Text(
                                          '${tickets.where((t) => t.status == status).length} loaded',
                                        ),
                                      ],
                                    ),
                                  ),
                                  Expanded(
                                    child: ListView(
                                      key: PageStorageKey(
                                        'ticket-board-column:${status.code}',
                                      ),
                                      padding: const EdgeInsets.fromLTRB(
                                        8,
                                        0,
                                        8,
                                        64,
                                      ),
                                      children: [
                                        if (!tickets.any(
                                          (t) => t.status == status,
                                        ))
                                          const Padding(
                                            padding: EdgeInsets.all(16),
                                            child: Text('No loaded tickets.'),
                                          ),
                                        for (final t in tickets.where(
                                          (t) => t.status == status,
                                        ))
                                          Builder(
                                            builder: (context) {
                                              final card = Card(
                                                child: Padding(
                                                  padding: const EdgeInsets.all(
                                                    12,
                                                  ),
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .stretch,
                                                    children: [
                                                      Row(
                                                        children: [
                                                          Expanded(
                                                            child: Text(
                                                              t.reference,
                                                              style:
                                                                  Theme.of(
                                                                        context,
                                                                      )
                                                                      .textTheme
                                                                      .labelSmall,
                                                            ),
                                                          ),
                                                          TicketBadge.priority(
                                                            t.priority,
                                                          ),
                                                        ],
                                                      ),
                                                      TextButton(
                                                        style:
                                                            TextButton.styleFrom(
                                                              alignment: Alignment
                                                                  .centerLeft,
                                                              padding:
                                                                  EdgeInsets
                                                                      .zero,
                                                            ),
                                                        onPressed: () =>
                                                            widget.open(
                                                              '/tickets/${t.id}',
                                                            ),
                                                        child: Text(
                                                          t.title,
                                                          style:
                                                              Theme.of(context)
                                                                  .textTheme
                                                                  .titleSmall,
                                                          maxLines: 3,
                                                          overflow: TextOverflow
                                                              .ellipsis,
                                                        ),
                                                      ),
                                                      CategoryChip(
                                                        t.categoryName,
                                                      ),
                                                      Text(
                                                        t.assigneeName ??
                                                            t.teamName ??
                                                            'Unassigned',
                                                        style: Theme.of(
                                                          context,
                                                        ).textTheme.bodySmall,
                                                      ),
                                                      if (t.serverSla != null)
                                                        ServerSlaSummary(
                                                          sla: t.serverSla,
                                                          compact: true,
                                                        ),
                                                      Text(
                                                        'Age ${Display.age(t.createdAt)} · Updated ${Display.date(t.updatedAt)}',
                                                        style: Theme.of(
                                                          context,
                                                        ).textTheme.labelSmall,
                                                      ),
                                                      if (choices(t).isNotEmpty)
                                                        PopupMenuButton<
                                                          TicketStatus
                                                        >(
                                                          enabled: !busy,
                                                          tooltip:
                                                              'Change Status',
                                                          onSelected: (next) =>
                                                              move(t, next),
                                                          itemBuilder: (_) => [
                                                            for (final next
                                                                in choices(t))
                                                              PopupMenuItem(
                                                                value: next,
                                                                child: Text(
                                                                  next.label,
                                                                ),
                                                              ),
                                                          ],
                                                          child: const Padding(
                                                            padding:
                                                                EdgeInsets.symmetric(
                                                                  vertical: 10,
                                                                ),
                                                            child: Text(
                                                              'Change Status ▾',
                                                            ),
                                                          ),
                                                        ),
                                                    ],
                                                  ),
                                                ),
                                              );
                                              return Padding(
                                                padding: const EdgeInsets.only(
                                                  bottom: 8,
                                                ),
                                                child:
                                                    Theme.of(
                                                              context,
                                                            ).platform ==
                                                            TargetPlatform
                                                                .android ||
                                                        busy ||
                                                        choices(t).isEmpty
                                                    ? card
                                                    : Draggable<Ticket>(
                                                        data: t,
                                                        feedback: Material(
                                                          elevation: 4,
                                                          child: SizedBox(
                                                            width: 260,
                                                            child: Padding(
                                                              padding:
                                                                  const EdgeInsets.all(
                                                                    12,
                                                                  ),
                                                              child: Text(
                                                                t.reference,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                        childWhenDragging:
                                                            Opacity(
                                                              opacity: .4,
                                                              child: card,
                                                            ),
                                                        child: card,
                                                      ),
                                              );
                                            },
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

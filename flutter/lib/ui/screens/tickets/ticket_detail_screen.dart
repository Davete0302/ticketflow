import '../../widgets/live_ticket_sla.dart';
import '../../../core/formatting/display_format.dart';
import '../../widgets/workspace_components.dart';
import 'package:flutter/material.dart';
import '../../../core/app_initializer.dart';
import '../ai/server_ai_panel.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/auth_constants.dart';
import '../../../core/constants/ticket_constants.dart';
import '../../../core/models/ticket.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/ticket_detail_provider.dart';
import '../../../core/services/attachment_service.dart';
import '../../../core/services/password_service.dart';
import '../../widgets/ticket_badge.dart';
import 'ticket_editor_form.dart';
import '../notifications/server_notifications_screen.dart';

class TicketDetailScreen extends StatefulWidget {
  const TicketDetailScreen({super.key});
  @override
  State<TicketDetailScreen> createState() => _TicketDetailScreenState();
}

class _TicketDetailScreenState extends State<TicketDetailScreen> {
  final _reply = TextEditingController(), _reason = TextEditingController();
  bool _internal = false;
  List<AttachmentInput> _replyFiles = [];
  @override
  void initState() {
    super.initState();
    _reply.addListener(_draftChanged);
    _reason.addListener(_draftChanged);
  }

  void _draftChanged() {
    if (mounted)
      context.read<TicketDetailProvider>().hasDraft =
          _reply.text.isNotEmpty ||
          _reason.text.isNotEmpty ||
          _replyFiles.isNotEmpty;
  }

  @override
  void dispose() {
    _reply.dispose();
    _reason.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final provider = context.read<TicketDetailProvider>();
    String? warning;
    final success = await provider.execute((ticket) async {
      final comment = await provider.service.reply(
        ticket.id,
        ticket.version,
        _reply.text,
        internal: _internal,
      );
      if (_replyFiles.isNotEmpty) {
        try {
          await provider.files.add(
            ticket.id,
            ticket.version + 1,
            _replyFiles,
            internal: _internal,
            commentId: comment,
          );
        } on AccountFailure catch (error) {
          warning = error.message;
        } catch (_) {
          warning = 'Reply saved, but files could not be attached.';
        }
      }
    });
    if (success && mounted) {
      setState(() {
        _reply.clear();
        _replyFiles = [];
      });
      _draftChanged();
      if (warning != null) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(warning!)));
      }
    }
  }

  Future<void> _pick({bool standalone = false}) async {
    final provider = context.read<TicketDetailProvider>();
    try {
      final files = await provider.files.pick();
      if (!mounted || files.isEmpty) return;
      if (standalone) {
        await provider.execute(
          (ticket) => provider.files.add(
            ticket.id,
            ticket.version,
            files,
            internal: _internal,
          ),
        );
      } else {
        setState(() => _replyFiles = files);
        _draftChanged();
      }
    } on AccountFailure catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The file picker could not open.')),
        );
      }
    }
  }

  Future<void> _file(TicketAttachment file, bool save) async {
    final provider = context.read<TicketDetailProvider>();
    try {
      if (save) {
        await provider.files.save(file.id);
      } else {
        await provider.files.open(file.id);
      }
    } on AccountFailure catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(error.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('The attachment could not be opened or saved.'),
          ),
        );
      }
    }
  }

  Future<void> _edit() async {
    final provider = context.read<TicketDetailProvider>();
    await showDialog<void>(
      context: context,
      builder: (_) => ChangeNotifierProvider.value(
        value: provider,
        child: Dialog(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 800),
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(24),
              child: TicketEditorForm(initial: provider.detail!.ticket),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _assign() async {
    final provider = context.read<TicketDetailProvider>(),
        ticket = provider.detail!.ticket,
        options = provider.options!;
    final administrator =
        context.read<AuthProvider>().currentUser!.role ==
        UserRole.administrator;
    var joinTeam = false;
    var team = options.teams.any((value) => value.id == ticket.teamId)
        ? ticket.teamId
        : null;
    var assignee = options.staff.any((value) => value.id == ticket.assigneeId)
        ? ticket.assigneeId
        : null;
    final selected = await showDialog<(String?, String?, bool)>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) {
          final people = options.staff
              .where(
                (person) =>
                    administrator ||
                    team == null ||
                    person.role == 'administrator' ||
                    (options.members[team]?.contains(person.id) ?? false),
              )
              .toList();
          if (!people.any((person) => person.id == assignee)) assignee = null;
          return AlertDialog(
            title: const Text(TicketLabels.assignment),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: team,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: TicketLabels.team,
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text(TicketLabels.unassigned),
                      ),
                      for (final value in options.teams)
                        DropdownMenuItem(
                          value: value.id,
                          child: Text(value.name),
                        ),
                    ],
                    onChanged: (value) => setState(() {
                      team = value;
                      assignee = null;
                    }),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    key: ValueKey('person-$team-$assignee'),
                    initialValue: assignee,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: TicketLabels.assignee,
                    ),
                    items: [
                      const DropdownMenuItem(
                        value: null,
                        child: Text(TicketLabels.unassigned),
                      ),
                      for (final person in people)
                        DropdownMenuItem(
                          value: person.id,
                          child: Text(
                            person.name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (value) => setState(() => assignee = value),
                  ),
                  if (administrator && team != null)
                    CheckboxListTile(
                      value: joinTeam,
                      onChanged: (value) => setState(() => joinTeam = value!),
                      title: const Text('Add assignee to this team if needed'),
                    ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text(TicketLabels.cancel),
              ),
              FilledButton(
                onPressed: () =>
                    Navigator.pop(context, (team, assignee, joinTeam)),
                child: const Text(TicketLabels.save),
              ),
            ],
          );
        },
      ),
    );
    if (selected != null) {
      await provider.execute(
        (current) => provider.service.assign(
          current.id,
          ticket.version,
          teamId: selected.$1,
          assigneeId: selected.$2,
          addToTeam: selected.$3,
        ),
      );
    }
  }

  Future<void> _transition(List<TicketStatus> choices) async {
    final provider = context.read<TicketDetailProvider>(),
        ticket = provider.detail!.ticket;
    var next = choices.first, awaiting = true;
    final reason = _reason;
    reason.clear();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setState) => AlertDialog(
          title: const Text('Confirm Status Change'),
          content: SingleChildScrollView(
            child: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<TicketStatus>(
                    initialValue: next,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: TicketLabels.status,
                    ),
                    items: [
                      for (final status in choices)
                        DropdownMenuItem(
                          value: status,
                          child: Text(status.label),
                        ),
                    ],
                    onChanged: (value) => setState(() => next = value!),
                  ),
                  const SizedBox(height: 16),
                  TextField(
                    controller: reason,
                    maxLength: 2000,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: TicketLabels.reason,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (next == TicketStatus.pending)
                    CheckboxListTile(
                      value: awaiting,
                      onChanged: (value) => setState(() => awaiting = value!),
                      title: const Text(TicketLabels.awaitingRequester),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text(TicketLabels.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      ),
    );
    final text = reason.text;
    if (confirmed == true) {
      await provider.execute(
        (_) => provider.service.transition(
          ticket.id,
          ticket.version,
          next,
          reason: text,
          awaitingRequester: awaiting,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TicketDetailProvider>(),
        auth = context.watch<AuthProvider>(),
        detail = provider.detail;
    if (provider.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (detail == null) {
      return Column(
        children: [
          Text(provider.error ?? TicketLabels.unavailable),
          TextButton(
            onPressed: provider.load,
            child: const Text(TicketLabels.refresh),
          ),
        ],
      );
    }
    final ticket = detail.ticket,
        staff = detail.staff,
        terminal = TicketRules.terminal(ticket.status);
    final canReply = staff
        ? auth.hasPermission(Permissions.respondTickets)
        : ticket.requesterId == auth.currentUser!.id &&
              auth.hasPermission(Permissions.replyOwn);
    final choices = (TicketRules.transitions[ticket.status] ?? {}).where((
      status,
    ) {
      if (terminal) {
        if (status == TicketStatus.open) {
          if (ticket.status == TicketStatus.resolved) {
            return (staff || ticket.requesterId == auth.currentUser!.id) &&
                ticket.resolvedAt != null &&
                DateTime.now().toUtc().difference(ticket.resolvedAt!) <=
                    TicketRules.reopenWindow;
          }
          return auth.currentUser!.role == UserRole.administrator && staff;
        }
        return staff && auth.hasPermission(Permissions.updateTickets);
      }
      return staff &&
          auth.hasPermission(
            status == TicketStatus.resolved
                ? Permissions.resolveTickets
                : Permissions.updateTickets,
          );
    }).toList();
    Widget section(String label, Widget child) =>
        WorkspaceSection(title: label, child: child);
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (context.read<AppServices>().isServer &&
            auth.hasPermission('ai.use'))
          ServerAiPanel(
            ticketId: ticket.id,
            version: ticket.version,
            staff: staff,
            onDraft: (value) {
              setState(() {
                _reply.text = value;
                _internal = false;
              });
              _draftChanged();
            },
          ),
        Text(ticket.reference, style: Theme.of(context).textTheme.labelLarge),
        const SizedBox(height: 8),
        SelectableText(
          ticket.title,
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            TicketBadge.status(ticket.status),
            TicketBadge.priority(ticket.priority),
          ],
        ),
        const SizedBox(height: 16),
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: provider.working ? null : provider.load,
              icon: const Icon(Icons.refresh),
              label: const Text(TicketLabels.refresh),
            ),
            if (staff &&
                !terminal &&
                auth.hasPermission(Permissions.editTickets))
              OutlinedButton(
                onPressed: provider.working ? null : _edit,
                child: const Text(TicketLabels.edit),
              ),
            if (staff &&
                !terminal &&
                auth.hasPermission(Permissions.assignTickets))
              OutlinedButton(
                onPressed: provider.working ? null : _assign,
                child: const Text(TicketLabels.assignment),
              ),
            if (choices.isNotEmpty)
              FilledButton(
                onPressed: provider.working ? null : () => _transition(choices),
                child: Text(
                  terminal &&
                          choices.length == 1 &&
                          choices.single == TicketStatus.open
                      ? TicketLabels.reopen
                      : TicketLabels.transition,
                ),
              ),
          ],
        ),
        if (provider.working) const LinearProgressIndicator(),
        if (ticket.serverSla != null)
          LiveTicketSla(
            key: ValueKey(('ticket-sla', ticket.id)),
            ticketId: ticket.id,
            initial: ticket.serverSla,
          ),
        if (provider.updatesAvailable)
          const Padding(
            padding: EdgeInsets.only(bottom: 12),
            child: Text(
              'Updates are available. Your draft was preserved; refresh before submitting if you want the latest ticket version.',
            ),
          ),
        if (provider.error != null)
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Text(
              provider.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        section('Request Description', SelectableText(ticket.description)),
        section(
          'Ticket details',
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${ticket.type.label} · ${ticket.categoryName}'),
              Text(
                'Requester: ${ticket.requesterName}\nCreated by: ${ticket.creatorName}\nAssignee: ${ticket.assigneeName ?? TicketLabels.unassigned}\nTeam: ${ticket.teamName ?? TicketLabels.unassigned}',
              ),
              const SizedBox(height: 12),
              Text(
                'Created ${ticketDate(ticket.createdAt)}\nUpdated ${ticketDate(ticket.updatedAt)}${ticket.resolvedAt == null ? '' : '\nResolved ${ticketDate(ticket.resolvedAt!)}'}',
              ),
            ],
          ),
        ),
        section(
          TicketLabels.conversation,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (detail.comments.isEmpty) const Text('No replies yet.'),
              for (final comment in detail.comments)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: comment.visibility == 'internal'
                          ? Theme.of(context).colorScheme.tertiaryContainer
                                .withValues(alpha: .35)
                          : Theme.of(context).colorScheme.surface,
                      border: Border(
                        left: BorderSide(
                          width: 3,
                          color: comment.visibility == 'internal'
                              ? Theme.of(context).colorScheme.tertiary
                              : Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${comment.author} · ${ticketDate(comment.createdAt)}${comment.visibility == 'internal' ? ' · Internal note' : ''}',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(height: 6),
                        SelectableText(
                          comment.body,
                          style: Theme.of(
                            context,
                          ).textTheme.bodyMedium?.copyWith(height: 1.7),
                        ),
                        for (final file in detail.attachments.where(
                          (file) => file.commentId == comment.id,
                        ))
                          TextButton.icon(
                            onPressed: () => _file(file, false),
                            icon: const Icon(Icons.attach_file),
                            label: Text(file.name),
                          ),
                      ],
                    ),
                  ),
                ),
              if (!terminal &&
                  (canReply ||
                      (staff &&
                          auth.hasPermission(Permissions.internalNotes)))) ...[
                if (staff && auth.hasPermission(Permissions.internalNotes))
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(TicketLabels.note),
                    value: _internal,
                    onChanged: provider.working
                        ? null
                        : (value) => setState(() => _internal = value),
                  ),
                if (context.read<AppServices>().isServer &&
                    staff &&
                    !_internal &&
                    auth.hasPermission('ai.use'))
                  ServerAiPanel(
                    ticketId: ticket.id,
                    version: ticket.version,
                    staff: staff,
                    replyOnly: true,
                    onDraft: (draft) => setState(() {
                      _reply.text = draft;
                      _internal = false;
                    }),
                  ),
                TextField(
                  controller: _reply,
                  maxLength: 20000,
                  minLines: 3,
                  maxLines: 6,
                  decoration: InputDecoration(
                    labelText: _internal
                        ? TicketLabels.note
                        : TicketLabels.reply,
                    border: const OutlineInputBorder(),
                  ),
                ),
                Wrap(
                  spacing: 12,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: provider.working ? null : () => _pick(),
                      icon: const Icon(Icons.attach_file),
                      label: const Text(TicketLabels.addFiles),
                    ),
                    FilledButton(
                      onPressed: provider.working ? null : _send,
                      child: Text(
                        _internal ? TicketLabels.note : TicketLabels.reply,
                      ),
                    ),
                  ],
                ),
                for (final file in _replyFiles) Text(file.name),
              ],
            ],
          ),
        ),
        section(
          TicketLabels.files,
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (detail.attachments.isEmpty) const Text('No attachments.'),
              for (final file in detail.attachments)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(file.name),
                  subtitle: Text(
                    '${Display.bytes(file.size)} · ${Display.label(file.visibility)}',
                  ),
                  trailing: Wrap(
                    children: [
                      IconButton(
                        tooltip: 'Open',
                        onPressed: () => _file(file, false),
                        icon: const Icon(Icons.open_in_new),
                      ),
                      IconButton(
                        tooltip: 'Save A Copy',
                        onPressed: () => _file(file, true),
                        icon: const Icon(Icons.download),
                      ),
                    ],
                  ),
                ),
              if (!terminal && canReply)
                OutlinedButton(
                  onPressed: provider.working
                      ? null
                      : () => _pick(standalone: true),
                  child: Text(
                    _internal ? 'Attach internal files' : 'Attach public files',
                  ),
                ),
              const Text(TicketLabels.filePolicy),
            ],
          ),
        ),
        section(
          TicketLabels.activity,
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final event in detail.activity)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${event.actor} · ${ticketDate(event.occurredAt)}${event.visibility == 'internal' ? ' · Internal' : ''}',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(Display.activity(event.description)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );

    final header = <Widget>[], main = <Widget>[], metadata = <Widget>[];
    final panes = <String, Widget>{};
    final insights = <Widget>[];
    for (final part in content.children) {
      if (part is ServerAiPanel) {
        insights.add(part);
      } else if (part is ServerSlaSummary || part is LiveTicketSla) {
        metadata.add(part);
      } else if (part is WorkspaceSection &&
          part.title == TicketLabels.activity) {
        panes['Activity'] = part.child;
      } else if (part is WorkspaceSection && part.title == TicketLabels.files) {
        panes['Attachments'] = part.child;
      } else if (part is WorkspaceSection && part.title == 'Ticket details') {
        metadata.add(part);
      } else if (part is WorkspaceSection) {
        main.add(part);
      } else {
        header.add(part);
      }
    }
    final secondary = <Widget>[
      if (panes.isNotEmpty)
        WorkspaceTabs(
          panes: {
            for (final name in ['Activity', 'Attachments', 'AI Assistant'])
              if (panes.containsKey(name)) name: panes[name]!,
          },
        ),
    ];
    final layout = TicketWorkspaceLayout(
      header: header,
      main: main,
      metadata: metadata,
      insights: insights,
      secondary: secondary,
    );
    return context.read<AppServices>().isServer && auth.hasPermission('ai.use')
        ? TicketAssistantScope(ticketId: ticket.id, child: layout)
        : layout;
  }
}

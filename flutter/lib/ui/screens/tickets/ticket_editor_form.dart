import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/constants/auth_constants.dart';
import '../../../core/constants/ticket_constants.dart';
import '../../../core/models/ticket.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/ticket_detail_provider.dart';
import '../../../core/services/attachment_service.dart';
import '../../../core/services/password_service.dart';

class TicketEditorForm extends StatefulWidget {
  const TicketEditorForm({super.key, this.initial});
  final Ticket? initial;
  @override
  State<TicketEditorForm> createState() => _TicketEditorFormState();
}

class _TicketEditorFormState extends State<TicketEditorForm> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController(),
      _description = TextEditingController();
  TicketType _type = TicketType.internalIt;
  TicketPriority _priority = TicketPriority.medium;
  String? _category, _requester, _assignee, _team, _fileError;
  List<AttachmentInput> _files = [];
  bool _initialized = false;
  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final provider = context.read<TicketDetailProvider>();
    if (provider.working || !_form.currentState!.validate()) return;
    if (widget.initial case final ticket?) {
      final success = await provider.execute(
        (_) => provider.service.edit(
          ticket.id,
          ticket.version,
          title: _title.text,
          description: _description.text,
          categoryId: _category!,
          priority: _priority,
        ),
      );
      if (success && mounted) Navigator.pop(context);
    } else {
      final created = await provider.create(
        title: _title.text,
        description: _description.text,
        type: _type,
        categoryId: _category!,
        priority: _priority,
        requesterId: _requester,
        assigneeId: _assignee,
        teamId: _team,
        attachments: _files,
      );
      if (created != null && mounted) {
        if (provider.error != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Ticket created; attachment warning: ${provider.error}',
              ),
            ),
          );
        }
        Navigator.of(context).pop(created);
      }
    }
  }

  Future<void> _pick() async {
    try {
      final files = await context.read<TicketDetailProvider>().files.pick();
      if (mounted) {
        setState(() {
          _files = files;
          _fileError = null;
        });
      }
    } on AccountFailure catch (error) {
      if (mounted) setState(() => _fileError = error.message);
    } catch (_) {
      if (mounted) {
        setState(() => _fileError = 'The file picker could not open.');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<TicketDetailProvider>(),
        auth = context.watch<AuthProvider>(),
        options = provider.options;
    if (provider.loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (options == null) {
      return Column(
        children: [
          Text(provider.error ?? TicketLabels.failed),
          TextButton(
            onPressed: provider.load,
            child: const Text(TicketLabels.refresh),
          ),
        ],
      );
    }
    final editing = widget.initial != null,
        staff =
            auth.currentUser!.role == UserRole.administrator ||
            auth.currentUser!.role == UserRole.supportAgent;
    if (!_initialized) {
      final ticket = widget.initial;
      _type =
          ticket?.type ??
          (auth.currentUser!.role == UserRole.customer
              ? TicketType.customerSupport
              : TicketType.internalIt);
      _title.text = ticket?.title ?? '';
      _description.text = ticket?.description ?? '';
      _priority = ticket?.priority ?? TicketPriority.medium;
      _category =
          ticket?.categoryId ??
          options.categories
              .where((value) => value.active && value.supports(_type))
              .firstOrNull
              ?.id;
      _requester = auth.currentUser!.id;
      _initialized = true;
    }
    final categories = options.categories
        .where(
          (value) =>
              value.supports(_type) &&
              (value.active || value.id == widget.initial?.categoryId),
        )
        .toList();
    final assignees = options.staff
        .where(
          (value) =>
              _team == null ||
              value.role == 'administrator' ||
              (options.members[_team]?.contains(value.id) ?? false),
        )
        .toList();
    Widget text(
      TextEditingController controller,
      String label,
      int max, {
      int lines = 1,
    }) => Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: controller,
        enabled: !provider.working,
        maxLines: lines,
        maxLength: max,
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
        validator: (value) => value == null || value.trim().isEmpty
            ? '$label is required.'
            : null,
      ),
    );
    return Align(
      alignment: Alignment.topLeft,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                editing ? TicketLabels.edit : TicketLabels.newTicket,
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 20),
              if (!editing && staff) ...[
                DropdownButtonFormField<TicketType>(
                  key: ValueKey('type-${_type.code}'),
                  initialValue: _type,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: TicketLabels.type,
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final type in TicketType.values)
                      DropdownMenuItem(value: type, child: Text(type.label)),
                  ],
                  onChanged: provider.working
                      ? null
                      : (value) => setState(() {
                          _type = value!;
                          _category = options.categories
                              .where((c) => c.active && c.supports(_type))
                              .firstOrNull
                              ?.id;
                        }),
                ),
                const SizedBox(height: 16),
              ] else ...[
                Text(_type.label),
                const SizedBox(height: 16),
              ],
              if (!editing &&
                  staff &&
                  auth.hasPermission(Permissions.createOnBehalf)) ...[
                DropdownButtonFormField<String>(
                  key: ValueKey('requester-$_requester'),
                  initialValue: _requester,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: TicketLabels.requester,
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final person in options.people)
                      DropdownMenuItem(
                        value: person.id,
                        child: Text(
                          person.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: provider.working
                      ? null
                      : (value) => setState(() {
                          _requester = value;
                          final role = options.people
                              .firstWhere((p) => p.id == value)
                              .role;
                          if (role == 'customer') {
                            _type = TicketType.customerSupport;
                          } else if (role == 'employee')
                            _type = TicketType.internalIt;
                          _category = options.categories
                              .where((c) => c.active && c.supports(_type))
                              .firstOrNull
                              ?.id;
                        }),
                ),
                const SizedBox(height: 16),
              ],
              text(_title, TicketLabels.title, 200),
              text(_description, TicketLabels.description, 20000, lines: 5),
              DropdownButtonFormField<String>(
                key: ValueKey('category-$_category'),
                initialValue: _category,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: TicketLabels.category,
                  border: OutlineInputBorder(),
                ),
                validator: (value) =>
                    value == null ? 'Choose a category.' : null,
                items: [
                  for (final category in categories)
                    DropdownMenuItem(
                      value: category.id,
                      child: Text(
                        category.name,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: provider.working
                    ? null
                    : (value) => setState(() => _category = value),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<TicketPriority>(
                initialValue: _priority,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: TicketLabels.priority,
                  border: OutlineInputBorder(),
                ),
                items: [
                  for (final priority in TicketPriority.values)
                    DropdownMenuItem(
                      value: priority,
                      child: Text(priority.label),
                    ),
                ],
                onChanged: provider.working
                    ? null
                    : (value) => setState(() => _priority = value!),
              ),
              const SizedBox(height: 16),
              if (!editing &&
                  staff &&
                  auth.hasPermission(Permissions.assignTickets)) ...[
                DropdownButtonFormField<String>(
                  initialValue: _team,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: TicketLabels.team,
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('Default Routing'),
                    ),
                    for (final team in options.teams)
                      DropdownMenuItem(value: team.id, child: Text(team.name)),
                  ],
                  onChanged: provider.working
                      ? null
                      : (value) => setState(() {
                          _team = value;
                          _assignee = null;
                        }),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  key: ValueKey('assignee-$_team-$_assignee'),
                  initialValue: _assignee,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: TicketLabels.assignee,
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text(TicketLabels.unassigned),
                    ),
                    for (final person in assignees)
                      DropdownMenuItem(
                        value: person.id,
                        child: Text(
                          person.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: provider.working
                      ? null
                      : (value) => setState(() => _assignee = value),
                ),
                const SizedBox(height: 16),
              ],
              if (!editing) ...[
                OutlinedButton.icon(
                  onPressed: provider.working ? null : _pick,
                  icon: const Icon(Icons.attach_file),
                  label: const Text(TicketLabels.addFiles),
                ),
                const Text(TicketLabels.filePolicy),
                for (final file in _files) Text(file.name),
                if (_fileError != null)
                  Text(
                    _fileError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                const SizedBox(height: 16),
              ],
              if (provider.error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Text(
                    provider.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ),
              if (provider.conflict)
                TextButton(
                  onPressed: () {
                    Navigator.pop(context);
                  },
                  child: const Text('Close And Refresh The Ticket'),
                ),
              FilledButton(
                onPressed: provider.working ? null : _save,
                child: Text(
                  provider.working
                      ? 'Saving…'
                      : editing
                      ? TicketLabels.save
                      : TicketLabels.newTicket,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

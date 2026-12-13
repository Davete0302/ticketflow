import '../../widgets/admin_components.dart';
import '../../widgets/category_chip.dart';
import '../../widgets/workspace_components.dart';
import '../../../core/formatting/display_format.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/app_initializer.dart';
import '../../../core/constants/auth_constants.dart';
import '../../../core/models/ticket.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/report_provider.dart';
import '../../../core/services/administration_service.dart';
import '../../../core/services/password_service.dart';
import '../../../core/services/storage_policy.dart';

class AdministrationScreen extends StatefulWidget {
  const AdministrationScreen({super.key, required this.section});
  final String section;
  @override
  State<AdministrationScreen> createState() => _AdministrationScreenState();
}

class _AdministrationScreenState extends State<AdministrationScreen> {
  bool _busy = false;
  String? _result;
  String _search = '';
  String? _status, _typeFilter;
  int _page = 0;
  Future<void> _edit({
    TicketCategory? category,
    ManagedTeam? team,
    bool membersOnly = false,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (_) => ChangeNotifierProvider.value(
        value: context.read<AdministrationProvider>(),
        child: _EditAdministration(
          category: category,
          team: team,
          isTeam: widget.section == '/teams',
          membersOnly: membersOnly,
        ),
      ),
    );
    // Membership changes are reconciled through the existing access events.
    // Do not replace the authenticated navigator after closing this editor.
  }

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> _operate(Future<String> Function(AppServices) action) async {
    if (_busy) return;
    final services = context.read<AppServices>();
    setState(() {
      _busy = true;
      _result = null;
    });
    try {
      final message = await action(services);
      if (mounted) setState(() => _result = message);
    } on AccountFailure catch (error) {
      if (mounted) setState(() => _result = error.message);
    } catch (_) {
      if (mounted)
        setState(
          () => _result =
              'Operation failed. The selected package may be invalid, inaccessible or incompatible.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _backup({bool export = false}) => _operate((services) async {
    final parent = export
        ? await FilePicker.platform.getDirectoryPath(
            dialogTitle: 'Choose a private backup destination',
          )
        : null;
    if (export && parent == null) return 'Backup cancelled.';
    final output = await services.backups.create(parent: parent);
    return 'Backup complete. Keep the entire package private and copy it intact.\n$output';
  });
  Future<void> _restore() => _operate((services) async {
    if (services.onWorkspaceRestored == null)
      throw const AccountFailure(
        'Restore is unavailable in this application session.',
      );
    final source = await FilePicker.platform.getDirectoryPath(
      dialogTitle: 'Select the complete .ticketflow package folder',
    );
    if (source == null) return 'Restore cancelled.';
    await services.backups.validatePackage(source);
    if (!mounted) return '';
    if (!await _confirm(
      'Replace the current workspace?',
      'This replaces all accounts, tickets and attachments with the selected backup. A pre-restore backup and the previous workspace are retained. You will sign in again using an account from the backup. Device preferences are retained.',
    ))
      return 'Restore cancelled.';
    await services.backups.restore(source, confirmed: true);
    await services.onWorkspaceRestored!();
    return 'Workspace restored. Sign in again.';
  });
  Future<void> _cleanup() => _operate((services) async {
    if (!await _confirm(
      'Recover attachment storage?',
      'Old abandoned uploads and unreferenced managed files will be cleaned up after the configured age. Missing ready files will be marked failed. Valid referenced ready attachments are preserved.',
    ))
      return 'Cleanup cancelled.';
    final result = await services.maintenance.run();
    return 'Maintenance complete: ${result.failed} abandoned records failed, ${result.deleted} files removed, ${result.readyMissing} ready files missing.';
  });
  @override
  Widget build(BuildContext context) {
    if (widget.section == '/maintenance' &&
        context.read<AppServices>().isServer)
      return const Text(
        'Local backup, restore and attachment maintenance are unavailable in server mode. Manage server backups on the server.',
      );
    final provider = context.watch<AdministrationProvider>(),
        data = provider.data;
    final teams = widget.section == '/teams',
        maintenance = widget.section == '/maintenance';
    final canManageUsers = context.watch<AuthProvider>().hasPermission(
      Permissions.manageUsers,
    );
    final disabled = _busy || provider.working;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WorkspaceHeader(
          title: maintenance
              ? 'Workspace Maintenance'
              : teams
              ? 'Teams'
              : 'Categories',
          actions: [
            OutlinedButton.icon(
              onPressed: disabled ? null : provider.load,
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
            if (!maintenance)
              FilledButton.icon(
                onPressed:
                    disabled || data == null || (teams && !canManageUsers)
                    ? null
                    : () => _edit(),
                icon: const Icon(Icons.add),
                label: Text(teams ? 'Create Team' : 'Create Category'),
              ),
          ],
        ),
        const SizedBox(height: 16),
        if (disabled) const LinearProgressIndicator(),
        if (provider.error != null)
          Text(
            provider.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (_result != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: SelectableText(_result!),
          ),
        if (data != null && maintenance) ...[
          const Text(
            'Manual backups contain accounts and private attachments. Protect the entire package as sensitive data. No automatic retention deletes backups.',
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton.icon(
                onPressed: disabled ? null : () => _backup(),
                icon: const Icon(Icons.backup),
                label: const Text('Create Private Backup'),
              ),
              OutlinedButton(
                onPressed: disabled ? null : () => _backup(export: true),
                child: const Text('Create Backup In Selected Folder'),
              ),
              OutlinedButton(
                onPressed: disabled ? null : _restore,
                child: const Text('Validate And Restore Package'),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Attachment storage',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(
                    'Quota: ${data.policy.quotaBytes ~/ (1024 * 1024)} MiB · Cleanup age: ${data.policy.cleanupHours} hours',
                  ),
                  const Text(
                    'Cleanup never expires valid ticket attachments. Uploads, backups, restore and cleanup cannot overlap. Malware scanning is unavailable in standalone local mode.',
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 12,
                    runSpacing: 12,
                    children: [
                      OutlinedButton(
                        onPressed: disabled
                            ? null
                            : () => showDialog<void>(
                                context: context,
                                builder: (_) => ChangeNotifierProvider.value(
                                  value: provider,
                                  child: _PolicyDialog(policy: data.policy),
                                ),
                              ),
                        child: const Text('Configure Storage Policy'),
                      ),
                      FilledButton(
                        onPressed: disabled ? null : _cleanup,
                        child: const Text('Recover And Clean Up Attachments'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
        if (data != null && !maintenance)
          Builder(
            builder: (context) {
              final teamRows = data.teams
                  .where(
                    (item) =>
                        item.name.toLowerCase().contains(_search) &&
                        (_status == null ||
                            item.active == (_status == 'active')),
                  )
                  .toList();
              final categoryRows = data.categories
                  .where(
                    (item) =>
                        item.name.toLowerCase().contains(_search) &&
                        (_status == null ||
                            item.active == (_status == 'active')) &&
                        (_typeFilter == null || item.type == _typeFilter),
                  )
                  .toList();
              final total = teams ? teamRows.length : categoryRows.length,
                  size = teams ? 12 : 25,
                  last = total == 0 ? 0 : (total - 1) ~/ size,
                  page = _page > last ? last : _page;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: LayoutBuilder(
                        builder: (context, bounds) => Wrap(
                          spacing: 12,
                          runSpacing: 16,
                          children: [
                            SizedBox(
                              width: bounds.maxWidth >= 750
                                  ? bounds.maxWidth - (teams ? 200 : 400)
                                  : bounds.maxWidth,
                              child: TextField(
                                decoration: InputDecoration(
                                  labelText: teams
                                      ? 'Search Teams'
                                      : 'Search Categories',
                                  prefixIcon: const Icon(Icons.search),
                                ),
                                onChanged: (value) => setState(() {
                                  _search = value.trim().toLowerCase();
                                  _page = 0;
                                }),
                              ),
                            ),
                            SizedBox(
                              width: 188,
                              child: DropdownButtonFormField<String>(
                                initialValue: _status,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Status',
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: null,
                                    child: Text('All Statuses'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'active',
                                    child: Text('Active'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'inactive',
                                    child: Text('Inactive'),
                                  ),
                                ],
                                onChanged: (value) => setState(() {
                                  _status = value;
                                  _page = 0;
                                }),
                              ),
                            ),
                            if (!teams)
                              SizedBox(
                                width: 188,
                                child: DropdownButtonFormField<String>(
                                  initialValue: _typeFilter,
                                  isExpanded: true,
                                  decoration: const InputDecoration(
                                    labelText: 'Ticket Type',
                                  ),
                                  items: const [
                                    DropdownMenuItem(
                                      value: null,
                                      child: Text('All Types'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'internal_it',
                                      child: Text('Internal IT'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'customer_support',
                                      child: Text('Customer Support'),
                                    ),
                                    DropdownMenuItem(
                                      value: 'both',
                                      child: Text('Both Types'),
                                    ),
                                  ],
                                  onChanged: (value) => setState(() {
                                    _typeFilter = value;
                                    _page = 0;
                                  }),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (teams) ...[
                    if (!canManageUsers)
                      const Text(
                        'User-management permission is also required to change teams and membership.',
                      ),
                    LayoutBuilder(
                      builder: (context, bounds) {
                        final count = bounds.maxWidth >= 1100
                                ? 3
                                : bounds.maxWidth >= 700
                                ? 2
                                : 1,
                            width =
                                (bounds.maxWidth - (count - 1) * 16) / count;
                        return Wrap(
                          spacing: 16,
                          runSpacing: 16,
                          children: [
                            for (final team
                                in teamRows.skip(page * size).take(size))
                              SizedBox(
                                width: width,
                                child: Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        Row(
                                          children: [
                                            const Icon(Icons.groups_outlined),
                                            const SizedBox(width: 12),
                                            Expanded(
                                              child: Text(
                                                team.name,
                                                style: Theme.of(
                                                  context,
                                                ).textTheme.titleMedium,
                                              ),
                                            ),
                                            WorkspaceStatus(
                                              team.active
                                                  ? 'active'
                                                  : 'inactive',
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          '${team.members.length} members',
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleSmall,
                                        ),
                                        const SizedBox(height: 8),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: [
                                            for (final id in team.members.take(
                                              3,
                                            ))
                                              Chip(
                                                label: Text(
                                                  data.staff
                                                          .where(
                                                            (staff) =>
                                                                staff.id == id,
                                                          )
                                                          .firstOrNull
                                                          ?.name ??
                                                      'Inactive/former staff',
                                                ),
                                                visualDensity:
                                                    VisualDensity.compact,
                                              ),
                                            if (team.members.length > 3)
                                              Text(
                                                '+${team.members.length - 3} more',
                                              ),
                                            if (team.members.isEmpty)
                                              const Text(
                                                'No members assigned.',
                                              ),
                                          ],
                                        ),
                                        const SizedBox(height: 12),
                                        Wrap(
                                          alignment: WrapAlignment.end,
                                          spacing: 12,
                                          runSpacing: 12,
                                          children: [
                                            OutlinedButton(
                                              onPressed:
                                                  disabled || !canManageUsers
                                                  ? null
                                                  : () => _edit(
                                                      team: team,
                                                      membersOnly: true,
                                                    ),
                                              child: const Text(
                                                'Manage Members',
                                              ),
                                            ),
                                            TextButton(
                                              onPressed:
                                                  disabled || !canManageUsers
                                                  ? null
                                                  : () => _edit(team: team),
                                              child: const Text('Edit Team'),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ] else
                    LayoutBuilder(
                      builder: (context, bounds) {
                        final rows = categoryRows.skip(page * size).take(size);
                        if (bounds.maxWidth < 750)
                          return Column(
                            children: [
                              for (final category in rows)
                                Card(
                                  child: Padding(
                                    padding: const EdgeInsets.all(16),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.stretch,
                                      children: [
                                        CategoryChip(category.name),
                                        const SizedBox(height: 12),
                                        Wrap(
                                          spacing: 8,
                                          runSpacing: 8,
                                          children: [
                                            WorkspaceStatus(category.type),
                                            WorkspaceStatus(
                                              category.active
                                                  ? 'active'
                                                  : 'inactive',
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 12),
                                        Text(
                                          'Default Team: ${data.teams.where((team) => team.id == category.defaultTeamId).firstOrNull?.name ?? 'None'}',
                                        ),
                                        Align(
                                          alignment: Alignment.centerRight,
                                          child: TextButton(
                                            onPressed: disabled
                                                ? null
                                                : () =>
                                                      _edit(category: category),
                                            child: const Text('Edit Category'),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                            ],
                          );
                        return AdminTableSurface(
                          child: DataTable(
                            columns: const [
                              DataColumn(label: Text('Category')),
                              DataColumn(label: Text('Ticket Type')),
                              DataColumn(label: Text('Status')),
                              DataColumn(label: Text('Default Team')),
                              DataColumn(label: Text('Actions')),
                            ],
                            rows: [
                              for (final category in rows)
                                DataRow(
                                  cells: [
                                    DataCell(CategoryChip(category.name)),
                                    DataCell(WorkspaceStatus(category.type)),
                                    DataCell(
                                      WorkspaceStatus(
                                        category.active ? 'active' : 'inactive',
                                      ),
                                    ),
                                    DataCell(
                                      Text(
                                        data.teams
                                                .where(
                                                  (team) =>
                                                      team.id ==
                                                      category.defaultTeamId,
                                                )
                                                .firstOrNull
                                                ?.name ??
                                            'No default team',
                                      ),
                                    ),
                                    DataCell(
                                      TextButton(
                                        onPressed: disabled
                                            ? null
                                            : () => _edit(category: category),
                                        child: const Text('Edit Category'),
                                      ),
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        );
                      },
                    ),
                  if (total == 0)
                    const Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No matching records. Clear filters or create the first item.',
                      ),
                    ),
                  AdminPager(
                    total: total,
                    page: page,
                    size: size,
                    onPage: (value) => setState(() => _page = value),
                  ),
                ],
              );
            },
          ),
      ],
    );
  }
}

class _EditAdministration extends StatefulWidget {
  const _EditAdministration({
    this.category,
    this.team,
    required this.isTeam,
    this.membersOnly = false,
  });
  final TicketCategory? category;
  final ManagedTeam? team;
  final bool isTeam, membersOnly;
  @override
  State<_EditAdministration> createState() => _EditAdministrationState();
}

class _EditAdministrationState extends State<_EditAdministration> {
  late final TextEditingController _name;
  late String _type;
  String? _defaultTeam;
  late bool _active;
  late Set<String> _members;
  String _memberSearch = '';
  @override
  void initState() {
    super.initState();
    _name = TextEditingController(
      text: widget.isTeam ? widget.team?.name : widget.category?.name,
    );
    _type = widget.category?.type ?? 'both';
    _defaultTeam = widget.category?.defaultTeamId;
    _active = widget.team?.active ?? widget.category?.active ?? true;
    _members = {...?widget.team?.members};
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final provider = context.read<AdministrationProvider>();
    final success = await provider.execute(
      () => widget.isTeam
          ? provider.service.team(
              id: widget.team?.id,
              name: _name.text,
              active: _active,
              members: _members,
            )
          : provider.service.category(
              id: widget.category?.id,
              name: _name.text,
              type: _type,
              active: _active,
              defaultTeam: _defaultTeam,
            ),
    );
    if (success && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AdministrationProvider>(),
        data = provider.data!;
    return PopScope(
      canPop: !provider.working,
      child: AlertDialog(
        title: Text(
          widget.membersOnly
              ? 'Manage Members'
              : widget.isTeam
              ? 'Team'
              : 'Category',
        ),
        content: SizedBox(
          width: 480,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!widget.membersOnly) ...[
                  TextField(
                    controller: _name,
                    maxLength: 80,
                    enabled: !provider.working,
                    decoration: const InputDecoration(labelText: 'Name'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Active'),
                    value: _active,
                    onChanged: provider.working
                        ? null
                        : (value) => setState(() => _active = value),
                  ),
                ],
                if (!widget.isTeam) ...[
                  DropdownButtonFormField<String>(
                    initialValue: _type,
                    decoration: const InputDecoration(
                      labelText: 'Applicable Ticket Type',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'both',
                        child: Text('Both Types'),
                      ),
                      DropdownMenuItem(
                        value: 'internal_it',
                        child: Text('Internal IT'),
                      ),
                      DropdownMenuItem(
                        value: 'customer_support',
                        child: Text('Customer Support'),
                      ),
                    ],
                    onChanged: provider.working
                        ? null
                        : (value) => setState(() => _type = value!),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: _defaultTeam,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Default Team',
                    ),
                    items: [
                      const DropdownMenuItem(value: null, child: Text('None')),
                      for (final team in data.teams.where(
                        (team) => team.active || team.id == _defaultTeam,
                      ))
                        DropdownMenuItem(
                          value: team.id,
                          child: Text(
                            '${team.name}${team.active ? '' : ' (inactive)'}',
                          ),
                        ),
                    ],
                    onChanged: provider.working
                        ? null
                        : (value) => setState(() => _defaultTeam = value),
                  ),
                ] else ...[
                  TextField(
                    decoration: const InputDecoration(
                      labelText: 'Search Members',
                      prefixIcon: Icon(Icons.search),
                    ),
                    onChanged: (value) =>
                        setState(() => _memberSearch = value.toLowerCase()),
                  ),
                  const SizedBox(height: 12),
                  Text('${_members.length} members selected'),
                  for (final person in data.staff.where(
                    (person) =>
                        person.name.toLowerCase().contains(_memberSearch) &&
                        (person.role == 'support_agent' ||
                            _members.contains(person.id)),
                  ))
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(person.name),
                      subtitle: Text(Display.label(person.role)),
                      value: _members.contains(person.id),
                      onChanged: provider.working
                          ? null
                          : (value) => setState(() {
                              if (value!) {
                                _members.add(person.id);
                              } else {
                                _members.remove(person.id);
                              }
                            }),
                    ),
                  for (final id
                      in _members
                          .where(
                            (id) => !data.staff.any((staff) => staff.id == id),
                          )
                          .toList())
                    CheckboxListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Inactive Or Former Staff Member'),
                      subtitle: const Text(
                        'Preserved membership; uncheck to remove',
                      ),
                      value: true,
                      onChanged: provider.working
                          ? null
                          : (_) => setState(() => _members.remove(id)),
                    ),
                ],
                if (provider.error != null)
                  Text(
                    provider.error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: provider.working ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: provider.working ? null : _save,
            child: Text(provider.working ? 'Saving…' : 'Save'),
          ),
        ],
      ),
    );
  }
}

class _PolicyDialog extends StatefulWidget {
  const _PolicyDialog({required this.policy});
  final StoragePolicy policy;
  @override
  State<_PolicyDialog> createState() => _PolicyDialogState();
}

class _PolicyDialogState extends State<_PolicyDialog> {
  late final _quota = TextEditingController(
    text: '${widget.policy.quotaBytes ~/ (1024 * 1024)}',
  );
  late final _age = TextEditingController(
    text: '${widget.policy.cleanupHours}',
  );
  @override
  void dispose() {
    _quota.dispose();
    _age.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<AdministrationProvider>();
    return PopScope(
      canPop: !provider.working,
      child: AlertDialog(
        title: const Text('Attachment Storage Policy'),
        content: SizedBox(
          width: 400,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: _quota,
                enabled: !provider.working,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Quota (10–10240 MiB)',
                ),
              ),
              TextField(
                controller: _age,
                enabled: !provider.working,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Cleanup age (24–8760 hours)',
                ),
              ),
              if (provider.error != null) Text(provider.error!),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: provider.working ? null : () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: provider.working
                ? null
                : () async {
                    final success = await provider.execute(
                      () => provider.service.policy(
                        StoragePolicy(
                          quotaBytes:
                              (int.tryParse(_quota.text) ?? 0) * 1024 * 1024,
                          cleanupHours: int.tryParse(_age.text) ?? 0,
                        ),
                      ),
                    );
                    if (success && context.mounted) Navigator.pop(context);
                  },
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }
}

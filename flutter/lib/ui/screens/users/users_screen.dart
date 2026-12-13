import '../../widgets/admin_components.dart';
import '../../widgets/workspace_components.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/app_initializer.dart';
import '../../../core/constants/auth_constants.dart';
import '../../../core/constants/auth_labels.dart';
import '../../../core/models/user.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/providers/users_provider.dart';
import '../../widgets/password_field.dart';

class UsersScreen extends StatefulWidget {
  const UsersScreen({super.key});
  @override
  State<UsersScreen> createState() => _UsersScreenState();
}

class _UsersScreenState extends State<UsersScreen> {
  final _search = TextEditingController();
  Timer? _debounce;
  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _edit([User? user]) async {
    final provider = context.read<UsersProvider>();
    await showDialog<void>(
      context: context,
      builder: (_) => UserEditor(provider: provider, user: user),
    );
    if (!mounted) return;
    if (user?.id == context.read<AuthProvider>().currentUser?.id)
      await context.read<AuthProvider>().refreshCurrentUser();
    if (mounted) await provider.load(_search.text);
  }

  Future<void> _reset(User user) async {
    await showDialog<void>(
      context: context,
      builder: (_) => UserEditor(
        provider: context.read<UsersProvider>(),
        user: user,
        reset: true,
      ),
    );
    if (mounted) await context.read<UsersProvider>().load(_search.text);
  }

  Widget _actions(User user) => PopupMenuButton<String>(
    tooltip: 'Account Actions',
    onSelected: (value) {
      if (value == 'edit') {
        _edit(user);
      } else {
        _reset(user);
      }
    },
    itemBuilder: (_) => [
      const PopupMenuItem(value: 'edit', child: Text(AuthLabels.editUser)),
      if (user.id != context.read<AuthProvider>().currentUser!.id)
        const PopupMenuItem(value: 'reset', child: Text(AuthLabels.reset)),
    ],
  );
  UserRole? _role;
  String? _status;
  int _page = 0;
  @override
  Widget build(BuildContext context) {
    final provider = context.watch<UsersProvider>();
    final rows = provider.users
        .where(
          (user) =>
              (_role == null || user.role == _role) &&
              (_status == null ||
                  (_status == 'active'
                      ? user.active
                      : _status == 'inactive'
                      ? !user.active
                      : user.mustChangePassword)),
        )
        .toList();
    final last = rows.isEmpty ? 0 : (rows.length - 1) ~/ 25,
        page = _page > last ? last : _page,
        visible = rows.skip(page * 25).take(25).toList();
    Widget teams(User user) => Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        if (user.teamNames.isEmpty)
          const Text('No team membership')
        else
          ...user.teamNames
              .take(2)
              .map(
                (name) => Chip(
                  label: Text(name),
                  visualDensity: VisualDensity.compact,
                ),
              ),
        if (user.teamNames.length > 2)
          Tooltip(
            message: user.teamNames.join(', '),
            child: Text('+${user.teamNames.length - 2} more'),
          ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WorkspaceHeader(
          title: 'Users',
          actions: [
            OutlinedButton.icon(
              onPressed: provider.loading
                  ? null
                  : () => provider.load(_search.text),
              icon: const Icon(Icons.refresh),
              label: const Text('Refresh'),
            ),
            FilledButton.icon(
              onPressed: provider.loading ? null : () => _edit(),
              icon: const Icon(Icons.person_add_outlined),
              label: const Text('Create User'),
            ),
          ],
        ),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: LayoutBuilder(
              builder: (context, bounds) => Wrap(
                spacing: 12,
                runSpacing: 16,
                children: [
                  SizedBox(
                    width: bounds.maxWidth >= 700
                        ? bounds.maxWidth - 400
                        : bounds.maxWidth,
                    child: TextField(
                      controller: _search,
                      decoration: const InputDecoration(
                        labelText: 'Search Users',
                        hintText: 'Name, username or email',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged: (value) {
                        _debounce?.cancel();
                        _page = 0;
                        _debounce = Timer(
                          const Duration(milliseconds: 300),
                          () => provider.load(value),
                        );
                      },
                    ),
                  ),
                  SizedBox(
                    width: 188,
                    child: DropdownButtonFormField<UserRole>(
                      initialValue: _role,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Role'),
                      items: [
                        const DropdownMenuItem(
                          value: null,
                          child: Text('All Roles'),
                        ),
                        for (final role in UserRole.values)
                          DropdownMenuItem(
                            value: role,
                            child: Text(role.label),
                          ),
                      ],
                      onChanged: (value) => setState(() {
                        _role = value;
                        _page = 0;
                      }),
                    ),
                  ),
                  SizedBox(
                    width: 188,
                    child: DropdownButtonFormField<String>(
                      initialValue: _status,
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Status'),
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
                        DropdownMenuItem(
                          value: 'password',
                          child: Text('Password Change Required'),
                        ),
                      ],
                      onChanged: (value) => setState(() {
                        _status = value;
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
        if (provider.loading) const LinearProgressIndicator(),
        if (provider.error != null)
          Text(
            provider.error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        if (rows.isEmpty && !provider.loading)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'No matching users. Try another search or clear filters.',
            ),
          ),
        LayoutBuilder(
          builder: (context, bounds) {
            if (bounds.maxWidth >= 850)
              return AdminTableSurface(
                child: DataTable(
                  dataRowMinHeight: 76,
                  dataRowMaxHeight: 104,
                  columns: const [
                    DataColumn(label: Text('Account')),
                    DataColumn(label: Text('Role')),
                    DataColumn(label: Text('Status')),
                    DataColumn(label: Text('Team Memberships')),
                    DataColumn(label: Text('Actions')),
                  ],
                  rows: [
                    for (final user in visible)
                      DataRow(
                        cells: [
                          DataCell(
                            SizedBox(
                              width: 240,
                              child: Row(
                                children: [
                                  CircleAvatar(
                                    radius: 17,
                                    child: Text(
                                      user.name.isEmpty
                                          ? '?'
                                          : user.name
                                                .substring(0, 1)
                                                .toUpperCase(),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          user.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.titleSmall,
                                        ),
                                        Text(
                                          user.username,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall,
                                        ),
                                        if (user.email != null)
                                          Text(
                                            user.email!,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: Theme.of(
                                              context,
                                            ).textTheme.bodySmall,
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          DataCell(WorkspaceStatus(user.role.code)),
                          DataCell(
                            Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                WorkspaceStatus(
                                  user.active ? 'active' : 'inactive',
                                ),
                                if (user.mustChangePassword)
                                  const Text(
                                    'Password change required',
                                    style: TextStyle(fontSize: 11),
                                  ),
                              ],
                            ),
                          ),
                          DataCell(SizedBox(width: 220, child: teams(user))),
                          DataCell(_actions(user)),
                        ],
                      ),
                  ],
                ),
              );
            return Column(
              children: [
                for (final user in visible)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              CircleAvatar(
                                child: Text(
                                  user.name.isEmpty
                                      ? '?'
                                      : user.name.substring(0, 1).toUpperCase(),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      user.name,
                                      style: Theme.of(
                                        context,
                                      ).textTheme.titleMedium,
                                    ),
                                    Text(user.username),
                                    if (user.email != null) Text(user.email!),
                                  ],
                                ),
                              ),
                              _actions(user),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              WorkspaceStatus(user.role.code),
                              WorkspaceStatus(
                                user.active ? 'active' : 'inactive',
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          teams(user),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
        AdminPager(
          total: rows.length,
          page: page,
          onPage: (value) => setState(() => _page = value),
        ),
      ],
    );
  }
}

class UserEditor extends StatefulWidget {
  const UserEditor({
    super.key,
    required this.provider,
    this.user,
    this.reset = false,
  });
  final UsersProvider provider;
  final User? user;
  final bool reset;
  @override
  State<UserEditor> createState() => _UserEditorState();
}

class _UserEditorState extends State<UserEditor> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController(),
      _login = TextEditingController(),
      _email = TextEditingController(),
      _password = TextEditingController(),
      _confirm = TextEditingController();
  UserRole _role = UserRole.employee;
  bool _active = true, _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    final user = widget.user;
    if (user != null) {
      _name.text = user.name;
      _login.text = user.username;
      _email.text = user.email ?? '';
      _role = user.role;
      _active = user.active;
    }
  }

  @override
  void dispose() {
    for (final controller in [_name, _login, _email, _password, _confirm]) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving || !_form.currentState!.validate()) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    final service = context.read<AppServices>().auth;
    final success = await widget.provider.execute(() async {
      if (widget.reset) {
        await service.resetPassword(widget.user!.id, _password.text);
      } else if (widget.user == null) {
        await service.createUser(
          fullName: _name.text,
          login: _login.text,
          mail: _email.text,
          role: _role,
          password: _password.text,
          active: _active,
        );
      } else {
        await service.updateUser(
          widget.user!.id,
          fullName: _name.text,
          login: _login.text,
          mail: _email.text,
          role: _role,
          active: _active,
        );
      }
    });
    if (!mounted) return;
    _password.clear();
    _confirm.clear();
    if (success) {
      Navigator.pop(context);
    } else {
      setState(() {
        _saving = false;
        _error = widget.provider.error;
      });
    }
  }

  Widget _text(
    TextEditingController controller,
    String label, {
    bool required = true,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: TextFormField(
      controller: controller,
      enabled: !_saving,
      decoration: InputDecoration(
        labelText: label,
        border: const OutlineInputBorder(),
      ),
      textInputAction: TextInputAction.next,
      validator: (value) => required && (value == null || value.trim().isEmpty)
          ? AuthLabels.required
          : null,
    ),
  );
  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_saving,
    child: AlertDialog(
      title: Text(
        widget.reset
            ? AuthLabels.reset
            : widget.user == null
            ? AuthLabels.createUser
            : AuthLabels.editUser,
      ),
      content: SizedBox(
        width: 440,
        child: SingleChildScrollView(
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (!widget.reset) ...[
                  _text(_name, AuthLabels.name),
                  _text(_login, AuthLabels.username),
                  _text(_email, AuthLabels.email, required: false),
                  DropdownButtonFormField<UserRole>(
                    isExpanded: true,
                    initialValue: _role,
                    decoration: const InputDecoration(
                      labelText: AuthLabels.role,
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final role in UserRole.values)
                        DropdownMenuItem(value: role, child: Text(role.label)),
                    ],
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _role = value!),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(AuthLabels.active),
                    value: _active,
                    onChanged: _saving
                        ? null
                        : (value) => setState(() => _active = value),
                  ),
                ],
                if (widget.reset || widget.user == null) ...[
                  const Text(AuthLabels.resetHelp),
                  const SizedBox(height: 16),
                  PasswordField(
                    controller: _password,
                    label: AuthLabels.temporaryPassword,
                    enabled: !_saving,
                    newPassword: true,
                  ),
                  const SizedBox(height: 16),
                  PasswordField(
                    controller: _confirm,
                    label: AuthLabels.confirmPassword,
                    confirm: () => _password.text,
                    onSubmit: _save,
                    enabled: !_saving,
                  ),
                  const SizedBox(height: 12),
                  const Text(AuthLabels.policy),
                ],
                if (_error != null) ...[
                  const SizedBox(height: 12),
                  Text(
                    _error!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _saving ? null : () => Navigator.pop(context),
          child: const Text(AuthLabels.cancel),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(
            _saving
                ? 'Saving…'
                : widget.reset
                ? AuthLabels.reset
                : AuthLabels.save,
          ),
        ),
      ],
    ),
  );
}

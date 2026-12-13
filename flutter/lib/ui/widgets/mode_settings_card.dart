import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_initializer.dart';
import '../../core/constants/auth_constants.dart';
import '../../core/network/connection_settings.dart';
import '../../core/providers/auth_provider.dart';
import '../../core/services/password_service.dart';

class ModeSettingsCard extends StatefulWidget {
  const ModeSettingsCard({super.key});
  @override
  State<ModeSettingsCard> createState() => _ModeSettingsCardState();
}

class _ModeSettingsCardState extends State<ModeSettingsCard> {
  late WorkspaceMode _mode;
  late final TextEditingController _url;
  bool _saving = false;
  String? _error;
  @override
  void initState() {
    super.initState();
    final connection = context.read<AppServices>().connection;
    _mode = connection.mode;
    _url = TextEditingController(text: connection.serverUrl);
  }

  @override
  void dispose() {
    _url.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final services = context.read<AppServices>();
    if (services.onConnectionChanged == null) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final url = _mode == WorkspaceMode.server
          ? ConnectionSettings.validateUrl(_url.text).toString()
          : _url.text.trim();
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Switch workspace mode?'),
          content: const Text(
            'Unsaved changes will be discarded and you will sign in again. Local and server data remain separate. No data is copied, synchronized or deleted. Server mode requires a reachable compatible API.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Switch Mode'),
            ),
          ],
        ),
      );
      if (confirmed == true)
        await services.onConnectionChanged!(
          ConnectionSettings(mode: _mode, serverUrl: url),
        );
    } on AccountFailure catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } catch (_) {
      if (mounted)
        setState(
          () => _error =
              'Could not switch modes. Check server access and secure storage.',
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>(),
        services = context.read<AppServices>();
    final allowed =
        auth.currentUser == null ||
        auth.currentUser?.role == UserRole.administrator;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              services.isServer
                  ? 'Server mode · ${services.connection.serverUrl}'
                  : 'Local mode · SQLite',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (allowed) ...[
              const SizedBox(height: 12),
              DropdownButtonFormField<WorkspaceMode>(
                initialValue: _mode,
                decoration: const InputDecoration(labelText: 'Workspace Mode'),
                items: const [
                  DropdownMenuItem(
                    value: WorkspaceMode.local,
                    child: Text('Local (default)'),
                  ),
                  DropdownMenuItem(
                    value: WorkspaceMode.server,
                    child: Text('Server'),
                  ),
                ],
                onChanged: _saving
                    ? null
                    : (value) => setState(() => _mode = value!),
              ),
              if (_mode == WorkspaceMode.server)
                TextField(
                  controller: _url,
                  enabled: !_saving,
                  decoration: const InputDecoration(
                    labelText: 'Server Origin',
                    hintText: 'https://helpdesk.example.com',
                  ),
                ),
              const SizedBox(height: 12),
              OutlinedButton(
                onPressed:
                    _saving ||
                        auth.loading ||
                        services.onConnectionChanged == null
                    ? null
                    : _save,
                child: Text(_saving ? 'Checking connection…' : 'Apply mode'),
              ),
              if (_error != null)
                Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

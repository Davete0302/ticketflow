import '../../widgets/mode_settings_card.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/app_initializer.dart';
import '../../../core/constants/app_labels.dart';
import '../../../core/constants/database_constants.dart';
import '../../../core/logging/app_logger.dart';
import '../../../core/providers/settings_provider.dart';
import '../../../core/constants/auth_constants.dart';
import '../../../core/providers/auth_provider.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsProvider>();
    final paths = context.read<AppServices>().paths;
    final auth = context.watch<AuthProvider>();
    final server = context.read<AppServices>().isServer;
    Widget link(String route, String label, IconData icon) => ListTile(
      leading: Icon(icon),
      title: Text(label),
      trailing: const Icon(Icons.chevron_right),
      onTap: () => Navigator.of(context).pushNamed(route),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const ModeSettingsCard(),
        const SizedBox(height: 16),
        Text(
          server
              ? 'TicketFlow · Server workspace'
              : 'TicketFlow · Standalone local workspace',
          style: const TextStyle(fontSize: 20),
        ),
        const SizedBox(height: 16),
        if (!server &&
            auth.currentUser?.role == UserRole.administrator &&
            auth.hasPermission(Permissions.manageSettings))
          Card(
            child: link(
              '/maintenance',
              'Backup, restore and attachment maintenance',
              Icons.backup_outlined,
            ),
          ),
        const SizedBox(height: 24),
        Text(
          AppLabels.preferences,
          style: Theme.of(context).textTheme.headlineLarge,
        ),
        const SizedBox(height: 24),
        Card(
          child: SwitchListTile.adaptive(
            title: const Text(AppLabels.reduceMotion),
            subtitle: const Text(AppLabels.reduceMotionDetail),
            value: settings.reduceMotion,
            onChanged: settings.saving
                ? null
                : (value) {
                    AppLogger.log(
                      LogCategory.ui,
                      'Reduce motion preference changed',
                    );
                    settings.setReduceMotion(value);
                  },
          ),
        ),
        if (settings.error != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Text(
              settings.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLabels.storage,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                const Text(AppLabels.storageDetail),
                const SizedBox(height: 20),
                const Text(AppLabels.database),
                const SizedBox(height: 4),
                SelectableText(
                  server ? 'MySQL through Laravel only' : paths.databaseFile,
                ),
                const SizedBox(height: 12),
                Text(
                  server
                      ? 'Local SQLite storage is preserved and unused for server requests.'
                      : 'SQLite · schema ${DatabaseConstants.schemaVersion}',
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  AppLabels.mode,
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                Text(server ? 'Server mode' : AppLabels.standalone),
                const SizedBox(height: 8),
                const Text(
                  'Local and server datasets remain separate. No automatic synchronization.',
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

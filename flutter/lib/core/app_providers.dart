import 'package:flutter/widgets.dart';
import 'package:provider/provider.dart';
import 'app_initializer.dart';
import 'providers/settings_provider.dart';
import 'providers/auth_provider.dart';
import 'providers/server_notifications_provider.dart';

class AppProviders extends StatelessWidget {
  const AppProviders({super.key, required this.services, required this.child});
  final AppServices services;
  final Widget child;
  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      Provider<AppServices>.value(value: services),
      ChangeNotifierProvider(
        create: (_) => AuthProvider(services.auth)..initialize(),
      ),
      if (services.api != null)
        ChangeNotifierProvider(
          create: (context) => ServerNotificationsProvider(
            services.api!,
            context.read<AuthProvider>(),
          ),
        ),
      ChangeNotifierProvider(
        create: (_) =>
            SettingsProvider(services.settingsService, services.settings),
      ),
    ],
    child: child,
  );
}

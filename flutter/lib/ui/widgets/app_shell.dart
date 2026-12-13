import 'section_navigation.dart';
import 'workspace_components.dart';
import '../../core/app_initializer.dart';
import '../screens/notifications/server_notifications_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/constants/auth_constants.dart';
import '../../core/constants/auth_labels.dart';
import '../../core/providers/auth_provider.dart';
import '../screens/profile/profile_screen.dart';
import '../screens/users/users_screen.dart';
import '../../core/app_routes.dart';
import '../../core/constants/app_constants.dart';
import '../../core/constants/app_labels.dart';
import '../screens/dashboard/dashboard_screen.dart';
import '../screens/settings/settings_screen.dart';
import 'app_navigation.dart';
import 'app_sidebar.dart';
import 'feature_placeholder.dart';

class AppShell extends StatelessWidget {
  const AppShell({
    super.key,
    required this.destination,
    this.accountRoute,
    this.content,
    this.pageTitle,
  });
  final Widget? content;
  final String? pageTitle;
  final String? accountRoute;
  final AppDestination? destination;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final desktop = constraints.maxWidth >= AppConstants.desktopBreakpoint;
      final phone = constraints.maxWidth < AppConstants.phoneBreakpoint;
      final auth = context.watch<AuthProvider>();
      final route = ModalRoute.of(context)?.settings.name;
      final routeTitle = workspaceLinks(context)
          .where((link) => link.route == route)
          .map((link) => link.label)
          .firstOrNull;
      final title =
          pageTitle ??
          routeTitle ??
          (ModalRoute.of(context)?.settings.name == '/ai-assistant'
              ? 'Knowledge Base assistant'
              : null) ??
          (accountRoute == AppRoutes.users
              ? AuthLabels.users
              : accountRoute == AppRoutes.profile
              ? AuthLabels.profile
              : destination?.label ?? AppLabels.unknown);
      void select(AppDestination item) => AppRoutes.select(context, item);
      final screen =
          content ??
          (accountRoute == AppRoutes.users
              ? const UsersScreen()
              : accountRoute == AppRoutes.profile
              ? const ProfileScreen()
              : switch (destination) {
                  AppDestination.dashboard => const DashboardScreen(),
                  AppDestination.tickets => const FeaturePlaceholder(
                    icon: Icons.confirmation_number_outlined,
                    title: AppLabels.ticketsLater,
                    description: AppLabels.ticketsDetail,
                  ),
                  AppDestination.knowledge => const FeaturePlaceholder(
                    icon: Icons.menu_book_outlined,
                    title: AppLabels.knowledgeLater,
                    description: AppLabels.knowledgeDetail,
                  ),
                  AppDestination.settings => const SettingsScreen(),
                  null => Column(
                    children: [
                      const FeaturePlaceholder(
                        icon: Icons.explore_off_outlined,
                        title: AppLabels.unknown,
                        description: AppLabels.unknownDetail,
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: () => Navigator.of(
                          context,
                        ).popUntil((route) => route.isFirst),
                        child: const Text(AppLabels.backDashboard),
                      ),
                    ],
                  ),
                });
      return Scaffold(
        drawer: !desktop
            ? Drawer(
                child: AppSidebar(
                  selected: destination,
                  onSelect: select,
                  drawer: true,
                ),
              )
            : null,
        bottomNavigationBar: phone && destination != null
            ? AppNavigation(selected: destination, onSelect: select)
            : null,
        body: Row(
          children: [
            if (desktop) AppSidebar(selected: destination, onSelect: select),
            if (!phone && !desktop)
              SafeArea(
                child: AppNavigation(
                  selected: destination,
                  onSelect: select,
                  rail: true,
                ),
              ),
            Expanded(
              child: Column(
                children: [
                  AppBar(
                    automaticallyImplyLeading: false,
                    leading:
                        routeTitle == null && Navigator.of(context).canPop()
                        ? BackButton(
                            onPressed: () => Navigator.of(context).maybePop(),
                          )
                        : null,
                    title: Text(
                      'TicketFlow',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    actions: [
                      if (!desktop)
                        Builder(
                          builder: (context) => IconButton(
                            tooltip: 'Open Navigation',
                            icon: const Icon(Icons.menu),
                            onPressed: () => Scaffold.of(context).openDrawer(),
                          ),
                        ),
                      if (context.read<AppServices>().isServer)
                        const ServerNotificationBell(),
                      if (!desktop)
                        PopupMenuButton<String>(
                          tooltip: 'Account Menu',
                          icon: const Icon(Icons.account_circle_outlined),
                          onSelected: (value) {
                            if (value == 'logout') {
                              auth.logout();
                            } else {
                              Navigator.of(context).pushNamedAndRemoveUntil(
                                value,
                                (route) => route.isFirst,
                              );
                            }
                          },
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                              value: '/reports',
                              child: Text('Reports'),
                            ),
                            const PopupMenuItem(
                              value: AppRoutes.profile,
                              child: Text(AuthLabels.profile),
                            ),
                            if (auth.currentUser?.role ==
                                    UserRole.administrator &&
                                auth.hasPermission(Permissions.manageUsers))
                              const PopupMenuItem(
                                value: AppRoutes.users,
                                child: Text(AuthLabels.users),
                              ),
                            const PopupMenuItem(
                              value: 'logout',
                              child: Text(AuthLabels.logout),
                            ),
                          ],
                        ),
                      if (!phone)
                        Padding(
                          padding: const EdgeInsets.only(right: 24),
                          child: Chip(
                            avatar: Icon(
                              Icons.storage_rounded,
                              size: 16,
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                            label: context.read<AppServices>().api == null
                                ? const Text(AppLabels.standalone)
                                : ValueListenableBuilder<String>(
                                    valueListenable: context
                                        .read<AppServices>()
                                        .api!
                                        .liveStatus,
                                    builder: (_, status, _) => Text(status),
                                  ),
                          ),
                        ),
                    ],
                  ),
                  Expanded(
                    child: SafeArea(
                      top: false,
                      child: route == '/tickets'
                          ? Padding(
                              padding: const EdgeInsets.fromLTRB(
                                24,
                                24,
                                24,
                                12,
                              ),
                              child: screen,
                            )
                          : SingleChildScrollView(
                              key: PageStorageKey(
                                'workspace-scroll-v2:${ModalRoute.of(context)?.settings.name ?? destination}',
                              ),
                              padding: const EdgeInsets.all(24),
                              child: Align(
                                alignment: Alignment.topCenter,
                                child: ConstrainedBox(
                                  constraints: const BoxConstraints(
                                    minWidth: double.infinity,
                                  ),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      SectionNavigation(route: route),
                                      screen,
                                    ],
                                  ),
                                ),
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

import '../ui/screens/help/help_screen.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'app_initializer.dart';
import 'providers/users_provider.dart';
import 'providers/ticket_list_provider.dart';
import 'providers/ticket_detail_provider.dart';
import 'providers/report_provider.dart';
import 'constants/auth_constants.dart';
import '../ui/screens/dashboard/dashboard_screen.dart';
import '../ui/screens/reports/reports_screen.dart';
import '../ui/screens/administration/administration_screen.dart';
import '../ui/screens/tickets/ticket_list_screen.dart';
import '../ui/screens/tickets/ticket_editor_form.dart';
import '../ui/screens/tickets/ticket_detail_screen.dart';
import '../ui/widgets/auth_gate.dart';
import '../ui/widgets/app_shell.dart';
import 'constants/app_labels.dart';
import 'constants/auth_labels.dart';
import 'logging/app_logger.dart';
import 'providers/server_notifications_provider.dart';
import '../ui/screens/notifications/server_notifications_screen.dart';
import 'providers/server_resource_provider.dart';
import '../ui/screens/ai/server_ai_panel.dart';
import '../ui/screens/administration/server_configuration_screen.dart';
import '../ui/screens/automation/server_automation_screen.dart';
import '../ui/screens/knowledge/server_knowledge_screen.dart';

enum AppDestination {
  dashboard('/dashboard', AppLabels.dashboard, Icons.space_dashboard_outlined),
  tickets('/tickets', AppLabels.tickets, Icons.confirmation_number_outlined),
  knowledge('/knowledge', AppLabels.knowledge, Icons.menu_book_outlined),
  settings('/settings', AppLabels.settings, Icons.tune_rounded);

  const AppDestination(this.route, this.label, this.icon);
  final String route;
  final String label;
  final IconData icon;
}

abstract final class AppRoutes {
  static Widget _knowledgePage(BuildContext context, String route) {
    final api = context.read<AppServices>().api;
    if (api == null)
      return const AppShell(
        destination: null,
        content: Text('Knowledge Base is available in Server Mode only.'),
      );
    final id = route == '/knowledge'
        ? null
        : route.substring('/knowledge/'.length);
    return ChangeNotifierProvider(
      create: (_) => ServerResourceProvider(
        api,
        id == null ? 'knowledge/articles' : 'knowledge/articles/$id',
        'knowledge',
      )..load(),
      child: ServerKnowledgeScreen(id: id),
    );
  }

  static const administrationRoutes = ['/categories', '/teams', '/maintenance'];
  static Widget _phase4Page(BuildContext context, String route) {
    final services = context.read<AppServices>();
    if (administrationRoutes.contains(route)) {
      return ChangeNotifierProvider(
        create: (_) => AdministrationProvider(services.administration)..load(),
        child: AppShell(
          destination: null,
          pageTitle: route.substring(1),
          content: AdministrationScreen(section: route),
        ),
      );
    }
    final dashboard = route == initial;
    return ChangeNotifierProvider(
      create: (_) =>
          ReportProvider(services.reports, dashboard: dashboard)..load(),
      child: AppShell(
        destination: dashboard ? AppDestination.dashboard : null,
        pageTitle: dashboard ? null : 'Reports',
        content: dashboard ? const DashboardScreen() : const ReportsScreen(),
      ),
    );
  }

  static Widget _ticketPage(BuildContext context, String route) {
    final services = context.read<AppServices>();
    if (route == '/tickets') {
      return ChangeNotifierProvider(
        create: (_) => TicketListProvider(services.tickets)..load(),
        child: const AppShell(
          destination: AppDestination.tickets,
          content: TicketListScreen(),
        ),
      );
    }
    final id = route == '/tickets/new'
        ? null
        : route.substring('/tickets/'.length);
    return ChangeNotifierProvider(
      create: (_) =>
          TicketDetailProvider(services.tickets, services.attachments, id)
            ..load(),
      child: AppShell(
        destination: AppDestination.tickets,
        pageTitle: id == null ? 'Create ticket' : 'Ticket detail',
        content: id == null
            ? const TicketEditorForm()
            : const TicketDetailScreen(),
      ),
    );
  }

  static const users = '/users';
  static const profile = '/profile';
  static const initial = '/dashboard';
  static AppDestination? destination(String? route) {
    for (final item in AppDestination.values) {
      if (item.route == route) return item;
    }
    return null;
  }

  // Primary destinations form one bounded page stack: Dashboard + current
  // destination. Repeated taps are ignored; back returns to Dashboard.
  static void select(BuildContext context, AppDestination target) {
    if (ModalRoute.of(context)?.settings.name == target.route) return;
    AppLogger.log(LogCategory.ui, 'Destination selected: ${target.label}');
    if (target == AppDestination.dashboard) {
      Navigator.of(context).popUntil((route) => route.isFirst);
    } else {
      Navigator.of(
        context,
      ).pushNamedAndRemoveUntil(target.route, (route) => route.isFirst);
    }
  }

  static Route<Object?> generate(
    RouteSettings settings, {
    bool reduceMotion = false,
  }) => PageRouteBuilder<Object?>(
    settings: settings,
    transitionDuration: reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 180),
    reverseTransitionDuration: reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 180),
    pageBuilder: (context, animation, secondaryAnimation) => AuthGate(
      adminOnly:
          settings.name == users ||
          settings.name == '/sla-policies' ||
          settings.name == '/automation' ||
          settings.name == '/automation-settings' ||
          settings.name == '/ai-settings' ||
          administrationRoutes.contains(settings.name),
      requiredPermission: settings.name == users
          ? Permissions.manageUsers
          : Permissions.manageSettings,
      child: settings.name == '/help'
          ? const HelpScreen()
          : settings.name == '/ai-settings' ||
                settings.name == '/automation-settings'
          ? ServerConfigurationScreen(ai: settings.name == '/ai-settings')
          : settings.name == '/ai-assistant'
          ? const ServerAiKnowledgeScreen()
          : settings.name == '/automation'
          ? context.read<AppServices>().api == null
                ? const AppShell(
                    destination: null,
                    content: Text('Automation requires Server Mode.'),
                  )
                : ChangeNotifierProvider(
                    create: (_) => ServerResourceProvider(
                      context.read<AppServices>().api!,
                      'automation',
                      'automation',
                    )..load(),
                    child: const ServerAutomationScreen(),
                  )
          : settings.name == '/knowledge' ||
                RegExp(
                  r'^/knowledge/[0-9a-f-]{36}$',
                ).hasMatch(settings.name ?? '')
          ? _knowledgePage(context, settings.name!)
          : settings.name == '/notifications'
          ? const ServerNotificationScreen()
          : settings.name == '/sla-policies'
          ? context.read<AppServices>().api == null
                ? const AppShell(
                    destination: null,
                    content: Text('SLA policies require Server Mode.'),
                  )
                : ChangeNotifierProvider(
                    create: (_) => ServerSlaPolicyProvider(
                      context.read<AppServices>().api!,
                    )..load(),
                    child: const ServerSlaPolicyScreen(),
                  )
          : settings.name == initial ||
                settings.name == '/reports' ||
                administrationRoutes.contains(settings.name)
          ? _phase4Page(context, settings.name!)
          : settings.name == '/tickets' ||
                settings.name == '/tickets/new' ||
                RegExp(
                  r'^/tickets/[0-9a-f-]{36}$',
                ).hasMatch(settings.name ?? '')
          ? _ticketPage(context, settings.name!)
          : settings.name == users
          ? ChangeNotifierProvider(
              create: (_) =>
                  UsersProvider(context.read<AppServices>().auth)..load(),
              child: AppShell(destination: null, accountRoute: users),
            )
          : AppShell(
              destination: destination(settings.name),
              accountRoute: settings.name == profile ? profile : null,
            ),
    ),
    transitionsBuilder: (_, animation, secondaryAnimation, child) =>
        FadeTransition(opacity: animation, child: child),
  );
}

class AppNavigationObserver extends NavigatorObserver {
  void _record(Route<dynamic>? route) {
    if (route == null) return;
    AppLogger.log(
      LogCategory.nav,
      'Route selected: ${route.settings.name == AppRoutes.users
          ? AuthLabels.users
          : route.settings.name == AppRoutes.profile
          ? AuthLabels.profile
          : AppRoutes.destination(route.settings.name)?.label ?? (route.settings.name?.startsWith('/tickets/') == true
                    ? 'Ticket Workspace'
                    : route.settings.name?.startsWith('/knowledge/') == true
                    ? 'Knowledge Article'
                    : 'Workspace Page')}',
    );
  }

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _record(route);
  @override
  void didPop(Route<dynamic> route, Route<dynamic>? previousRoute) =>
      _record(previousRoute);
}

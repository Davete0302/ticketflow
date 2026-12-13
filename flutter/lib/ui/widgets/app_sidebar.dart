import '../../core/app_initializer.dart';
import 'navigation_preferences.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_routes.dart';
import '../../core/providers/auth_provider.dart';
import 'workspace_components.dart';
import 'stored_expansion_tile.dart';
import 'brand_mark.dart';

class AppSidebar extends StatefulWidget {
  const AppSidebar({
    super.key,
    required this.selected,
    required this.onSelect,
    this.drawer = false,
  });
  final AppDestination? selected;
  final ValueChanged<AppDestination> onSelect;
  final bool drawer;
  @override
  State<AppSidebar> createState() => _AppSidebarState();
}

class _AppSidebarState extends State<AppSidebar> {
  @override
  void initState() {
    super.initState();
    NavigationPreferences.load(context.read<AppServices>()).then((_) {
      if (mounted) setState(() {});
    });
  }

  bool get compact => NavigationPreferences.compact && !widget.drawer;
  @override
  Widget build(BuildContext context) {
    final links = workspaceLinks(context),
        route = ModalRoute.of(context)?.settings.name;
    final auth = context.watch<AuthProvider>();
    bool active(WorkspaceLink link) =>
        (link.label == 'Administration' &&
            NavigationPreferences.adminRoutes.contains(route)) ||
        (link.label == 'Integrations' &&
            (NavigationPreferences.integrationRoutes.contains(route) ||
                route == '/automation-settings')) ||
        route == link.route ||
        (widget.selected != null && widget.selected == link.destination) ||
        (link.route == '/tickets' && route?.startsWith('/tickets/') == true) ||
        (link.route == '/knowledge' &&
            (route?.startsWith('/knowledge/') == true ||
                route == '/ai-assistant')) ||
        (link.route == '/automation' && route == '/automation-settings');
    void go(WorkspaceLink link) {
      final navigator = Navigator.of(context);
      if (widget.drawer) navigator.pop();
      if (route == link.route) return;
      if (link.destination != null) {
        widget.onSelect(link.destination!);
      } else {
        navigator.pushNamedAndRemoveUntil(link.route, (route) => route.isFirst);
      }
    }

    Widget item(WorkspaceLink link) => Tooltip(
      message: link.label,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: ListTile(
          dense: true,
          minLeadingWidth: 20,
          selected: active(link),
          selectedTileColor: const Color(0xFF3F46BC),
          selectedColor: Colors.white,
          textColor: const Color(0xFFD0D7E8),
          iconColor: const Color(0xFFD0D7E8),
          leading: Icon(link.icon, size: 20),
          title: compact ? null : Text(link.label),
          onTap: () => go(link),
        ),
      ),
    );
    return Material(
      color: const Color(0xFF161F39),
      child: SizedBox(
        width: compact ? 76 : 244,
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 16, 12, 12),
                child: Column(
                  children: [
                    Row(
                      children: [
                        const TicketFlowMark(size: 32),
                        if (!compact) ...[
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Text(
                              'TicketFlow',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 21,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (!widget.drawer)
                      Align(
                        alignment: compact
                            ? Alignment.center
                            : Alignment.centerRight,
                        child: IconButton(
                          tooltip: compact
                              ? 'Expand Sidebar'
                              : 'Collapse Sidebar',
                          color: Colors.white70,
                          icon: Icon(
                            compact
                                ? Icons.keyboard_double_arrow_right
                                : Icons.keyboard_double_arrow_left,
                          ),
                          onPressed: () => setState(() {
                            NavigationPreferences.compact =
                                !NavigationPreferences.compact;
                            NavigationPreferences.save(
                              context.read<AppServices>(),
                            );
                          }),
                        ),
                      ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  children: [
                    ...links
                        .where((link) => link.group == 'Workspace')
                        .map(item),
                    for (final group in ['Administration', 'Integrations'])
                      if (links.any((link) => link.group == group))
                        Builder(
                          builder: (context) {
                            final available = links
                                .where((link) => link.group == group)
                                .toList();
                            final saved = group == 'Administration'
                                ? NavigationPreferences.administration
                                : NavigationPreferences.integrations;
                            final target =
                                available
                                    .where((link) => link.route == saved)
                                    .firstOrNull ??
                                available.first;
                            return item(
                              WorkspaceLink(
                                group,
                                group,
                                target.route,
                                group == 'Administration'
                                    ? Icons.admin_panel_settings_outlined
                                    : Icons.hub_outlined,
                              ),
                            );
                          },
                        ),
                  ],
                ),
              ),
              const Divider(color: Colors.white12, height: 16),
              ...links.where((link) => link.route == '/help').map(item),
              Padding(
                padding: const EdgeInsets.fromLTRB(8, 0, 8, 12),
                child: PopupMenuButton<String>(
                  tooltip: 'Account Menu',
                  onSelected: (value) {
                    if (value == 'logout') {
                      auth.logout();
                    } else {
                      final navigator = Navigator.of(context);
                      if (widget.drawer) navigator.pop();
                      navigator.pushNamed(value);
                    }
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: '/profile',
                      child: Text('Profile'),
                    ),
                    const PopupMenuItem(
                      value: '/settings',
                      child: Text('Settings'),
                    ),
                    const PopupMenuItem(
                      value: 'logout',
                      child: Text('Sign Out'),
                    ),
                  ],
                  child: ListTile(
                    dense: true,
                    leading: const Icon(
                      Icons.account_circle_outlined,
                      color: Colors.white70,
                    ),
                    title: compact
                        ? null
                        : Text(
                            auth.currentUser?.name ?? 'Account',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(color: Colors.white),
                          ),
                    subtitle: compact
                        ? null
                        : Text(
                            auth.currentUser?.role.label ?? '',
                            style: const TextStyle(
                              color: Colors.white60,
                              fontSize: 11,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

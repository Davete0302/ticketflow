import 'stored_expansion_tile.dart';
import 'ticket_badge.dart';
import '../../core/constants/app_constants.dart';
import '../../core/formatting/display_format.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_initializer.dart';
import '../../core/app_routes.dart';
import '../../core/constants/auth_constants.dart';
import '../../core/providers/auth_provider.dart';

class WorkspaceLink {
  const WorkspaceLink(
    this.group,
    this.label,
    this.route,
    this.icon, {
    this.destination,
  });
  final String group, label, route;
  final IconData icon;
  final AppDestination? destination;
}

List<WorkspaceLink> workspaceLinks(BuildContext context) {
  final auth = context.watch<AuthProvider>(),
      server = context.read<AppServices>().isServer;
  final admin = auth.currentUser?.role == UserRole.administrator,
      settings = admin && auth.hasPermission(Permissions.manageSettings);
  return [
    const WorkspaceLink(
      'Workspace',
      'Dashboard',
      '/dashboard',
      Icons.space_dashboard_outlined,
      destination: AppDestination.dashboard,
    ),
    const WorkspaceLink(
      'Workspace',
      'Tickets',
      '/tickets',
      Icons.confirmation_number_outlined,
      destination: AppDestination.tickets,
    ),
    if (server && auth.hasPermission('kb.read'))
      const WorkspaceLink(
        'Workspace',
        'Knowledge Base',
        '/knowledge',
        Icons.menu_book_outlined,
        destination: AppDestination.knowledge,
      ),
    if (server)
      const WorkspaceLink(
        'Workspace',
        'Notifications',
        '/notifications',
        Icons.notifications_outlined,
      ),
    if (!server ||
        [
          'tickets.view_all',
          'tickets.view_authorized',
          'tickets.view_own',
        ].any(auth.hasPermission))
      const WorkspaceLink(
        'Workspace',
        'Reports',
        '/reports',
        Icons.bar_chart_outlined,
      ),
    if (admin && auth.hasPermission(Permissions.manageUsers))
      const WorkspaceLink(
        'Administration',
        'Users',
        '/users',
        Icons.people_outline,
      ),
    if (settings) ...[
      const WorkspaceLink(
        'Administration',
        'Teams',
        '/teams',
        Icons.groups_outlined,
      ),
      const WorkspaceLink(
        'Administration',
        'Categories',
        '/categories',
        Icons.category_outlined,
      ),
      if (server)
        const WorkspaceLink(
          'Administration',
          'SLA Policies',
          '/sla-policies',
          Icons.timer_outlined,
        ),
    ],
    if (server && settings) ...[
      const WorkspaceLink(
        'Integrations',
        'Automation',
        '/automation',
        Icons.hub_outlined,
      ),
      const WorkspaceLink(
        'Integrations',
        'AI Configuration',
        '/ai-settings',
        Icons.auto_awesome_outlined,
      ),
    ],
    const WorkspaceLink(
      'Support',
      'Help & User Guide',
      '/help',
      Icons.help_outline,
    ),
    const WorkspaceLink('Account', 'Profile', '/profile', Icons.person_outline),
    const WorkspaceLink(
      'Account',
      'Settings',
      '/settings',
      Icons.tune_outlined,
      destination: AppDestination.settings,
    ),
  ];
}

class WorkspaceSection extends StatelessWidget {
  const WorkspaceSection({super.key, required this.title, required this.child});
  final String title;
  final Widget child;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 16),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleLarge),
        const SizedBox(height: 12),
        child,
        const Divider(),
      ],
    ),
  );
}

class TicketWorkspaceLayout extends StatelessWidget {
  const TicketWorkspaceLayout({
    super.key,
    required this.header,
    required this.main,
    required this.metadata,
    required this.secondary,
    this.insights = const [],
  });
  final List<Widget> header, main, metadata, secondary, insights;
  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final desktop = constraints.maxWidth >= 880;
      final side = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [...insights, ...metadata],
      );
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ...header,
          const SizedBox(height: 16),
          if (desktop)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [...main, ...secondary],
                  ),
                ),
                const SizedBox(width: 24),
                SizedBox(
                  width: 320,
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: side,
                    ),
                  ),
                ),
              ],
            )
          else ...[
            ...main,
            if (insights.isNotEmpty)
              StoredExpansionTile(
                storageId: 'ticket-ai-insights',
                maintainState: true,
                title: const Text('AI Insights'),
                children: insights,
              ),
            StoredExpansionTile(
              storageId: 'workspace-components-1',
              maintainState: true,
              tilePadding: EdgeInsets.zero,
              title: const Text('Ticket Details & SLA'),
              children: metadata,
            ),
            ...secondary,
          ],
        ],
      );
    },
  );
}

class AssistantResult extends StatelessWidget {
  const AssistantResult({super.key, required this.result});
  final Map result;
  @override
  Widget build(BuildContext context) {
    final visible = result.entries.where(
      (e) => ![
        'citations',
        'references',
        'suggested_articles',
        'routing_id',
        'category_id',
      ].contains(e.key),
    );
    Widget field(MapEntry entry) {
      final title = Display.label(entry.key);
      Widget body;
      final priority = TicketPriority.values
          .where((p) => p.code == '${entry.value}'.toLowerCase())
          .firstOrNull;
      if (entry.key == 'priority' && priority != null) {
        body = TicketBadge.priority(priority);
      } else if (entry.key == 'tags' && entry.value is List) {
        body = Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final tag in entry.value as List)
              Chip(label: Text('$tag'), visualDensity: VisualDensity.compact),
          ],
        );
      } else if (entry.value is Map || entry.value is List) {
        body = DisplayData(entry.value);
      } else {
        body = SelectableText(Display.value('${entry.key}', entry.value));
      }
      if (RegExp(
        r'evidence|explanation|sentiment|reason|rationale',
        caseSensitive: false,
      ).hasMatch('${entry.key}')) {
        return StoredExpansionTile(
          key: ValueKey(('ai-result-detail', entry.key)),
          storageId: 'ai-result-detail:${entry.key}',
          maintainState: true,
          tilePadding: EdgeInsets.zero,
          title: Text(title, style: Theme.of(context).textTheme.labelLarge),
          children: [body],
        );
      }
      final content = Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.labelLarge),
          const SizedBox(height: 4),
          body,
        ],
      );
      if ([
        'priority',
        'category',
        'assignment',
        'urgency',
        'recommendations',
      ].contains(entry.key)) {
        return Card(
          child: Padding(padding: const EdgeInsets.all(12), child: content),
        );
      }
      return Padding(padding: const EdgeInsets.only(top: 12), child: content);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final entry in visible) field(entry),
        if (result['category_id'] != null)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Category recommendation is validated by the server when applied.',
            ),
          ),
        if (result['routing_id'] != null)
          const Padding(
            padding: EdgeInsets.only(top: 8),
            child: Text(
              'Eligible assignment recommendation; review before applying.',
            ),
          ),
      ],
    );
  }
}

class WorkspaceStatus extends StatelessWidget {
  const WorkspaceStatus(this.value, {super.key});
  final String value;
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final base = switch (value) {
      'published' ||
      'resolved' ||
      'active' ||
      'enabled' ||
      'completed' ||
      'configured' ||
      'healthy' ||
      'approved' => Colors.teal,
      'administrator' => const Color(0xFF6934A8),
      'support_agent' => const Color(0xFF245C9D),
      'employee' => const Color(0xFF176B5B),
      'customer' => const Color(0xFF785B17),
      'draft' || 'open' => scheme.primary,
      'archived' || 'inactive' || 'disabled' => scheme.onSurfaceVariant,
      'internal' => Colors.orange,
      'missing' || 'unreachable' || 'failed' => scheme.error,
      _ => scheme.secondary,
    };
    final color = Theme.of(context).brightness == Brightness.dark
        ? Color.lerp(base, Colors.white, .35)!
        : base;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .12),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        Display.label(value),
        style: TextStyle(
          color: color,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}

class DisplayData extends StatelessWidget {
  const DisplayData(this.data, {super.key});
  final Object? data;
  @override
  Widget build(BuildContext context) {
    if (data is List)
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if ((data as List).isEmpty) const Text('No records.'),
          for (final (index, row) in (data as List).indexed)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              key: PageStorageKey((
                'display-row',
                row is Map ? row['id'] ?? index : index,
              )),
              child: DisplayData(row),
            ),
        ],
      );
    if (data is! Map) return Text(Display.value('', data));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final e in (data as Map).entries)
          if (!Display.hidden('${e.key}'))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: e.value is Map || e.value is List
                  ? StoredExpansionTile(
                      storageId: 'display-section:${e.key}',
                      tilePadding: EdgeInsets.zero,
                      maintainState: true,
                      title: Text(Display.label(e.key)),
                      children: [DisplayData(e.value)],
                    )
                  : LayoutBuilder(
                      builder: (context, c) => Wrap(
                        spacing: 16,
                        runSpacing: 4,
                        children: [
                          SizedBox(
                            width: c.maxWidth > 440 ? 220 : c.maxWidth,
                            child: Text(
                              Display.label(e.key),
                              style: Theme.of(context).textTheme.labelLarge,
                            ),
                          ),
                          SelectableText(Display.value('${e.key}', e.value)),
                        ],
                      ),
                    ),
            ),
      ],
    );
  }
}

class WorkspaceTabs extends StatefulWidget {
  const WorkspaceTabs({super.key, required this.panes});
  final Map<String, Widget> panes;
  @override
  State<WorkspaceTabs> createState() => _WorkspaceTabsState();
}

class _WorkspaceTabsState extends State<WorkspaceTabs> {
  String? selected;
  @override
  Widget build(BuildContext context) {
    final active = widget.panes.containsKey(selected)
        ? selected
        : widget.panes.keys.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          children: [
            for (final title in widget.panes.keys)
              ChoiceChip(
                label: Text(title),
                selected: active == title,
                onSelected: (_) => setState(() => selected = title),
              ),
          ],
        ),
        const SizedBox(height: 16),
        for (final entry in widget.panes.entries)
          Offstage(
            key: ValueKey(entry.key),
            offstage: active != entry.key,
            child: entry.value,
          ),
      ],
    );
  }
}

class WorkspaceHeader extends StatelessWidget {
  const WorkspaceHeader({
    super.key,
    required this.title,
    this.actions = const [],
  });
  final String title;
  final List<Widget> actions;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: LayoutBuilder(
      builder: (context, constraints) {
        final buttons = Wrap(
          spacing: 12,
          runSpacing: 12,
          alignment: WrapAlignment.end,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: actions,
        );
        final heading = Text(
          title,
          style: Theme.of(context).textTheme.headlineSmall,
        );
        if (constraints.maxWidth < 700)
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [heading, const SizedBox(height: 12), buttons],
          );
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: heading),
            const SizedBox(width: 24),
            Flexible(
              flex: 2,
              child: Align(alignment: Alignment.centerRight, child: buttons),
            ),
          ],
        );
      },
    ),
  );
}

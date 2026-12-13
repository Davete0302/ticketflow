import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../core/app_initializer.dart';
import 'navigation_preferences.dart';
import 'workspace_components.dart';

class SectionNavigation extends StatefulWidget {
  const SectionNavigation({super.key, required this.route});
  final String? route;
  @override
  State<SectionNavigation> createState() => _SectionNavigationState();
}

class _SectionNavigationState extends State<SectionNavigation> {
  String? remembered;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    remember();
  }

  @override
  void didUpdateWidget(covariant SectionNavigation old) {
    super.didUpdateWidget(old);
    if (old.route != widget.route) remember();
  }

  void remember() {
    final route = widget.route;
    if (route == remembered) return;
    remembered = route;
    final services = context.read<AppServices>();
    NavigationPreferences.load(services).then((_) {
      if (NavigationPreferences.adminRoutes.contains(route))
        NavigationPreferences.administration = route!;
      else if (NavigationPreferences.integrationRoutes.contains(route))
        NavigationPreferences.integrations = route!;
      else
        return;
      NavigationPreferences.save(services);
    });
  }

  @override
  Widget build(BuildContext context) {
    final admin = NavigationPreferences.adminRoutes.contains(widget.route),
        integration =
            NavigationPreferences.integrationRoutes.contains(widget.route) ||
            widget.route == '/automation-settings';
    if (!admin && !integration) return const SizedBox.shrink();
    final links = workspaceLinks(context)
        .where(
          (link) => link.group == (admin ? 'Administration' : 'Integrations'),
        )
        .toList();
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            admin ? 'Administration' : 'Integrations',
            style: Theme.of(context).textTheme.headlineLarge,
          ),
          const SizedBox(height: 8),
          Text(
            admin
                ? 'People, teams and service desk policies.'
                : 'Workflow Automation and AI configuration.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: 16),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final link in links)
                Padding(
                  padding: EdgeInsets.zero,
                  child: ChoiceChip(
                    avatar: Icon(link.icon, size: 18),
                    label: Text(link.label),
                    selected:
                        widget.route == link.route ||
                        (link.route == '/automation' &&
                            widget.route == '/automation-settings'),
                    onSelected: (_) {
                      if (widget.route == link.route) return;
                      Navigator.of(context).pushNamedAndRemoveUntil(
                        link.route,
                        (route) => route.isFirst,
                      );
                    },
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

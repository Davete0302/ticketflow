import 'package:provider/provider.dart';
import '../../core/app_initializer.dart';
import '../../core/providers/auth_provider.dart';
import 'package:flutter/material.dart';
import '../../core/app_routes.dart';

class AppNavigation extends StatelessWidget {
  const AppNavigation({
    super.key,
    required this.selected,
    required this.onSelect,
    this.rail = false,
  });
  final AppDestination? selected;
  final ValueChanged<AppDestination> onSelect;
  final bool rail;
  @override
  Widget build(BuildContext context) {
    final items = AppDestination.values
        .where(
          (item) =>
              item != AppDestination.knowledge ||
              (context.read<AppServices>().isServer &&
                  context.watch<AuthProvider>().hasPermission('kb.read')),
        )
        .toList();
    final selectedIndex = selected == null ? -1 : items.indexOf(selected!);
    if (rail) {
      return NavigationRail(
        scrollable: true,
        selectedIndex: selectedIndex < 0 ? null : selectedIndex,
        labelType: NavigationRailLabelType.all,
        onDestinationSelected: (index) => onSelect(items[index]),
        destinations: [
          for (final item in items)
            NavigationRailDestination(
              icon: Icon(item.icon),
              label: Text(item.label),
            ),
        ],
      );
    }
    return NavigationBar(
      selectedIndex: selectedIndex < 0 ? 0 : selectedIndex,
      onDestinationSelected: (index) => onSelect(items[index]),
      destinations: [
        for (final item in items)
          NavigationDestination(icon: Icon(item.icon), label: item.label),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/app_initializer.dart';
import '../../../core/providers/auth_provider.dart';
import '../../../core/formatting/display_format.dart';
import '../../widgets/app_shell.dart';
import '../../widgets/workspace_components.dart';
import '../../widgets/stored_expansion_tile.dart';
import 'help_topics.dart';

class HelpScreen extends StatefulWidget {
  const HelpScreen({super.key});
  @override
  State<HelpScreen> createState() => _HelpScreenState();
}

class _HelpScreenState extends State<HelpScreen> {
  String search = '', audience = 'all', category = 'All Topics', selected = '';
  @override
  void initState() {
    super.initState();
    audience = context.read<AuthProvider>().currentUser?.role.code ?? 'all';
  }

  IconData icon(String category) => switch (category) {
    'Customers' => Icons.support_agent,
    'Employees' => Icons.computer_outlined,
    'Support Agents' => Icons.headset_mic_outlined,
    'Administrators' => Icons.admin_panel_settings_outlined,
    'Knowledge Base' => Icons.menu_book_outlined,
    'AI Assistant' => Icons.auto_awesome_outlined,
    'Automation' => Icons.hub_outlined,
    _ => Icons.explore_outlined,
  };
  bool allowed(Map link) {
    final auth = context.read<AuthProvider>();
    return (link['permission'] == '' ||
            auth.hasPermission(link['permission'] as String)) &&
        (link['admin'] != true ||
            auth.currentUser?.role.code == 'administrator') &&
        (link['serverOnly'] != true || context.read<AppServices>().isServer);
  }

  Widget navigation(List<Map<String, dynamic>> matching) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Help Categories', style: Theme.of(context).textTheme.titleSmall),
      const SizedBox(height: 12),
      for (final value in {
        'All Topics',
        ...helpTopics.map((row) => row['category'] as String),
      })
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: ListTile(
            dense: true,
            selected: category == value,
            selectedTileColor: Theme.of(
              context,
            ).colorScheme.primaryContainer.withValues(alpha: .5),
            leading: Icon(icon(value), size: 20),
            title: Text(value),
            trailing: Text(
              '${value == 'All Topics' ? matching.length : matching.where((row) => row['category'] == value).length}',
            ),
            onTap: () => setState(() => category = value),
          ),
        ),
    ],
  );
  Widget results(
    List<Map<String, dynamic>> rows,
    Map<String, dynamic>? current,
    double height,
  ) => Card(
    child: SizedBox(
      height: height,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              '${rows.length} tutorials',
              style: Theme.of(context).textTheme.labelLarge,
            ),
          ),
          Expanded(
            child: rows.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'No matches. Try All Roles/All Topics or clear search.',
                    ),
                  )
                : ListView.builder(
                    primary: false,
                    key: PageStorageKey((
                      'help-result-scroll',
                      audience,
                      category,
                    )),
                    padding: const EdgeInsets.all(4),
                    itemCount: rows.length,
                    itemBuilder: (context, index) {
                      final row = rows[index];
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: ListTile(
                          selected: row['id'] == current?['id'],
                          selectedTileColor: Theme.of(
                            context,
                          ).colorScheme.primaryContainer.withValues(alpha: .5),
                          title: Text(
                            row['title'] as String,
                            style: Theme.of(context).textTheme.titleSmall,
                          ),
                          subtitle: Text(
                            row['intro'] as String,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onTap: () =>
                              setState(() => selected = row['id'] as String),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    ),
  );
  Widget article(Map<String, dynamic>? row) {
    if (row == null)
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No matching tutorial. Try a broader search.'),
        ),
      );
    final links = (row['links'] as List)
        .where((link) => allowed(link as Map))
        .toList();
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    icon(row['category'] as String),
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        row['category'] as String,
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        row['title'] as String,
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        (row['roles'] as List).contains('all')
                            ? 'All Users'
                            : (row['roles'] as List)
                                  .map((role) => Display.label(role))
                                  .join(' · '),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            SelectableText(row['intro'] as String),
            const SizedBox(height: 24),
            Text(
              'Follow These Steps',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            for (final entry in (row['steps'] as List).indexed)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 28,
                      height: 28,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        shape: BoxShape.circle,
                      ),
                      child: Text(
                        '${entry.$1 + 1}',
                        style: TextStyle(
                          color: scheme.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: SelectableText(entry.$2 as String)),
                  ],
                ),
              ),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.lightbulb_outline,
                        size: 20,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Example',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SelectableText(row['example'] as String),
                ],
              ),
            ),
            if (row['unsupported'] != '')
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: scheme.errorContainer.withValues(alpha: .4),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Not Currently Supported',
                        style: Theme.of(context).textTheme.titleSmall,
                      ),
                      const SizedBox(height: 8),
                      Text(row['unsupported'] as String),
                    ],
                  ),
                ),
              ),
            const SizedBox(height: 24),
            Text(
              'Frequently Asked Questions',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            for (final (index, faq) in (row['faqs'] as List).indexed)
              StoredExpansionTile(
                key: ValueKey(('help-faq', row['id'], index)),
                storageId: 'help-faq:${row['id']}:$index',
                maintainState: true,
                title: Text(
                  faq['question'] as String,
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    child: SelectableText(faq['answer'] as String),
                  ),
                ],
              ),
            if (links.isNotEmpty) ...[
              const SizedBox(height: 24),
              Text(
                'Open a Related Screen',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final link in links)
                    OutlinedButton.icon(
                      onPressed: () => Navigator.of(
                        context,
                      ).pushNamed(link['flutter'] as String),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: Text(link['label'] as String),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Shortcuts reflect current permissions and mode, not the selected tutorial role.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthProvider>();
    final matching = helpTopics
        .where(
          (row) =>
              (audience == 'all' ||
                  (row['roles'] as List).contains('all') ||
                  (row['roles'] as List).contains(audience)) &&
              row.toString().toLowerCase().contains(
                search.trim().toLowerCase(),
              ),
        )
        .toList();
    final rows = matching
        .where((row) => category == 'All Topics' || row['category'] == category)
        .toList();
    final current =
        rows.where((row) => row['id'] == selected).firstOrNull ??
        rows.firstOrNull;
    return AppShell(
      destination: null,
      pageTitle: 'Help & User Guide',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const WorkspaceHeader(title: 'Help & User Guide'),
          Text(
            'Step-by-step help for supported features. Signed in as ${auth.currentUser?.role.label ?? 'User'}.',
            style: Theme.of(context).textTheme.bodyLarge,
          ),
          const SizedBox(height: 16),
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
                          ? bounds.maxWidth - 272
                          : bounds.maxWidth,
                      child: TextField(
                        decoration: const InputDecoration(
                          labelText: 'Search the Help Center',
                          hintText:
                              'Account access, SLA, reply drafts, Telegram…',
                          prefixIcon: Icon(Icons.search),
                        ),
                        onChanged: (value) => setState(() => search = value),
                      ),
                    ),
                    SizedBox(
                      width: bounds.maxWidth < 260 ? bounds.maxWidth : 260,
                      child: DropdownButtonFormField<String>(
                        initialValue: audience,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Tutorials for',
                        ),
                        items: [
                          for (final value in [
                            'all',
                            'customer',
                            'employee',
                            'support_agent',
                            'administrator',
                          ])
                            DropdownMenuItem(
                              value: value,
                              child: Text(
                                value == 'all'
                                    ? 'All Roles'
                                    : Display.label(value),
                              ),
                            ),
                        ],
                        onChanged: (value) => setState(() {
                          audience = value ?? 'all';
                          category = 'All Topics';
                        }),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${matching.length} matching tutorials. Viewing another role’s guide does not grant its permissions.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, bounds) {
              if (bounds.maxWidth >= 1180)
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(width: 200, child: navigation(matching)),
                    const SizedBox(width: 16),
                    SizedBox(width: 280, child: results(rows, current, 620)),
                    const SizedBox(width: 16),
                    Expanded(child: article(current)),
                  ],
                );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        for (final value in {
                          'All Topics',
                          ...helpTopics.map((row) => row['category'] as String),
                        })
                          Padding(
                            padding: const EdgeInsets.only(right: 12),
                            child: ChoiceChip(
                              label: Text(value),
                              avatar: Icon(icon(value), size: 18),
                              selected: category == value,
                              onSelected: (_) =>
                                  setState(() => category = value),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  if (bounds.maxWidth >= 820)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: 260,
                          child: results(rows, current, 580),
                        ),
                        const SizedBox(width: 16),
                        Expanded(child: article(current)),
                      ],
                    )
                  else ...[
                    results(rows, current, 260),
                    const SizedBox(height: 16),
                    article(current),
                  ],
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

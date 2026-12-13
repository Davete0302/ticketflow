import '../../widgets/stored_expansion_tile.dart';
import '../../../core/formatting/display_format.dart';
import '../../widgets/workspace_components.dart';
import '../ai/server_ai_panel.dart';
import '../../../core/providers/auth_provider.dart';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../../../core/app_initializer.dart';
import '../../../core/app_routes.dart';
import '../../../core/providers/server_resource_provider.dart';
import '../../widgets/app_shell.dart';

class ServerKnowledgeScreen extends StatefulWidget {
  const ServerKnowledgeScreen({super.key, this.id});

  final String? id;

  @override
  State<ServerKnowledgeScreen> createState() => _ServerKnowledgeScreenState();
}

class _ServerKnowledgeScreenState extends State<ServerKnowledgeScreen> {
  final search = TextEditingController();
  Timer? debounce;
  String category = '', status = '';
  int page = 0;
  List<Map<String, dynamic>> categories = [];
  String? categoryError;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => loadCategories());
  }

  Future<void> loadCategories() async {
    try {
      final result =
          await context.read<AppServices>().api!.request(
                'GET',
                'knowledge/categories',
              )
              as Map;
      if (mounted)
        setState(() {
          categories = (result['categories'] as List)
              .map((r) => Map<String, dynamic>.from(r as Map))
              .toList();
          categoryError = null;
        });
    } catch (_) {
      if (mounted)
        setState(
          () => categoryError =
              'Categories could not be loaded. Retry before creating an article.',
        );
    }
  }

  @override
  void dispose() {
    debounce?.cancel();
    search.dispose();
    super.dispose();
  }

  void reload() {
    debounce?.cancel();
    if (widget.id != null) {
      context.read<ServerResourceProvider>().load();
      return;
    }
    final q = Uri(
      queryParameters: {
        'page': '$page',
        'search': search.text,
        if (category.isNotEmpty) 'category_id': category,
        if (status.isNotEmpty) 'status': status,
      },
    ).query;
    context.read<ServerResourceProvider>().load('knowledge/articles?$q');
  }

  Future<void> edit([Map<String, dynamic>? article]) async {
    final p = context.read<ServerResourceProvider>();
    if (categories.isEmpty) await loadCategories();
    if (!mounted) return;
    p.editing = true;
    bool? saved;
    try {
      saved = await showDialog<bool>(
        context: context,
        barrierDismissible: false,
        builder: (_) => ChangeNotifierProvider.value(
          value: p,
          child: _ArticleEditor(article: article, categories: categories),
        ),
      );
    } finally {
      p.editing = false;
    }
    if (mounted && (saved == true || p.updatesAvailable)) await p.load();
  }

  Future<void> lifecycle(Map<String, dynamic> a, String next) async {
    final p = context.read<ServerResourceProvider>();
    final result = await p.mutate('knowledge/articles/${a['id']}', 'PATCH', {
      for (final k in [
        'title',
        'slug',
        'summary',
        'body',
        'category_id',
        'visibility',
        'version',
      ])
        k: a[k],
      'status': next,
    });
    if (result != null) await p.load();
  }

  Future<void> manageCategories() async {
    await showDialog<void>(
      context: context,
      builder: (_) => ChangeNotifierProvider(
        create: (_) => ServerResourceProvider(
          context.read<AppServices>().api!,
          'knowledge/categories',
          'knowledge',
        )..load(),
        child: const _Categories(),
      ),
    );
    if (mounted) {
      await loadCategories();
      reload();
    }
  }

  void revisions(Map<String, dynamic> a) => showDialog<void>(
    context: context,
    builder: (_) => ChangeNotifierProvider(
      create: (_) => ServerResourceProvider(
        context.read<AppServices>().api!,
        'knowledge/articles/${a['id']}/revisions',
        'knowledge',
      )..load(),
      child: _Revisions(id: a['id'] as String),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final p = context.watch<ServerResourceProvider>(), data = p.data;
    final a = (data?['article'] as Map?)?.cast<String, dynamic>();
    final articles = data?['articles'] as List? ?? [];
    return AppShell(
      destination: AppDestination.knowledge,
      pageTitle: 'Knowledge Base',
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          WorkspaceHeader(
            title: a?['title'] as String? ?? 'Knowledge Base',
            actions: [
              OutlinedButton(
                onPressed: p.busy ? null : reload,
                child: const Text('Refresh'),
              ),
              if (data?['can_create'] == true)
                FilledButton(
                  onPressed: p.working ? null : () => edit(),
                  child: const Text('Create Article'),
                ),
              if (data?['can_manage_categories'] == true)
                OutlinedButton(
                  onPressed: manageCategories,
                  child: const Text('Manage Categories'),
                ),
              if (a?['can_edit'] == true) ...[
                FilledButton(
                  onPressed: p.working ? null : () => edit(a),
                  child: const Text('Edit Article'),
                ),
                OutlinedButton(
                  onPressed: () => revisions(a!),
                  child: const Text('Revision History'),
                ),
                for (final entry in {
                  'published': 'Publish',
                  'draft': 'Unpublish',
                  'archived': 'Archive',
                }.entries)
                  if (a!['status'] != entry.key)
                    OutlinedButton(
                      onPressed: p.working
                          ? null
                          : () => lifecycle(a, entry.key),
                      child: Text(entry.value),
                    ),
              ],
            ],
          ),
          if (widget.id == null &&
              context.watch<AuthProvider>().hasPermission('ai.use'))
            const StoredExpansionTile(
              storageId: 'server-knowledge-screen-1',
              key: PageStorageKey('knowledge-ai'),
              maintainState: true,
              title: Text('Ask The Knowledge Base'),
              subtitle: Text('Find an answer grounded in published articles'),
              children: [ServerAiQuestionPanel()],
            ),
          if (widget.id == null) ...[
            const SizedBox(height: 12),
            TextField(
              controller: search,
              maxLength: 200,
              decoration: const InputDecoration(
                labelText: 'Search Articles',
                hintText: 'Search titles, summaries and content',
                counterText: '',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (_) {
                debounce?.cancel();
                debounce = Timer(const Duration(milliseconds: 350), () {
                  page = 0;
                  reload();
                });
              },
              onSubmitted: (_) {
                page = 0;
                reload();
              },
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                SizedBox(
                  width: MediaQuery.sizeOf(context).width < 600
                      ? MediaQuery.sizeOf(context).width - 48
                      : 300,
                  child: DropdownButtonFormField<String>(
                    initialValue: category,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('All Categories'),
                      ),
                      for (final c in categories)
                        DropdownMenuItem(
                          value: c['id'] as String,
                          child: Text(
                            c['name'] as String,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      setState(() => category = v ?? '');
                      page = 0;
                      reload();
                    },
                  ),
                ),
                SizedBox(
                  width: MediaQuery.sizeOf(context).width < 600
                      ? MediaQuery.sizeOf(context).width - 32
                      : 240,
                  child: DropdownButtonFormField<String>(
                    initialValue: status,
                    decoration: const InputDecoration(labelText: 'Status'),
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('All Permitted Statuses'),
                      ),
                      for (final s in ['draft', 'published', 'archived'])
                        DropdownMenuItem(
                          value: s,
                          child: Text(Display.label(s)),
                        ),
                    ],
                    onChanged: (v) {
                      setState(() => status = v ?? '');
                      page = 0;
                      reload();
                    },
                  ),
                ),
              ],
            ),
          ],
          if (categoryError != null)
            Row(
              children: [
                Expanded(child: Text(categoryError!)),
                TextButton(
                  onPressed: loadCategories,
                  child: const Text('Retry Categories'),
                ),
              ],
            ),
          if (p.loading) const LinearProgressIndicator(),
          if (p.error != null)
            Text(
              p.error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          if (p.updatesAvailable)
            const Text('Updates available; your editor has been preserved.'),
          if (a != null) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                WorkspaceStatus(a['status'] as String),
                WorkspaceStatus(a['visibility'] as String),
                Text('${a['category_name']} · Version ${a['version']}'),
              ],
            ),
            const SizedBox(height: 12),
            SelectableText(
              a['summary'] as String,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 16),
            Align(
              alignment: Alignment.centerLeft,
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 840),
                child: SelectableText(a['body'] as String),
              ),
            ),
            if (a['status'] == 'published')
              Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '${data!['feedback']['helpful']} helpful · ${data['feedback']['not_helpful']} not helpful',
                  ),
                  for (final helpful in [true, false])
                    OutlinedButton(
                      onPressed: p.working
                          ? null
                          : () async {
                              final result = await p.mutate(
                                'knowledge/articles/${a['id']}/feedback',
                                'POST',
                                {'helpful': helpful},
                              );
                              if (result != null) await p.load();
                            },
                      child: Text(
                        '${data!['feedback']['mine'] == helpful ? '✓ ' : ''}${helpful ? 'Helpful' : 'Not helpful'}',
                      ),
                    ),
                ],
              ),
          ] else if (data != null) ...[
            LayoutBuilder(
              builder: (context, bounds) {
                final columns = bounds.maxWidth >= 960
                    ? 3
                    : bounds.maxWidth >= 640
                    ? 2
                    : 1;
                final width = (bounds.maxWidth - 16 * (columns - 1)) / columns;
                return Wrap(
                  spacing: 16,
                  runSpacing: 16,
                  children: [
                    for (final row in articles)
                      SizedBox(
                        width: width,
                        child: Card(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(6),
                            onTap: () => Navigator.of(
                              context,
                            ).pushNamed('/knowledge/${row['id']}'),
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      WorkspaceStatus(row['status'] as String),
                                      if (row['visibility'] != null)
                                        WorkspaceStatus(
                                          row['visibility'] as String,
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    '${row['title']}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    '${row['summary']}',
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  const SizedBox(height: 14),
                                  Text(
                                    '${row['category_name']}',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.labelMedium,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                );
              },
            ),
            if (articles.isEmpty)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'No authorized articles match the current search and filters.',
                ),
              ),
            Wrap(
              spacing: 12,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton(
                  onPressed: page == 0 || p.busy
                      ? null
                      : () {
                          page--;
                          reload();
                        },
                  child: const Text('Previous'),
                ),
                Text('Page ${page + 1} · ${data['total']} articles'),
                OutlinedButton(
                  onPressed: p.busy || (page + 1) * 25 >= (data['total'] as int)
                      ? null
                      : () {
                          page++;
                          reload();
                        },
                  child: const Text('Next'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _ArticleEditor extends StatefulWidget {
  const _ArticleEditor({this.article, required this.categories});

  final Map<String, dynamic>? article;
  final List<Map<String, dynamic>> categories;

  @override
  State<_ArticleEditor> createState() => _ArticleEditorState();
}

class _ArticleEditorState extends State<_ArticleEditor> {
  final form = GlobalKey<FormState>();
  late final title = TextEditingController(
        text: widget.article?['title'] as String? ?? '',
      ),
      slug = TextEditingController(
        text: widget.article?['slug'] as String? ?? '',
      ),
      summary = TextEditingController(
        text: widget.article?['summary'] as String? ?? '',
      ),
      body = TextEditingController(
        text: widget.article?['body'] as String? ?? '',
      );
  late String? category = widget.article?['category_id'] as String?;
  late String visibility =
          widget.article?['visibility'] as String? ?? 'internal',
      status = widget.article?['status'] as String? ?? 'draft';
  bool preview = false;

  @override
  void dispose() {
    for (final c in [title, slug, summary, body]) c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<ServerResourceProvider>();
    final categories = widget.categories
        .where(
          (c) => c['active'] == true || c['active'] == 1 || c['id'] == category,
        )
        .toList();
    if (category != null && !categories.any((c) => c['id'] == category))
      categories.add({
        'id': category,
        'name': widget.article?['category_name'] ?? 'Current category',
      });
    return PopScope(
      canPop: !p.working,
      child: AlertDialog(
        title: Text(widget.article == null ? 'Create article' : 'Edit article'),
        content: SizedBox(
          width: 640,
          child: SingleChildScrollView(
            child: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: title,
                    maxLength: 200,
                    decoration: const InputDecoration(labelText: 'Title'),
                    validator: (v) =>
                        v == null || v.trim().isEmpty ? 'Enter a title.' : null,
                  ),
                  TextFormField(
                    controller: slug,
                    maxLength: 220,
                    decoration: const InputDecoration(
                      labelText: 'Slug (blank generates one for a new article)',
                    ),
                  ),
                  TextFormField(
                    controller: summary,
                    maxLength: 1000,
                    maxLines: 3,
                    decoration: const InputDecoration(labelText: 'Summary'),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'Enter a summary.'
                        : null,
                  ),
                  TextFormField(
                    controller: body,
                    maxLength: 60000,
                    maxLines: 8,
                    decoration: const InputDecoration(
                      labelText: 'Plain-text Body',
                    ),
                    validator: (v) => v == null || v.trim().isEmpty
                        ? 'Enter article content.'
                        : null,
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: category,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Category'),
                    items: [
                      for (final c in categories)
                        DropdownMenuItem(
                          value: c['id'] as String,
                          child: Text(
                            '${c['name']}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => category = v,
                    validator: (v) =>
                        v == null ? 'Select an active category.' : null,
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: visibility,
                    decoration: const InputDecoration(labelText: 'Audience'),
                    items: [
                      for (final v in ['internal', 'customer', 'public'])
                        DropdownMenuItem(
                          value: v,
                          child: Text(Display.label(v)),
                        ),
                    ],
                    onChanged: (v) => visibility = v!,
                  ),
                  DropdownButtonFormField<String>(
                    initialValue: status,
                    decoration: const InputDecoration(
                      labelText: 'Publication Status',
                    ),
                    items: [
                      for (final v in ['draft', 'published', 'archived'])
                        DropdownMenuItem(
                          value: v,
                          child: Text(Display.label(v)),
                        ),
                    ],
                    onChanged: (v) => status = v!,
                  ),
                  TextButton(
                    onPressed: () => setState(() => preview = !preview),
                    child: Text(
                      preview ? 'Hide preview' : 'Preview safely as plain text',
                    ),
                  ),
                  if (preview)
                    SelectableText(
                      '${title.text}\n\n${summary.text}\n\n${body.text}',
                    ),
                  const Text(
                    'Public articles still require authentication. Stale edits are rejected; copy your draft before refreshing.',
                  ),
                  if (p.error != null) Text(p.error!),
                ],
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: p.working ? null : () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: p.working
                ? null
                : () async {
                    if (!form.currentState!.validate()) return;
                    final a = widget.article;
                    final result = await p.mutate(
                      a == null
                          ? 'knowledge/articles'
                          : 'knowledge/articles/${a['id']}',
                      a == null ? 'POST' : 'PATCH',
                      {
                        'title': title.text.trim(),
                        if (slug.text.trim().isNotEmpty)
                          'slug': slug.text.trim(),
                        'summary': summary.text,
                        'body': body.text,
                        'category_id': category,
                        'visibility': visibility,
                        'status': status,
                        if (a != null) 'version': a['version'],
                      },
                    );
                    if (result != null && context.mounted)
                      Navigator.pop(context, true);
                  },
            child: Text(
              p.working
                  ? 'Saving…'
                  : status == 'draft'
                  ? 'Save Draft'
                  : status == 'published'
                  ? 'Publish Article'
                  : 'Archive Article',
            ),
          ),
        ],
      ),
    );
  }
}

class _Categories extends StatefulWidget {
  const _Categories();

  @override
  State<_Categories> createState() => _CategoriesState();
}

class _CategoriesState extends State<_Categories> {
  final name = TextEditingController();
  String? id;
  bool active = true;

  @override
  void dispose() {
    name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<ServerResourceProvider>();
    return AlertDialog(
      title: const Text('Knowledge Base Categories'),
      content: SizedBox(
        width: 560,
        height: MediaQuery.sizeOf(context).height * .65,
        child: SingleChildScrollView(
          child: Column(
            children: [
              if (p.loading) const LinearProgressIndicator(),
              if (p.error != null) Text(p.error!),
              for (final c in p.data?['categories'] as List? ?? [])
                ListTile(
                  title: Text('${c['name']}'),
                  subtitle: Text(
                    c['active'] == true || c['active'] == 1
                        ? 'Active'
                        : 'Inactive',
                  ),
                  trailing: const Icon(Icons.edit),
                  onTap: () {
                    p.editing = true;
                    setState(() {
                      id = c['id'] as String;
                      name.text = c['name'] as String;
                      active = c['active'] == true || c['active'] == 1;
                    });
                  },
                ),
              TextField(
                controller: name,
                maxLength: 80,
                decoration: InputDecoration(
                  labelText: id == null ? 'New category' : 'Edit category',
                ),
                onChanged: (_) => p.editing = true,
              ),
              SwitchListTile(
                title: const Text('Active'),
                value: active,
                onChanged: (v) => setState(() => active = v),
              ),
              Wrap(
                spacing: 10,
                children: [
                  FilledButton(
                    onPressed: p.working
                        ? null
                        : () async {
                            if (name.text.trim().isEmpty) return;
                            final result = await p.mutate(
                              id == null
                                  ? 'knowledge/categories'
                                  : 'knowledge/categories/$id',
                              id == null ? 'POST' : 'PATCH',
                              {'name': name.text.trim(), 'active': active},
                            );
                            if (result != null) {
                              p.editing = false;
                              setState(() {
                                id = null;
                                name.clear();
                                active = true;
                              });
                              await p.load();
                            }
                          },
                    child: const Text('Save Category'),
                  ),
                  TextButton(
                    onPressed: () {
                      p.editing = false;
                      setState(() {
                        id = null;
                        name.clear();
                        active = true;
                      });
                    },
                    child: const Text('New / Clear'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: p.working ? null : () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}

class _Revisions extends StatefulWidget {
  const _Revisions({required this.id});

  final String id;

  @override
  State<_Revisions> createState() => _RevisionsState();
}

class _RevisionsState extends State<_Revisions> {
  int page = 0;

  @override
  Widget build(BuildContext context) {
    final p = context.watch<ServerResourceProvider>();
    return AlertDialog(
      title: const Text('Article Revision History'),
      content: SizedBox(
        width: 640,
        height: MediaQuery.sizeOf(context).height * .65,
        child: SingleChildScrollView(
          child: Column(
            children: [
              if (p.loading) const LinearProgressIndicator(),
              if (p.error != null) Text(p.error!),
              for (final r in p.data?['revisions'] as List? ?? [])
                StoredExpansionTile(
                  storageId: 'server-knowledge-screen-2',
                  key: PageStorageKey('revision-${r['id']}'),
                  title: Text(
                    'Version ${r['version']} · ${Display.date(r['created_at'])}',
                  ),
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: SelectableText(
                        '${r['snapshot']['title']}\n${Display.label(r['snapshot']['visibility'])} · ${Display.label(r['snapshot']['status'])}\n\n${r['snapshot']['summary']}\n\n${r['snapshot']['body']}',
                      ),
                    ),
                  ],
                ),
              Wrap(
                spacing: 10,
                children: [
                  TextButton(
                    onPressed: page == 0 || p.busy
                        ? null
                        : () {
                            page--;
                            p.load(
                              'knowledge/articles/${widget.id}/revisions?page=$page',
                            );
                          },
                    child: const Text('Previous'),
                  ),
                  Text('Page ${page + 1}'),
                  TextButton(
                    onPressed:
                        p.busy ||
                            (page + 1) * 25 >= (p.data?['total'] as int? ?? 0)
                        ? null
                        : () {
                            page++;
                            p.load(
                              'knowledge/articles/${widget.id}/revisions?page=$page',
                            );
                          },
                    child: const Text('Next'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
      ],
    );
  }
}
